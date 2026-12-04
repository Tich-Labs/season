# frozen_string_literal: true

require "test_helper"

class OauthSignInServiceTest < ActiveSupport::TestCase
  setup do
    @alice = users(:alice)
    @bob = users(:bob)
    @password_hash = @alice.encrypted_password
  end

  def auth(provider:, uid:, email: nil, name: "Provider Name", email_verified: nil)
    info = {name: name, email: email}
    info[:email_verified] = email_verified unless email_verified.nil?
    OmniAuth::AuthHash.new(provider: provider, uid: uid, info: info)
  end

  def google(uid: "g-123", email: "new@example.com", verified: true, name: "Newbie")
    auth(provider: "google_oauth2", uid: uid, email: email, name: name, email_verified: verified)
  end

  def call(provider, auth_hash)
    OauthSignInService.call(provider: provider, auth: auth_hash)
  end

  # --- New users ---

  test "creates a confirmed account for a verified provider email and signs in" do
    result = nil
    assert_difference -> { User.count }, 1 do
      result = call("google_oauth2", google)
    end

    assert_equal :signed_in, result.status
    user = result.user
    assert user.persisted?
    assert user.confirmed?
    assert_equal "g-123", user.reload.google_uid
    assert_equal "new@example.com", user.email
  end

  test "Google accounts without a verified email are not created (strategy omits info.email)" do
    assert_no_difference -> { User.count } do
      result = call("google_oauth2", google(email: nil, verified: false))
      assert_equal :failed, result.status
    end
  end

  test "an Apple account with an unverified email is created unconfirmed" do
    result = nil
    assert_difference -> { User.count }, 1 do
      result = call("apple", auth(provider: "apple", uid: "a-new", email: "appl@example.com", email_verified: "false"))
    end

    assert_equal :unconfirmed, result.status
    assert_not result.user.reload.confirmed?
    assert_equal "a-new", result.user.apple_uid
  end

  test "Facebook email is never treated as verified (no verification flag)" do
    result = call("facebook", auth(provider: "facebook", uid: "fb-1", email: "fbnew@example.com"))

    assert_equal :unconfirmed, result.status
    assert_not result.user.reload.confirmed?
  end

  test "new accounts get a generated password so the password login cannot be left blank" do
    result = call("google_oauth2", google)
    assert result.user.reload.encrypted_password.present?
  end

  # --- Returning users ---

  test "returning user is found by provider uid and signed in without duplication" do
    @alice.update_columns(google_uid: "g-alice")

    result = nil
    assert_no_difference -> { User.count } do
      result = call("google_oauth2", google(uid: "g-alice", email: "someone-else@example.com"))
    end

    assert_equal :signed_in, result.status
    assert_equal @alice.id, result.user.id
  end

  test "uid takes precedence over a different email on another account" do
    @alice.update_columns(google_uid: "g-alice")

    result = call("google_oauth2", google(uid: "g-alice", email: @bob.email))

    assert_equal @alice.id, result.user.id
    assert_nil @bob.reload.google_uid
  end

  test "Apple repeat sign-in without an email is matched by uid" do
    @alice.update_columns(apple_uid: "a-alice")

    result = call("apple", auth(provider: "apple", uid: "a-alice", email: nil))

    assert_equal :signed_in, result.status
    assert_equal @alice.id, result.user.id
  end

  test "Apple repeat sign-in without an email and an unknown uid fails without creating an account" do
    assert_no_difference -> { User.count } do
      result = call("apple", auth(provider: "apple", uid: "unknown", email: nil))
      assert_equal :failed, result.status
    end
  end

  # --- Existing accounts: linking ---

  test "links a verified provider email to an existing confirmed password account and persists the uid" do
    assert_no_difference -> { User.count } do
      result = call("google_oauth2", google(uid: "g-link", email: @alice.email))
      assert_equal :signed_in, result.status
      assert_equal @alice.id, result.user.id
    end

    assert_equal "g-link", @alice.reload.google_uid
  end

  test "linking preserves the existing password and email" do
    call("google_oauth2", google(uid: "g-link", email: @alice.email))

    @alice.reload
    assert_equal @password_hash, @alice.encrypted_password
    assert_equal "alice@example.com", @alice.email
    assert @alice.valid_password?("password123")
  end

  test "linking matches the email case-insensitively" do
    result = call("google_oauth2", google(uid: "g-case", email: "ALICE@Example.com"))

    assert_equal @alice.id, result.user.id
    assert_equal "g-case", @alice.reload.google_uid
  end

  test "an unverified Facebook email never links to an existing account" do
    result = nil
    assert_no_difference -> { User.count } do
      result = call("facebook", auth(provider: "facebook", uid: "fb-x", email: @alice.email))
    end

    assert_equal :email_in_use, result.status
    assert_nil @alice.reload.facebook_uid
  end

  test "an unverified Apple email never links to an existing account" do
    result = call("apple", auth(provider: "apple", uid: "a-x", email: @alice.email, email_verified: "false"))

    assert_equal :email_in_use, result.status
    assert_nil @alice.reload.apple_uid
  end

  test "Apple string 'true' for email_verified is accepted for linking" do
    result = call("apple", auth(provider: "apple", uid: "a-link", email: @alice.email, email_verified: "true"))

    assert_equal :signed_in, result.status
    assert_equal "a-link", @alice.reload.apple_uid
  end

  test "an existing unconfirmed account is not linked or signed in via provider email" do
    @alice.update_columns(confirmed_at: nil)

    result = call("google_oauth2", google(uid: "g-unconf", email: @alice.email))

    assert_equal :unconfirmed, result.status
    assert_nil @alice.reload.google_uid
  end

  test "an existing unconfirmed account is not signed in even when the uid matches" do
    @alice.update_columns(confirmed_at: nil, google_uid: "g-alice")

    result = call("google_oauth2", google(uid: "g-alice", email: @alice.email))

    assert_equal :unconfirmed, result.status
  end

  # --- Separation from Calendar ---

  test "social sign-in never changes Google Calendar tokens or sync settings" do
    @alice.update_columns(
      google_access_token: "cal-access",
      google_refresh_token: "cal-refresh",
      google_calendar_email: "cal@example.com",
      calendar_sync_level: "two_way"
    )

    call("google_oauth2", google(uid: "g-cal", email: @alice.email))

    @alice.reload
    assert_equal "cal-access", @alice.google_access_token
    assert_equal "cal-refresh", @alice.google_refresh_token
    assert_equal "cal@example.com", @alice.google_calendar_email
    assert_equal "two_way", @alice.calendar_sync_level
  end

  # --- Failure handling ---

  test "missing email and unknown uid returns failed" do
    result = call("google_oauth2", google(uid: "nobody", email: nil))
    assert_equal :failed, result.status
  end

  test "a different Google identity already stored on the account is a conflict, not an overwrite" do
    @alice.update_columns(google_uid: "g-original")

    result = call("google_oauth2", google(uid: "g-other", email: @alice.email))

    assert_equal :email_in_use, result.status
    assert_equal "g-original", @alice.reload.google_uid
  end

  test "unknown provider is a programming error" do
    assert_raises(ArgumentError) { call("myspace", google) }
  end

  test "name is kept for existing users with a name and filled for new users" do
    call("google_oauth2", google(uid: "g-name", email: @alice.email, name: "Provider Name"))
    assert_equal "Alice Smith", @alice.reload.name

    result = call("google_oauth2", google(uid: "g-new", email: "fresh@example.com", name: "Fresh Name"))
    assert_equal "Fresh Name", result.user.reload.name
  end
end
