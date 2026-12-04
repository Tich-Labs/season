# frozen_string_literal: true

require "test_helper"

# Authentication UX: return to the originating screen, distinguish cancellation
# from failure, and prevent repeated submissions. Visual design is unchanged.
class AuthUxTest < ActionDispatch::IntegrationTest
  setup do
    OmniAuth.config.test_mode = true
  end

  teardown do
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth.delete(:google_oauth2)
  end

  def fail_google_with(error)
    OmniAuth.config.mock_auth[:google_oauth2] = error
  end

  # --- origin -----------------------------------------------------------------

  test "login screen social buttons declare the login origin" do
    get new_session_path

    assert_select %(form[action="/users/auth/google_oauth2"] input[name="origin"][value="login"])
    assert_select %(form[action="/users/auth/apple"] input[name="origin"][value="login"])
    assert_select %(form[action="/users/auth/facebook"] input[name="origin"][value="login"])
  end

  test "registration screen social buttons declare the registration origin" do
    get new_registration_path

    assert_select %(form[action="/users/auth/google_oauth2"] input[name="origin"][value="registration"])
    assert_select %(form[action="/users/auth/apple"] input[name="origin"][value="registration"])
    assert_select %(form[action="/users/auth/facebook"] input[name="origin"][value="registration"])
  end

  test "a failure started on the registration screen returns to the registration screen" do
    post user_google_oauth2_omniauth_authorize_path, params: {origin: "registration"}
    fail_google_with(:invalid_credentials)

    get user_google_oauth2_omniauth_callback_path

    assert_redirected_to new_registration_path
    assert_equal I18n.t("oauth.errors.authentication_failed"), flash[:alert]
  end

  test "a failure started on the login screen returns to the login screen" do
    post user_google_oauth2_omniauth_authorize_path, params: {origin: "login"}
    fail_google_with(:invalid_credentials)

    get user_google_oauth2_omniauth_callback_path

    assert_redirected_to new_session_path
  end

  test "an unknown origin falls back to the login screen (no open redirect)" do
    post user_google_oauth2_omniauth_authorize_path, params: {origin: "https://evil.example/steal"}
    fail_google_with(:invalid_credentials)

    get user_google_oauth2_omniauth_callback_path

    assert_redirected_to new_session_path
  end

  # --- cancellation vs failure -----------------------------------------------

  test "a user who cancels consent returns silently to the originating screen" do
    post user_google_oauth2_omniauth_authorize_path, params: {origin: "registration"}
    fail_google_with(:access_denied)

    get user_google_oauth2_omniauth_callback_path

    assert_redirected_to new_registration_path
    assert_nil flash[:alert], "cancellation must not show an error"
  end

  test "a genuine failure still shows the authentication-failed message" do
    fail_google_with(:invalid_credentials)

    get user_google_oauth2_omniauth_callback_path

    assert_redirected_to new_session_path
    assert_equal I18n.t("oauth.errors.authentication_failed"), flash[:alert]
  end

  test "cancellation is recognised for Google, Facebook and Apple codes" do
    controller = Users::OmniauthCallbacksController.new
    assert controller.send(:cancellation?, :access_denied)
    assert controller.send(:cancellation?, "user_cancelled_authorize")
    assert_not controller.send(:cancellation?, :invalid_credentials)
    assert_not controller.send(:cancellation?, nil)
  end

  # --- repeated submissions ----------------------------------------------------

  test "social sign-in forms are guarded against repeated submission" do
    get new_session_path

    %w[google_oauth2 apple facebook].each do |provider|
      assert_select %(form[action="/users/auth/#{provider}"][data-controller="submit-guard"][data-action="submit->submit-guard#start"])
    end
  end

  test "email sign-in and sign-up forms are guarded against repeated submission" do
    get new_session_path
    assert_select %(form#email-login-form[data-controller="submit-guard"])

    get new_registration_path
    assert_select %(form[action="/registration"][data-controller="submit-guard"])
  end

  test "the submit guard controller ships with the app" do
    assert Rails.root.join("app/javascript/controllers/submit_guard_controller.js").exist?
  end
end

class AuthErrorDisplayTest < ActionDispatch::IntegrationTest
  setup { OmniAuth.config.test_mode = true }

  teardown do
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth.delete(:google_oauth2)
  end

  test "a failed social sign-up shows the localised failure message on the Sign Up screen" do
    post user_google_oauth2_omniauth_authorize_path, params: {origin: "registration"}
    OmniAuth.config.mock_auth[:google_oauth2] = :invalid_credentials

    get user_google_oauth2_omniauth_callback_path
    assert_redirected_to new_registration_path
    follow_redirect!

    assert_select "p", text: I18n.t("oauth.errors.authentication_failed")
  end
end

class LegalPagesAccessTest < ActionDispatch::IntegrationTest
  test "policy pages stay readable for a signed-in user whose onboarding is incomplete" do
    user = users(:alice)
    user.update_columns(birthday: nil)
    sign_in_as(user)

    get "/terms"

    assert_response :success
  end
end
