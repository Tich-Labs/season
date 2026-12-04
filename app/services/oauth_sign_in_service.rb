# frozen_string_literal: true

# Resolves a successful OmniAuth identity (Google, Facebook, Apple) to a Season
# account, following a fixed policy:
#
# 1. A stored provider uid is authoritative. It signs in that account and never
#    re-links anything.
# 2. Otherwise, a provider email that matches an existing account links the
#    identity ONLY when the provider verifies the email AND the account is
#    confirmed AND no different identity for this provider is already stored.
#    Linking persists the uid. Passwords and emails are never changed, and no
#    accounts are merged or deleted.
# 3. Otherwise a new account is created. It is confirmed only when the provider
#    verified the email; otherwise it waits for Devise email confirmation.
#
# Unconfirmed accounts never receive a session from this path.
#
# Calendar tokens are not read or written here. Calendar authorisation is a
# separate flow (GoogleCalendarConnectService).
class OauthSignInService
  Result = Data.define(:status, :user)

  # Providers whose email verification flag is trustworthy.
  # Facebook exposes no verification flag, so its email is never trusted.
  VERIFYING_PROVIDERS = %w[google_oauth2 apple].freeze

  UID_COLUMNS = {
    "google_oauth2" => "google_uid",
    "facebook" => "facebook_uid",
    "apple" => "apple_uid"
  }.freeze

  def self.call(provider:, auth:) = new(provider:, auth:).call

  def initialize(provider:, auth:)
    @provider = provider.to_s
    @uid_column = UID_COLUMNS.fetch(@provider) { raise ArgumentError, "Unknown OAuth provider: #{@provider}" }
    @auth = auth
    @uid = auth.uid.presence&.to_s
    @email = auth.info&.email.to_s.downcase.presence
  end

  def call
    return Result.new(status: :failed, user: nil) if @uid.nil?

    identity_user = User.find_by(@uid_column => @uid)
    return sign_in_or_unconfirmed(identity_user) if identity_user
    return Result.new(status: :failed, user: nil) if @email.nil?

    existing = User.find_by(email: @email)
    return link_existing(existing) if existing

    create_account
  end

  private

  def sign_in_or_unconfirmed(user)
    user.confirmed? ? Result.new(status: :signed_in, user: user) : Result.new(status: :unconfirmed, user: user)
  end

  def link_existing(user)
    return Result.new(status: :unconfirmed, user: user) unless user.confirmed?
    return Result.new(status: :email_in_use, user: nil) unless email_verified?
    return Result.new(status: :email_in_use, user: nil) if conflicting_identity?(user)

    user.update!(@uid_column => @uid)
    Result.new(status: :signed_in, user: user)
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    Result.new(status: :failed, user: nil)
  end

  def create_account
    user = User.new(
      email: @email,
      name: @auth.info.name.presence,
      language: I18n.locale.to_s,
      password: Devise.friendly_token[0, 20]
    )
    user.password_confirmation = user.password
    user[@uid_column] = @uid
    user.skip_confirmation! if email_verified?
    user.save!

    sign_in_or_unconfirmed(user)
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    Result.new(status: :failed, user: nil)
  end

  def email_verified?
    return false unless VERIFYING_PROVIDERS.include?(@provider)

    ActiveModel::Type::Boolean.new.cast(@auth.info&.email_verified) == true
  end

  # True when the account already has a *different* identity for this provider.
  def conflicting_identity?(user)
    stored = user[@uid_column]
    stored.present? && stored != @uid
  end
end
