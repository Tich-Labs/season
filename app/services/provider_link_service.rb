# frozen_string_literal: true

# Connects an additional sign-in method to an account the person is already
# signed in to (Settings > Sign-in methods).
#
# Identity only: the match is the provider's stable identifier. The email from
# the provider is never read, so Apple private relay addresses work and two
# accounts are never merged by email. The controller enforces the session
# preconditions (signed in, recent authentication, policy accepted).
#
# Never replaces an existing linked identity for the same provider.
class ProviderLinkService
  Result = Data.define(:status) do
    def success? = %i[linked already_linked].include?(status)
  end

  def self.call(...) = new(...).call

  def initialize(user:, provider:, auth:)
    @user = user
    @provider = provider.to_s
    @uid_column = OauthSignInService::UID_COLUMNS.fetch(@provider) do
      raise ArgumentError, "Unknown OAuth provider: #{@provider}"
    end
    @uid = auth.uid.presence&.to_s
  end

  def call
    return Result.new(status: :identity_missing) if @uid.nil?

    owner = User.find_by(@uid_column => @uid)
    return Result.new(status: :already_linked) if owner && owner.id == @user.id
    return Result.new(status: :identity_in_use) if owner
    return Result.new(status: :different_identity_linked) if @user[@uid_column].present?

    @user.update!(@uid_column => @uid)
    Result.new(status: :linked)
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    Result.new(status: :identity_in_use)
  end
end
