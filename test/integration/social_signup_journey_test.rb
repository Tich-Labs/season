# frozen_string_literal: true

require "test_helper"

# User journeys from the Sign Up and Login screens, through the real Rails stack.
# Provider responses are mocked (OmniAuth test mode). These tests check the app's
# wiring, not the provider's. Live verification is a separate step.
class SocialSignupJourneyTest < ActionDispatch::IntegrationTest
  CALLBACKS = {
    google_oauth2: "/users/auth/google_oauth2/callback",
    apple: "/users/auth/apple/callback",
    facebook: "/users/auth/facebook/callback"
  }.freeze

  setup do
    OmniAuth.config.test_mode = true
  end

  teardown do
    OmniAuth.config.test_mode = false
    %i[google_oauth2 facebook apple].each { |p| OmniAuth.config.mock_auth.delete(p) }
  end

  def provider_says(provider, email:, verified:, uid: nil)
    info = {name: "Journey Person", email: email}
    info[:email_verified] = verified unless verified.nil?
    OmniAuth.config.mock_auth[provider] = OmniAuth::AuthHash.new(
      provider: provider.to_s, uid: uid || "uid-#{provider}-#{SecureRandom.hex(4)}", info: info
    )
  end

  def click_from(screen_path, provider, origin)
    get screen_path
    assert_select %(form[action="/users/auth/#{(provider == :google_oauth2) ? "google_oauth2" : provider}"] input[name="origin"][value="#{origin}"])
    post "/users/auth/#{(provider == :google_oauth2) ? "google_oauth2" : provider}", params: {origin: origin}
  end

  def accept_policy_from_gate
    post policy_accept_path, params: {terms_accepted: "1", policy_version: Legal::Versions.current}
  end

  test "Google sign-up from the Sign Up screen: account created, policy accepted, onboarding" do
    email = "journey-google-#{SecureRandom.hex(3)}@example.com"
    click_from(new_registration_path, :google_oauth2, "registration")
    provider_says(:google_oauth2, email: email, verified: true)

    assert_difference -> { User.count }, 1 do
      get CALLBACKS[:google_oauth2]
    end
    follow_redirect!
    assert_redirected_to policy_accept_path

    accept_policy_from_gate
    assert_response :redirect
    follow_redirect!
    assert_response :success
    assert User.find_by!(email: email).policy_accepted?
  end

  test "Apple sign-up from the Sign Up screen: first authorisation without email, after the email is known" do
    email = "journey-apple-#{SecureRandom.hex(3)}@example.com"
    click_from(new_registration_path, :apple, "registration")
    provider_says(:apple, email: email, verified: true)

    get CALLBACKS[:apple]
    follow_redirect!
    assert_redirected_to policy_accept_path
    accept_policy_from_gate
    assert User.find_by!(email: email).policy_accepted?
  end

  test "Facebook sign-up from the Sign Up screen: unconfirmed, no session until email confirmation" do
    email = "journey-fb-#{SecureRandom.hex(3)}@example.com"
    click_from(new_registration_path, :facebook, "registration")
    provider_says(:facebook, email: email, verified: nil)

    get CALLBACKS[:facebook]

    user = User.find_by!(email: email)
    assert_not user.confirmed?
    assert_nil session[:user_id]
    assert_redirected_to new_registration_path
    assert_equal I18n.t("oauth.errors.unconfirmed"), flash[:alert]
  end

  test "Facebook sign-in after the owner confirms the account goes through the policy gate" do
    email = "journey-fb2-#{SecureRandom.hex(3)}@example.com"
    click_from(new_registration_path, :facebook, "registration")
    provider_says(:facebook, email: email, verified: nil)
    get CALLBACKS[:facebook]
    User.find_by!(email: email).confirm

    get CALLBACKS[:facebook]
    follow_redirect!
    assert_redirected_to policy_accept_path
  end

  test "email sign-up from the Sign Up screen records acceptance and needs no second step" do
    email = "journey-email-#{SecureRandom.hex(3)}@example.com"
    get new_registration_path
    assert_select %(input[name="terms_accepted"][type="checkbox"][required])

    post registration_path, params: {
      email: email, password: "securepassword1", password_confirmation: "securepassword1",
      terms_accepted: "1", policy_version: Legal::Versions.current
    }

    assert_redirected_to check_email_registration_path
    assert User.find_by!(email: email).policy_accepted?
  end

  test "Login screen: returning Google user goes straight to the calendar" do
    user = users(:alice)
    user.update_columns(google_uid: "uid-journey-alice")
    click_from(new_session_path, :google_oauth2, "login")
    provider_says(:google_oauth2, email: user.email, verified: true, uid: "uid-journey-alice")

    get CALLBACKS[:google_oauth2]
    assert_redirected_to user_root_path
    follow_redirect!
    assert_response :success
  end

  test "Login screen: cancelled consent returns silently to the login screen" do
    click_from(new_session_path, :google_oauth2, "login")
    OmniAuth.config.mock_auth[:google_oauth2] = :access_denied

    get CALLBACKS[:google_oauth2]

    assert_redirected_to new_session_path
    assert_nil flash[:alert]
  end

  test "Sign Up screen: cancelled consent returns to the Sign Up screen, not Login" do
    click_from(new_registration_path, :google_oauth2, "registration")
    OmniAuth.config.mock_auth[:google_oauth2] = :access_denied

    get CALLBACKS[:google_oauth2]

    assert_redirected_to new_registration_path
    assert_nil flash[:alert]
  end
end
