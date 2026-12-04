# frozen_string_literal: true

require "test_helper"

# Option B (approved): vertically stacked, consistently sized, labelled social
# authentication buttons, shared by Login and Sign Up.
class SocialAuthComponentTest < ActionDispatch::IntegrationTest
  ORDER = [
    {path: "/users/auth/apple", name: "Apple"},
    {path: "/users/auth/facebook", name: "Facebook"},
    {path: "/users/auth/google_oauth2", name: "Google"}
  ].freeze

  def assert_option_b(origin:)
    doc = Nokogiri::HTML(response.body)
    container = doc.at_css("[data-social-auth]")
    assert container, "shared social auth component missing"
    assert_includes container["class"], "flex-col", "buttons must be vertically stacked"

    forms = container.css("form")
    assert_equal ORDER.pluck(:path), forms.pluck("action"), "provider order"

    ORDER.each_with_index do |provider, i|
      form = forms[i]
      assert_equal "post", form["method"]
      assert_equal origin, form.at_css(%(input[name="origin"]))["value"]
      assert_equal "submit-guard", form["data-controller"]
      assert_equal "submit->submit-guard#start", form["data-action"]

      button = form.at_css("button")
      assert_equal "Continue with #{provider[:name]}", button.text.strip,
        "visible label must be the approved text"
      assert_nil button["aria-label"], "visible text is the accessible name"
      assert_includes button["class"], "h-[52px]"
      assert_includes button["class"], "w-full"
    end
  end

  test "Login screen shows the three stacked, labelled provider buttons" do
    get new_session_path

    assert_option_b(origin: "login")
  end

  test "Sign Up screen shows the same component with the registration origin" do
    get new_registration_path

    assert_option_b(origin: "registration")
  end

  test "the Google button uses the official G artwork" do
    get new_session_path

    assert_select %(form[action="/users/auth/google_oauth2"] img[src*="google-g-official"])
  end

  test "the component is rendered from one shared partial" do
    get new_session_path
    login_html = Nokogiri::HTML(response.body).at_css("[data-social-auth]").to_html

    get new_registration_path
    signup_html = Nokogiri::HTML(response.body).at_css("[data-social-auth]").to_html

    assert_equal login_html.gsub(/origin[^>]*/, ""), signup_html.gsub(/origin[^>]*/, "")
  end

  test "the Login and Sign Up email forms and policy checkbox are unchanged" do
    get new_session_path
    assert_select %(form#email-login-form input[type="email"])

    get new_registration_path
    assert_select %(input[name="terms_accepted"][type="checkbox"][required])
  end
end
