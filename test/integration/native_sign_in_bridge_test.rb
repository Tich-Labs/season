# frozen_string_literal: true

require "test_helper"

# Native sign-in bridge: the system browser returns the ticket (or a reason) to the app
# through the callback scheme, in a URL fragment. Provider responses are mocked.
class NativeSignInBridgeTest < ActionDispatch::IntegrationTest
  SCHEME = "com.onrender.seasonv2.rubynative://native/callback"

  setup do
    @alice = users(:alice)
    @challenge = Base64.urlsafe_encode64(Digest::SHA256.digest("v" * 43), padding: false)
    OmniAuth.config.test_mode = true
  end

  teardown do
    OmniAuth.config.test_mode = false
    %i[google_oauth2 facebook apple].each { |p| OmniAuth.config.mock_auth.delete(p) }
  end

  def start_native(screen: "login")
    post "/users/auth/google_oauth2", params: {origin: "native:#{@challenge}:#{screen}"}
  end

  def provider_says(response)
    OmniAuth.config.mock_auth[:google_oauth2] = response
  end

  test "a successful native sign-in returns the ticket to the app's callback scheme in the fragment" do
    start_native
    provider_says(OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "g-bridge",
      info: {name: "Bridge", email: "bridge-#{SecureRandom.hex(3)}@example.com", email_verified: true}))

    get "/users/auth/google_oauth2/callback"

    assert_response :success
    assert_includes response.body, "#{SCHEME}#ticket="
    assert_no_match %r{Location}i, response.headers.keys.join(",")
  end

  test "the Sign Up screen origin is accepted and the ticket is issued the same way" do
    start_native(screen: "registration")
    provider_says(OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "g-bridge-reg",
      info: {name: "Bridge", email: "bridge-reg-#{SecureRandom.hex(3)}@example.com", email_verified: true}))

    get "/users/auth/google_oauth2/callback"

    assert_includes response.body, "#{SCHEME}#ticket="
  end

  test "a user cancel returns to the app with error=cancelled and issues no ticket" do
    start_native
    provider_says(:access_denied)

    get "/users/auth/google_oauth2/callback"

    assert_response :success
    assert_includes response.body, "#{SCHEME}#error=cancelled"
    assert_equal 0, NativeLoginTicket.count
  end

  test "a provider failure returns error=failed to the app" do
    start_native
    provider_says(:invalid_credentials)

    get "/users/auth/google_oauth2/callback"

    assert_includes response.body, "#{SCHEME}#error=failed"
  end

  test "an unconfirmed account returns error=unconfirmed and no ticket" do
    @alice.update_columns(confirmed_at: nil)
    start_native
    provider_says(OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "g-unconf-native",
      info: {name: "X", email: @alice.email, email_verified: true}))

    get "/users/auth/google_oauth2/callback"

    assert_includes response.body, "#{SCHEME}#error=unconfirmed"
    assert_equal 0, NativeLoginTicket.count
  end

  test "an identity that cannot be associated returns error=email_in_use" do
    start_native
    provider_says(OmniAuth::AuthHash.new(provider: "google_oauth2", uid: "g-fb-style",
      info: {name: "X", email: @alice.email, email_verified: false}))

    get "/users/auth/google_oauth2/callback"

    assert_includes response.body, "#{SCHEME}#error=email_in_use"
  end

  test "the bridge page never redirects with the ticket in a Location header" do
    start_native
    provider_says(:access_denied)
    get "/users/auth/google_oauth2/callback"

    assert_nil response.headers["Location"]
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "an unknown origin screen is refused and falls back to the login screen" do
    post "/users/auth/google_oauth2", params: {origin: "native:#{@challenge}:evil"}
    provider_says(:access_denied)

    get "/users/auth/google_oauth2/callback"

    assert_response :redirect
    assert_equal "/session/new", URI(response.location).path
  end
end

class NativeSignInErrorDisplayTest < ActionDispatch::IntegrationTest
  test "the login screen shows the localised reason returned by a native sign-in" do
    get "/session/new", params: {native_error: "unconfirmed"}

    assert_select "p", text: I18n.t("oauth.errors.unconfirmed")
  end

  test "the Sign Up screen shows the localised reason returned by a native sign-up" do
    get "/registration/new", params: {native_error: "failed"}

    assert_select "p", text: I18n.t("oauth.errors.authentication_failed")
  end

  test "an unknown native_error value is ignored (no message, no injection)" do
    get "/session/new", params: {native_error: "<script>x</script>"}

    assert_response :success
    assert_select "p", text: /script/, count: 0
  end
end

class NativeSignInButtonsTest < ActionDispatch::IntegrationTest
  NATIVE_UA = "Mozilla/5.0 (iPhone) Season Native Hotwire Native iOS; Turbo Native iOS"

  test "in the native app each provider button intercepts the click for the bridge" do
    get "/session/new", headers: {"User-Agent" => NATIVE_UA}

    assert_select %(form[action="/users/auth/apple"] button[data-controller="native-sign-in"][data-action="click->native-sign-in#start"][data-native-sign-in-provider-value="apple"])
    assert_select %(form[action="/users/auth/google_oauth2"] button[data-native-sign-in-screen-value="login"])
  end

  test "on the Sign Up screen the native buttons carry the registration screen" do
    get "/registration/new", headers: {"User-Agent" => NATIVE_UA}

    assert_select %(form[action="/users/auth/facebook"] button[data-native-sign-in-screen-value="registration"])
  end

  test "in a web browser the buttons are plain form submissions (no native interception)" do
    get "/session/new"

    assert_select %(form[action="/users/auth/apple"] button[data-controller="native-sign-in"]), count: 0
    assert_select %(form[action="/users/auth/apple"] button[data-turbo="false"])
  end
end
