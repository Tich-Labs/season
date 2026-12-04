# frozen_string_literal: true

require "test_helper"

class NativeLoginTicketTest < ActiveSupport::TestCase
  setup do
    @alice = users(:alice)
  end

  def build(**attrs)
    NativeLoginTicket.new({user: @alice, token_digest: "a" * 64, code_challenge: "b" * 43,
                           expires_at: 60.seconds.from_now}.merge(attrs))
  end

  test "is valid with a digest, challenge and expiry" do
    assert build.valid?
  end

  test "digests are unique" do
    build.save!
    assert_raises(ActiveRecord::RecordNotUnique) { build.save!(validate: false) }
  end

  test "requires an expiry" do
    assert_not build(expires_at: nil).valid?
  end

  test "expired and used predicates" do
    ticket = build(expires_at: 1.second.ago)
    assert ticket.expired?
    assert_not build.expired?

    assert_not build.used?
    assert build(used_at: Time.current).used?
  end
end
