# frozen_string_literal: true

require "test_helper"

# Regression coverage for the social sign-in entry points on the login and
# registration screens (web). Native shells render the same pages, so these
# assertions also describe the iOS and Android WebView entry points.
class SocialEntryPointsTest < ActionDispatch::IntegrationTest
  PROVIDERS = {
    "apple" => {path: "/users/auth/apple", name: "Apple"},
    "facebook" => {path: "/users/auth/facebook", name: "Facebook"},
    "google_oauth2" => {path: "/users/auth/google_oauth2", name: "Google"}
  }.freeze

  test "login screen offers Apple, Facebook and Google sign-in" do
    get new_session_path

    assert_response :success
    assert_social_entry_points
  end

  test "registration screen offers Apple, Facebook and Google sign-up" do
    get new_registration_path

    assert_response :success
    assert_social_entry_points
  end

  test "social buttons submit with POST and bypass Turbo" do
    get new_session_path

    PROVIDERS.each_value do |provider|
      form = Nokogiri::HTML(response.body).at_css(%(form[action="#{provider[:path]}"]))
      assert form, "missing form for #{provider[:path]}"
      assert_equal "post", form["method"]
      assert_equal "false", form.at_css("button")["data-turbo"]
    end
  end

  test "email/password login form is still present alongside social buttons" do
    get new_session_path

    assert_select %(form#email-login-form input[name="user[email]"], form#email-login-form input[name="email"])
    assert_select "input[type=password]"
  end

  test "registration keeps the email form and terms checkbox next to social buttons" do
    get new_registration_path

    assert_select %(input[name="terms_accepted"][type="checkbox"][required])
    assert_select %(input[name="user[email]"], input#email)
  end

  test "social sign-up is gated until the terms and privacy policy are accepted" do
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2", uid: "entry-point-google", info: {name: "Entry Point", email: "entry-point@example.com", email_verified: true}
    )

    get "/users/auth/google_oauth2/callback"
    follow_redirect!

    assert_redirected_to "/policy/accept"
    assert_not User.find_by!(email: "entry-point@example.com").policy_accepted?
  ensure
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth.delete(:google_oauth2)
  end

  private

  # Option B: the visible label is the accessible name ("Continue with <provider>").
  def assert_social_entry_points(label_key: nil)
    doc = Nokogiri::HTML(response.body)

    PROVIDERS.each_value do |provider|
      button = doc.at_css(%(form[action="#{provider[:path]}"] button))
      assert button, "no #{provider[:name]} button on #{request.path}"
      expected_label = I18n.t("shared.social_auth.continue_with", provider: provider[:name])
      assert_equal expected_label, button.text.strip, "unexpected visible label for #{provider[:name]}"
    end
  end
end
