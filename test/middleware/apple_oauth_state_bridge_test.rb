# frozen_string_literal: true

require "test_helper"

class AppleOauthStateBridgeTest < ActiveSupport::TestCase
  COOKIE = AppleOauthStateBridge::COOKIE_NAME

  # Stand-in for OmniAuth's request phase: writes the attempt's state/nonce.
  AUTHORIZE_APP = lambda do |env|
    env["rack.session"]["omniauth.state"] = "state-abc"
    env["rack.session"]["omniauth.nonce"] = "nonce-xyz"
    [302, {"location" => "https://appleid.apple.com/auth/authorize"}, []]
  end

  # Stand-in for the callback: records what the strategy would see.
  def callback_app(seen)
    lambda do |env|
      seen[:state] = env["rack.session"]["omniauth.state"]
      seen[:nonce] = env["rack.session"]["omniauth.nonce"]
      [200, {}, []]
    end
  end

  def run_request(path, method:, app:, cookie: nil, session: {})
    env = Rack::MockRequest.env_for(path, method: method)
    env["rack.session"] = session
    env["HTTP_COOKIE"] = "#{COOKIE}=#{cookie}" if cookie
    status, headers, _body = AppleOauthStateBridge.new(app).call(env)
    [status, headers, env]
  end

  def set_cookie_header(headers)
    Array(headers["set-cookie"]).join("\n")
  end

  def bridge_cookie_value(headers)
    set_cookie_header(headers)[/#{COOKIE}=([^;\n]+)/o, 1]
  end

  test "the authorize response sets a SameSite=None, Secure, HttpOnly cookie scoped to the Apple endpoints" do
    _status, headers, = run_request("/users/auth/apple", method: "POST", app: AUTHORIZE_APP)

    cookie = set_cookie_header(headers)
    assert_match(/#{COOKIE}=/o, cookie)
    assert_match(/samesite=none/i, cookie)
    assert_match(/secure/i, cookie)
    assert_match(/httponly/i, cookie)
    assert_match(%r{path=/users/auth/apple}, cookie)
    assert_match(/max-age=600/i, cookie)
  end

  test "the callback restores the attempt's state and nonce into the session" do
    _s, auth_headers, = run_request("/users/auth/apple", method: "POST", app: AUTHORIZE_APP)
    value = bridge_cookie_value(auth_headers)
    assert value.present?

    seen = {}
    run_request("/users/auth/apple/callback", method: "POST", app: callback_app(seen), cookie: value)

    assert_equal "state-abc", seen[:state]
    assert_equal "nonce-xyz", seen[:nonce]
  end

  test "the callback clears the cookie so it can be used only once" do
    _s, auth_headers, = run_request("/users/auth/apple", method: "POST", app: AUTHORIZE_APP)
    value = bridge_cookie_value(auth_headers)

    _s, callback_headers, = run_request("/users/auth/apple/callback", method: "POST",
      app: callback_app({}), cookie: value)

    assert_match(/#{COOKIE}=;/o, set_cookie_header(callback_headers))
    assert_match(/max-age=0|expires=Thu, 01 Jan 1970/i, set_cookie_header(callback_headers))
  end

  test "a tampered cookie restores nothing" do
    _s, auth_headers, = run_request("/users/auth/apple", method: "POST", app: AUTHORIZE_APP)
    value = bridge_cookie_value(auth_headers)
    forged = value.sub(/\A(.)/) { ($1 == "A") ? "B" : "A" }

    seen = {}
    run_request("/users/auth/apple/callback", method: "POST", app: callback_app(seen), cookie: forged)

    assert_nil seen[:state]
    assert_nil seen[:nonce]
  end

  test "a cookie older than the TTL restores nothing" do
    _s, auth_headers, = run_request("/users/auth/apple", method: "POST", app: AUTHORIZE_APP)
    value = bridge_cookie_value(auth_headers)

    seen = {}
    travel(AppleOauthStateBridge::TTL + 1.minute) do
      run_request("/users/auth/apple/callback", method: "POST", app: callback_app(seen), cookie: value)
    end

    assert_nil seen[:state]
  end

  test "a callback without the cookie restores nothing" do
    seen = {}
    run_request("/users/auth/apple/callback", method: "POST", app: callback_app(seen))

    assert_nil seen[:state]
  end

  test "the bridge never sets or changes the Rails session cookie" do
    _s, headers, = run_request("/users/auth/apple", method: "POST", app: AUTHORIZE_APP)

    assert_no_match(/_season_session=/, set_cookie_header(headers))
  end

  test "the Rails session cookie policy is unchanged (SameSite=Lax, HttpOnly)" do
    options = Rails.application.config.session_options
    assert_equal :lax, options[:same_site]
    assert options[:httponly]
  end

  test "other providers are not affected" do
    _s, headers, = run_request("/users/auth/google_oauth2", method: "POST", app: AUTHORIZE_APP)

    assert_no_match(/#{COOKIE}=/o, set_cookie_header(headers))
  end

  test "a state already in the session is not overwritten by the cookie" do
    _s, auth_headers, = run_request("/users/auth/apple", method: "POST", app: AUTHORIZE_APP)
    value = bridge_cookie_value(auth_headers)

    seen = {}
    run_request("/users/auth/apple/callback", method: "POST", app: callback_app(seen),
      cookie: value, session: {"omniauth.state" => "already-here"})

    assert_equal "already-here", seen[:state]
  end
end
