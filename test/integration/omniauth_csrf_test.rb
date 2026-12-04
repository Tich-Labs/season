# frozen_string_literal: true

require "test_helper"

# OmniAuth request-phase CSRF validation must run with forgery protection ON.
# The shared test environment disables it, so these tests enable it explicitly.
class OmniauthCsrfTest < ActionDispatch::IntegrationTest
  NATIVE_UA = "Season Native/1.0 (iPhone; iOS 18.0)"
  GOOGLE_INITIATE = "/users/auth/google_oauth2"

  setup do
    @original_forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    OmniAuth.config.test_mode = false
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @original_forgery_protection
    OmniAuth.config.test_mode = false
  end

  test "initiation with a valid CSRF token redirects to the provider" do
    token = csrf_token_from_login_page

    post GOOGLE_INITIATE, params: {authenticity_token: token}

    assert_response :redirect
    assert_equal "accounts.google.com", URI(response.location).host
  end

  test "initiation without a CSRF token is rejected" do
    get "/session/new"

    post GOOGLE_INITIATE

    assert_rejected_before_provider
  end

  test "initiation with an invalid CSRF token is rejected" do
    get "/session/new"

    post GOOGLE_INITIATE, params: {authenticity_token: "forged-token"}

    assert_rejected_before_provider
  end

  test "native user agent does not bypass CSRF validation when the token is missing" do
    get "/session/new"

    post GOOGLE_INITIATE, headers: {"User-Agent" => NATIVE_UA}

    assert_rejected_before_provider
  end

  test "native user agent does not bypass CSRF validation when the token is invalid" do
    get "/session/new"

    post GOOGLE_INITIATE, params: {authenticity_token: "forged-token"}, headers: {"User-Agent" => NATIVE_UA}

    assert_rejected_before_provider
  end

  test "no user-agent based CSRF override is defined on OmniAuth strategies" do
    assert_not OmniAuth::Strategy.method_defined?(:verified_request?),
      "verified_request? must not be overridden; OmniAuth uses OmniAuth.config.request_validation_phase"
    assert_not OmniAuth::Strategy.private_method_defined?(:native_request?),
      "native_request? (UA-based bypass helper) must not exist"
  end

  test "OmniAuth request validation is delegated to the rails_csrf_protection verifier" do
    assert_kind_of OmniAuth::RailsCsrfProtection::TokenVerifier, OmniAuth.config.request_validation_phase
  end

  private

  # OmniAuth turns the CSRF failure into its failure route (login page) and
  # never redirects to the provider.
  def assert_rejected_before_provider
    assert_response :redirect
    assert_equal "/session/new", URI(response.location).path
  end

  # Per-form CSRF tokens are bound to the form action, so read the token from
  # the Google form specifically (not the first token on the page).
  def csrf_token_from_login_page
    get "/session/new"
    token = Nokogiri::HTML(response.body)
      .at_css(%(form[action="#{GOOGLE_INITIATE}"] input[name="authenticity_token"]))&.[]("value")
    assert token.present?, "expected a CSRF token on the Google sign-in form"
    token
  end
end
