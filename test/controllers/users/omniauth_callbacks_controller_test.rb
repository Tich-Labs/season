# frozen_string_literal: true

require "test_helper"

# Maps OauthSignInService outcomes to HTTP responses. Provider responses are
# mocked with OmniAuth test mode; this is NOT live provider verification.
class Users::OmniauthCallbacksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @alice = users(:alice)
    OmniAuth.config.test_mode = true
  end

  teardown do
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth.delete(:google_oauth2)
    OmniAuth.config.mock_auth.delete(:facebook)
    OmniAuth.config.mock_auth.delete(:apple)
  end

  def mock(provider, uid:, email:, verified: nil, name: "Provider Name")
    info = {name: name, email: email}
    info[:email_verified] = verified unless verified.nil?
    OmniAuth.config.mock_auth[provider] = OmniAuth::AuthHash.new(provider: provider.to_s, uid: uid, info: info)
  end

  def callback_path(provider)
    send("user_#{provider}_omniauth_callback_path")
  end

  test "verified new Google user is signed in and redirected into the app" do
    mock(:google_oauth2, uid: "g-new", email: "fresh@example.com", verified: true)

    assert_difference -> { User.count }, 1 do
      get callback_path(:google_oauth2)
    end

    assert_response :redirect
    assert_no_match %r{/session/new}, response.location
    assert session[:user_id].present?
  end

  test "returning Google user is signed in without creating an account" do
    @alice.update_columns(google_uid: "g-alice")
    mock(:google_oauth2, uid: "g-alice", email: @alice.email, verified: true)

    assert_no_difference -> { User.count } do
      get callback_path(:google_oauth2)
    end

    assert_equal @alice.id, session[:user_id]
  end

  test "verified Google email links to an existing confirmed account and signs in" do
    mock(:google_oauth2, uid: "g-link", email: @alice.email, verified: true)

    get callback_path(:google_oauth2)

    assert_equal @alice.id, session[:user_id]
    assert_equal "g-link", @alice.reload.google_uid
  end

  test "unverified Facebook email does not sign into an existing account" do
    mock(:facebook, uid: "fb-1", email: @alice.email)

    get callback_path(:facebook)

    assert_nil session[:user_id]
    assert_redirected_to new_session_path
    assert_equal I18n.t("oauth.errors.email_in_use"), flash[:alert]
    assert_nil @alice.reload.facebook_uid
  end

  test "an existing unconfirmed account is not signed in via OAuth" do
    @alice.update_columns(confirmed_at: nil)
    mock(:google_oauth2, uid: "g-unconf", email: @alice.email, verified: true)

    get callback_path(:google_oauth2)

    assert_nil session[:user_id]
    assert_redirected_to new_session_path
    assert_equal I18n.t("oauth.errors.unconfirmed"), flash[:alert]
  end

  test "a new unverified Facebook account is created unconfirmed and not signed in" do
    mock(:facebook, uid: "fb-new", email: "unverified@example.com")

    assert_difference -> { User.count }, 1 do
      get callback_path(:facebook)
    end

    assert_nil session[:user_id]
    assert_equal I18n.t("oauth.errors.unconfirmed"), flash[:alert]
  end

  test "Google account without a verified email is rejected with the email-required message" do
    mock(:google_oauth2, uid: "g-noemail", email: nil, verified: false)

    assert_no_difference -> { User.count } do
      get callback_path(:google_oauth2)
    end

    assert_nil session[:user_id]
    assert_redirected_to new_session_path
  end

  test "a failed provider response redirects to sign-in without a session" do
    OmniAuth.config.mock_auth[:google_oauth2] = :invalid_credentials

    get callback_path(:google_oauth2)

    assert_nil session[:user_id]
    assert_redirected_to new_session_path
    assert_equal I18n.t("oauth.errors.authentication_failed"), flash[:alert]
  end

  test "password login still works for a user who was linked to Google" do
    @alice.update_columns(google_uid: "g-alice")

    post session_path, params: {email: @alice.email, password: "password123"}

    assert_equal @alice.id, session[:user_id]
  end
end
