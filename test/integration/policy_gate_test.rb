# frozen_string_literal: true

require "test_helper"

# Shared server-side policy gate. Applies to every authentication method
# (email, Google, Facebook, Apple) and every platform (web and Hotwire Native),
# because the check is on the session user, not on how they signed in.
class PolicyGateTest < ActionDispatch::IntegrationTest
  CALLBACKS = {
    google_oauth2: "/users/auth/google_oauth2/callback",
    facebook: "/users/auth/facebook/callback",
    apple: "/users/auth/apple/callback"
  }.freeze

  UID_COLUMNS = {
    google_oauth2: "google_uid",
    facebook: "facebook_uid",
    apple: "apple_uid"
  }.freeze

  setup do
    @alice = users(:alice)
    @alice.policy_acceptances.delete_all
    OmniAuth.config.test_mode = true
  end

  teardown do
    OmniAuth.config.test_mode = false
    %i[google_oauth2 facebook apple].each { |p| OmniAuth.config.mock_auth.delete(p) }
  end

  # --- helpers ---------------------------------------------------------------

  def accept_current!(user)
    result = PolicyAcceptanceRecorder.call(
      user: user, language: "en", source: "email_registration", policy_version: Legal::Versions.current
    )
    assert result.success?, "setup failed to record acceptance"
  end

  def mock_provider(provider, uid:, email:, verified:)
    info = {name: "Provider Person", email: email}
    info[:email_verified] = verified unless verified.nil?
    OmniAuth.config.mock_auth[provider] = OmniAuth::AuthHash.new(provider: provider.to_s, uid: uid, info: info)
  end

  def social_sign_up(provider, email:, verified: true)
    mock_provider(provider, uid: "uid-#{provider}-#{SecureRandom.hex(4)}", email: email, verified: verified)
    get CALLBACKS.fetch(provider)
  end

  def assert_gated(path)
    get path
    assert_redirected_to policy_accept_path, "expected #{path} to be gated"
  end

  def assert_not_gated(path, method: :get)
    send(method, path)
    location = response.redirect? ? URI(response.location).path : nil
    assert_not_equal policy_accept_path, location, "#{method.upcase} #{path} must not be gated"
  end

  def with_policy_version(version, digest: "b" * 64, &block)
    stub_class_method(Legal::Versions, :current, -> { version }) do
      stub_class_method(Legal::Versions, :registered_digest, ->(**) { digest }, &block)
    end
  end

  # --- new registrations: email ---------------------------------------------

  test "email sign-up with the checkbox and current version records acceptance without a second step" do
    post registration_path, params: {
      email: "gate-email@example.com", password: "securepassword1", password_confirmation: "securepassword1",
      terms_accepted: "1", policy_version: Legal::Versions.current
    }

    user = User.find_by!(email: "gate-email@example.com")
    assert user.policy_accepted?
    assert_redirected_to check_email_registration_path
  end

  test "email sign-up without the checkbox is rejected and creates no account" do
    assert_no_difference -> { User.count } do
      post registration_path, params: {
        email: "gate-nocheck@example.com", password: "securepassword1", password_confirmation: "securepassword1",
        policy_version: Legal::Versions.current
      }
    end

    assert_response :unprocessable_entity
  end

  test "email sign-up with a stale policy version is rejected and creates no account" do
    assert_no_difference -> { User.count } do
      post registration_path, params: {
        email: "gate-stale@example.com", password: "securepassword1", password_confirmation: "securepassword1",
        terms_accepted: "1", policy_version: "0.1"
      }
    end

    assert_response :unprocessable_entity
  end

  # --- new registrations: every provider -------------------------------------

  %i[google_oauth2 apple].each do |provider|
    test "#{provider} sign-up creates a verified account that is gated until policy acceptance" do
      social_sign_up(provider, email: "new-#{provider}@example.com")

      user = User.find_by!(email: "new-#{provider}@example.com")
      assert user.confirmed?
      assert_not user.policy_accepted?
      follow_redirect!
      assert_redirected_to policy_accept_path
    end
  end

  # Facebook does not expose a verified-email flag, so its sign-up is unconfirmed.
  # It cannot sign in (no session) until the owner confirms. The policy gate then
  # applies to the first session.
  test "facebook sign-up creates an unconfirmed account with no session" do
    social_sign_up(:facebook, email: "new-facebook@example.com", verified: nil)

    user = User.find_by!(email: "new-facebook@example.com")
    assert_not user.confirmed?
    assert_nil session[:user_id]
  end

  test "facebook sign-in after confirmation is gated until policy acceptance" do
    social_sign_up(:facebook, email: "new-facebook@example.com", verified: nil)
    User.find_by!(email: "new-facebook@example.com").confirm

    get CALLBACKS.fetch(:facebook)
    follow_redirect!

    assert_redirected_to policy_accept_path
  end

  %i[google_oauth2 facebook apple].each do |provider|
    test "#{provider} sign-in for an existing accepted account is not gated" do
      accept_current!(@alice)
      uid = "uid-#{provider}-alice"
      @alice.update_columns(UID_COLUMNS.fetch(provider) => uid)
      mock_provider(provider, uid: uid, email: @alice.email, verified: true)
      get CALLBACKS.fetch(provider)

      assert_not_gated(user_root_path)
    end
  end

  # --- existing accounts ----------------------------------------------------

  test "existing account without acceptance is gated on a protected page" do
    sign_in_as(@alice)

    assert_gated(user_root_path)
  end

  test "existing account with the current acceptance is not gated" do
    accept_current!(@alice)
    sign_in_as(@alice)

    assert_not_gated(user_root_path)
  end

  test "password login keeps working; the session is established and the user is then asked to accept" do
    post session_path, params: {email: @alice.email, password: "password123"}

    assert_equal @alice.id, session[:user_id]
    follow_redirect!
    assert_redirected_to policy_accept_path
  end

  test "a changed policy version prompts an already-accepted user once" do
    accept_current!(@alice)
    sign_in_as(@alice)

    with_policy_version("2.0") do
      assert_gated(user_root_path)
    end
  end

  test "onboarding pages are gated too, so health-relevant data cannot be entered before acceptance" do
    sign_in_as(@alice)
    get onboarding_path(2)

    assert_redirected_to policy_accept_path
  end

  # --- acceptance step -------------------------------------------------------

  test "declined acceptance (no checkbox) is rejected with 422, records nothing, and stays gated" do
    sign_in_as(@alice)

    assert_no_difference -> { PolicyAcceptance.count } do
      post policy_accept_path, params: {policy_version: Legal::Versions.current}
    end

    assert_response :unprocessable_entity
    assert_gated(user_root_path)
  end

  test "accepting records terms and privacy for the current version and continues to the app" do
    sign_in_as(@alice)

    assert_difference -> { PolicyAcceptance.count }, 2 do
      post policy_accept_path, params: {terms_accepted: "1", policy_version: Legal::Versions.current}
    end

    assert @alice.reload.policy_accepted?
    assert_not_gated(user_root_path)
  end

  test "submitting acceptance for a superseded version is rejected" do
    sign_in_as(@alice)

    assert_no_difference -> { PolicyAcceptance.count } do
      post policy_accept_path, params: {terms_accepted: "1", policy_version: "0.1"}
    end

    assert_response :unprocessable_entity
  end

  test "the acceptance page loads for a gated user (no redirect loop)" do
    sign_in_as(@alice)

    get policy_accept_path
    assert_response :success
  end

  # --- allow-list ------------------------------------------------------------

  test "terms, privacy and legal pages remain reachable without acceptance" do
    sign_in_as(@alice)

    assert_not_gated(terms_path)
    assert_not_gated(privacy_path)
    assert_not_gated("/legal/terms")
  end

  test "account view, data export and account deletion remain reachable without acceptance" do
    sign_in_as(@alice)

    assert_not_gated(account_path)
    assert_not_gated(export_account_path)
    assert_not_gated(account_deletion_path)
  end

  test "logout works for a gated user" do
    sign_in_as(@alice)

    delete session_path
    assert_nil session[:user_id]
    assert_not_gated(user_root_path)
  end

  test "health check and app-link files remain reachable" do
    assert_not_gated("/up")
    assert_not_gated("/.well-known/assetlinks.json")
  end

  test "direct request to a protected endpoint is redirected, not served" do
    sign_in_as(@alice)

    get user_root_path
    assert_redirected_to policy_accept_path
  end

  private

  def policy_accept_path = "/policy/accept"
end
