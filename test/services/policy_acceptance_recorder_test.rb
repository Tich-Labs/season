# frozen_string_literal: true

require "test_helper"

class PolicyAcceptanceRecorderTest < ActiveSupport::TestCase
  setup do
    @alice = users(:alice)
    @alice.policy_acceptances.delete_all
  end

  def record!(user: @alice, language: "en", source: "email_registration", version: Legal::Versions.current)
    PolicyAcceptanceRecorder.call(user: user, language: language, source: source, policy_version: version)
  end

  test "one acceptance records the terms and the privacy acknowledgement separately" do
    result = record!

    assert result.success?
    assert_equal %w[privacy terms], @alice.policy_acceptances.pluck(:policy).sort
  end

  test "records the version, language, content digest and timestamp of the text shown" do
    freeze_time do
      record!(language: "de")
    end

    row = @alice.policy_acceptances.find_by!(policy: "terms")
    assert_equal Legal::Versions.current, row.version
    assert_equal "de", row.language
    assert_equal Legal::Versions.registered_digest(type: "terms", locale: "de", version: Legal::Versions.current), row.content_sha256
    assert_equal Time.current.to_i, row.accepted_at.to_i
    assert_equal "email_registration", row.source
  end

  test "languages other than en and de fall back to en" do
    record!(language: "fr")

    assert_equal %w[en en], @alice.policy_acceptances.pluck(:language)
  end

  test "is idempotent: a second call does not duplicate records" do
    record!
    assert_no_difference -> { PolicyAcceptance.count } do
      assert record!.success?
    end
  end

  test "refuses to record a version other than the current one" do
    result = record!(version: "0.1")

    assert_not result.success?
    assert_equal :version_mismatch, result.error
    assert_equal 0, @alice.policy_acceptances.count
  end

  test "stores no IP address" do
    record!
    assert_not PolicyAcceptance.column_names.include?("ip_address")
  end
end
