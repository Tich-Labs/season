# frozen_string_literal: true

require "test_helper"

class PolicyAcceptanceTest < ActiveSupport::TestCase
  setup do
    @alice = users(:alice)
    @alice.policy_acceptances.delete_all
  end

  def build_acceptance(policy: "terms", version: "1.0", user: @alice)
    PolicyAcceptance.new(
      user: user,
      policy: policy,
      version: version,
      language: "en",
      content_sha256: "a" * 64,
      accepted_at: Time.current,
      source: "email_registration"
    )
  end

  test "is valid with the recorded attributes" do
    assert build_acceptance.valid?
  end

  test "requires a known policy type: terms (accepted) or privacy (acknowledged)" do
    assert build_acceptance(policy: "terms").valid?
    assert build_acceptance(policy: "privacy").valid?
    assert_not build_acceptance(policy: "health_data").valid?
  end

  test "requires a language, digest, timestamp and source" do
    record = build_acceptance
    record.language = nil
    assert_not record.valid?

    record = build_acceptance
    record.content_sha256 = nil
    assert_not record.valid?

    record = build_acceptance
    record.accepted_at = nil
    assert_not record.valid?

    record = build_acceptance
    record.source = "unknown"
    assert_not record.valid?
  end

  test "stores no IP address or user agent" do
    assert_not PolicyAcceptance.column_names.include?("ip_address")
    assert_not PolicyAcceptance.column_names.include?("user_agent")
  end

  test "a user has at most one acceptance per policy and version" do
    build_acceptance.save!

    duplicate = build_acceptance
    assert_not duplicate.valid?
    assert_raises(ActiveRecord::RecordNotUnique) { duplicate.save!(validate: false) }
  end

  test "records are append-only once written" do
    record = build_acceptance
    record.save!

    assert_raises(ActiveRecord::ReadOnlyRecord) { record.update!(language: "de") }
    assert_raises(ActiveRecord::ReadOnlyRecord) { record.destroy! }
  end

  test "user is accepted only when both terms and privacy exist for the current version" do
    build_acceptance(policy: "terms").save!
    assert_not @alice.reload.policy_accepted?

    build_acceptance(policy: "privacy").save!
    assert @alice.reload.policy_accepted?
  end

  test "an acceptance for an older version does not satisfy the current version" do
    build_acceptance(policy: "terms", version: "0.9").save!
    build_acceptance(policy: "privacy", version: "0.9").save!

    assert_not @alice.reload.policy_accepted?
  end

  test "health-data consent is not an acceptance of terms or privacy" do
    UserConsent.create!(user: @alice, consent_type: "health_data_processing", granted_at: Time.current)

    assert_not @alice.reload.policy_accepted?
  end
end
