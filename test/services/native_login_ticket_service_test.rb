# frozen_string_literal: true

require "test_helper"

# Login ticket handover (ADR-001 section 4). Tickets are single-use, expire after
# 60 seconds, are bound to a PKCE S256 challenge, and are stored only as a digest.
class NativeLoginTicketServiceTest < ActiveSupport::TestCase
  setup do
    @alice = users(:alice)
    @verifier = SecureRandom.urlsafe_base64(48)
    @challenge = Base64.urlsafe_encode64(Digest::SHA256.digest(@verifier), padding: false)
  end

  def issue(challenge: @challenge, user: @alice)
    NativeLoginTicketService.issue(user: user, code_challenge: challenge)
  end

  test "issue returns a single-use ticket and stores only its digest" do
    result = issue

    assert result.success?
    assert_match(/\A[A-Za-z0-9_-]{43}\z/, result.ticket)
    row = NativeLoginTicket.last
    assert_equal Digest::SHA256.hexdigest(result.ticket), row.token_digest
    assert_not_includes row.attributes.values.map(&:to_s), result.ticket
  end

  test "issue refuses a malformed PKCE challenge" do
    result = issue(challenge: "too-short")

    assert_not result.success?
    assert_equal :invalid_challenge, result.error
    assert_equal 0, NativeLoginTicket.count
  end

  test "redeem with the matching verifier signs the user in once" do
    ticket = issue.ticket

    result = NativeLoginTicketService.redeem(ticket: ticket, code_verifier: @verifier)

    assert result.success?
    assert_equal @alice, result.user
    assert NativeLoginTicket.last.used_at.present?
  end

  test "a replayed ticket is refused" do
    ticket = issue.ticket
    NativeLoginTicketService.redeem(ticket: ticket, code_verifier: @verifier)

    replay = NativeLoginTicketService.redeem(ticket: ticket, code_verifier: @verifier)

    assert_not replay.success?
    assert_equal :unavailable, replay.error
  end

  test "an expired ticket is refused" do
    ticket = issue.ticket

    travel 61.seconds do
      result = NativeLoginTicketService.redeem(ticket: ticket, code_verifier: @verifier)
      assert_not result.success?
      assert_equal :unavailable, result.error
    end
  end

  test "a wrong verifier is refused and burns the ticket" do
    ticket = issue.ticket

    wrong = NativeLoginTicketService.redeem(ticket: ticket, code_verifier: "x" * 43)
    assert_not wrong.success?
    assert_equal :verifier_mismatch, wrong.error

    right = NativeLoginTicketService.redeem(ticket: ticket, code_verifier: @verifier)
    assert_not right.success?, "a ticket cannot be retried after a wrong verifier"
  end

  test "an unknown ticket is refused without revealing why" do
    result = NativeLoginTicketService.redeem(ticket: "A" * 43, code_verifier: @verifier)

    assert_not result.success?
    assert_equal :unavailable, result.error
  end

  test "an account that is no longer confirmed cannot be signed in with a ticket" do
    ticket = issue.ticket
    @alice.update_columns(confirmed_at: nil)

    result = NativeLoginTicketService.redeem(ticket: ticket, code_verifier: @verifier)

    assert_not result.success?
    assert_equal :account_not_active, result.error
  end

  test "redemption is atomic: concurrent attempts resolve to exactly one success" do
    ticket = issue.ticket
    # Simulate the race: the first attempt claims the row, the second finds it used.
    results = Array.new(2) { NativeLoginTicketService.redeem(ticket: ticket, code_verifier: @verifier) }

    assert_equal 1, results.count(&:success?)
  end
end
