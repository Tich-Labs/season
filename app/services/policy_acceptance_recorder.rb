# frozen_string_literal: true

# The single place that writes policy acceptance. Both email registration and
# the policy gate use it, so the rules are identical for every sign-in method.
#
# One acceptance writes two rows: the terms acceptance and the privacy
# acknowledgement. They are separate records and are not interchangeable with
# health-data consent.
class PolicyAcceptanceRecorder
  Result = Data.define(:success, :error) do
    def success? = success
  end

  def self.call(...) = new(...).call

  def initialize(user:, language:, source:, policy_version:)
    @user = user
    @language = language
    @source = source
    @policy_version = policy_version
  end

  def call
    return Result.new(success: false, error: :version_mismatch) unless @policy_version.to_s == Legal::Versions.current
    return Result.new(success: false, error: :unknown_source) unless PolicyAcceptance::SOURCES.include?(@source)

    PolicyAcceptance.transaction do
      PolicyAcceptance::POLICIES.each { |policy| record(policy) }
    end
    Result.new(success: true, error: nil)
  rescue ActiveRecord::RecordNotUnique
    Result.new(success: true, error: nil)
  end

  private

  def locale
    PolicyAcceptance::LANGUAGES.include?(@language.to_s) ? @language.to_s : "en"
  end

  def record(policy)
    version = Legal::Versions.current
    return if @user.policy_acceptances.exists?(policy: policy, version: version)

    @user.policy_acceptances.create!(
      policy: policy,
      version: version,
      language: locale,
      content_sha256: Legal::Versions.registered_digest(type: policy, locale: locale, version: version),
      accepted_at: Time.current,
      source: @source
    )
  end
end
