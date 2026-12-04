# frozen_string_literal: true

require "test_helper"

# Preserves genuine acceptance from the beta funnel by linking it to the matching
# account. Dry run by default. Never edits or deletes ConsentRecord rows.
class PolicyAcceptanceBetaImportTest < ActiveSupport::TestCase
  setup do
    @alice = users(:alice)
    @alice.policy_acceptances.delete_all
    @tester = BetaTester.create!(name: "Alice", email: @alice.email, platform: "web", beta_consent: true)
    @tester.update_columns(user_id: @alice.id)
    @consent = ConsentRecord.create!(
      beta_tester: @tester, consent_type: "terms", granted: true,
      doc_version: Legal::Versions.current, language: "en",
      text_sha256: Consents::Recorder.digest_for("terms", "en")
    )
  end

  test "dry run reports candidates and writes nothing" do
    result = PolicyAcceptanceBetaImport.call(apply: false)

    assert_equal 1, result.candidates.size
    assert_equal 0, result.written
    assert_equal 0, @alice.policy_acceptances.count
  end

  test "apply writes terms and privacy rows that point at the original consent record" do
    result = PolicyAcceptanceBetaImport.call(apply: true)

    assert_equal 2, result.written
    rows = @alice.policy_acceptances.order(:policy)
    assert_equal %w[privacy terms], rows.pluck(:policy)
    assert rows.all? { |r| r.source == "beta_ledger" && r.source_consent_record_id == @consent.id }
    assert_equal Consents::Recorder.digest_for("terms", "en"), rows.find_by!(policy: "terms").content_sha256
  end

  test "apply never modifies the original consent record" do
    before = @consent.reload.attributes

    PolicyAcceptanceBetaImport.call(apply: true)

    assert_equal before, @consent.reload.attributes
  end

  test "is idempotent" do
    PolicyAcceptanceBetaImport.call(apply: true)

    assert_no_difference -> { PolicyAcceptance.count } do
      assert_equal 0, PolicyAcceptanceBetaImport.call(apply: true).written
    end
  end

  test "ignores withdrawn consent" do
    @consent.update_columns(granted: false)

    assert_equal 0, PolicyAcceptanceBetaImport.call(apply: true).written
  end

  test "ignores testers not linked to an account" do
    @tester.update_columns(user_id: nil)

    assert_equal 0, PolicyAcceptanceBetaImport.call(apply: true).written
  end

  test "ignores consent for a superseded version" do
    @consent.update_columns(doc_version: "0.1")

    assert_equal 0, PolicyAcceptanceBetaImport.call(apply: true).written
  end

  test "ignores a user who already has the current acceptance" do
    PolicyAcceptanceRecorder.call(user: @alice, language: "en", source: "email_registration",
      policy_version: Legal::Versions.current)

    assert_equal 0, PolicyAcceptanceBetaImport.call(apply: true).written
  end
end
