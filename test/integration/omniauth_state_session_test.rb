# frozen_string_literal: true

require "test_helper"

# OmniAuth stores the OAuth `state` in the Rails session and compares it on the
# callback. Apple's form_post callback is a cross-site POST, so a SameSite=Lax
# session cookie is not sent with it. These tests pin that dependency at the
# strategy level, without contacting any provider.
class OmniauthStateSessionTest < ActiveSupport::TestCase
  APP = ->(_env) { [200, {}, ["ok"]] }

  setup do
    @original_on_failure = OmniAuth.config.on_failure
    # Record the failure in the env instead of rendering the Rails failure route.
    OmniAuth.config.on_failure = ->(env) { [302, {"Location" => "/failed"}, []] }
  end

  teardown do
    OmniAuth.config.on_failure = @original_on_failure
  end

  def callback_env(state:, session:)
    env = Rack::MockRequest.env_for("http://www.example.com/users/auth/google_oauth2/callback?state=#{state}&code=unused")
    env["rack.session"] = session
    env
  end

  # With no session state, omniauth-oauth2 compares against nil and raises
  # NoMethodError, which OmniAuth's generic rescue converts into a failure. The
  # outcome is still a rejection (no auth hash is produced), but it is not an
  # explicit state check. Asserting the outcome keeps this test valid if the
  # gem later reports it as csrf_detected.
  test "callback without the initiating session is rejected and produces no auth hash" do
    strategy = OmniAuth::Strategies::GoogleOauth2.new(APP, "client-id", "client-secret", path_prefix: "/users/auth")
    env = callback_env(state: "attacker-state", session: {})

    strategy.call!(env)

    assert env["omniauth.error"].present?, "callback must fail"
    assert_nil env["omniauth.auth"]
  end

  test "callback whose state does not match the session is rejected as csrf_detected" do
    strategy = OmniAuth::Strategies::GoogleOauth2.new(APP, "client-id", "client-secret", path_prefix: "/users/auth")
    env = callback_env(state: "forged", session: {"omniauth.state" => "expected"})

    strategy.call!(env)

    assert_equal :csrf_detected, env["omniauth.error.type"]
  end
end
