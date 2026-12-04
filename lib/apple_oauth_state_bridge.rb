# frozen_string_literal: true

# Carries the OmniAuth state and nonce of one Sign in with Apple attempt from
# the request phase to the callback, using a dedicated cookie.
#
# Why: Apple returns the callback as a cross-site POST (response_mode=form_post).
# Browsers do not send SameSite=Lax cookies on cross-site POSTs, so the Rails
# session cookie is missing on the callback and OmniAuth rejects every Apple
# sign-in with csrf_detected. This cookie is SameSite=None; Secure; HttpOnly and
# scoped to the Apple endpoints. The Rails session cookie is not changed.
#
# Security:
# - The cookie holds only this attempt's state and nonce, signed (tamper-proof)
#   and expiring after TTL.
# - It is cleared by the callback, so it is single-use.
# - OmniAuth still compares the state. A missing, forged or expired cookie
#   restores nothing and the callback is rejected.
#
# Loaded from config/initializers/apple_oauth_state_bridge.rb (app autoloading
# is not yet configured while initializers run).
class AppleOauthStateBridge
  COOKIE_NAME = "season_apple_oauth"
  COOKIE_PATH = "/users/auth/apple"
  AUTHORIZE_PATH = "/users/auth/apple"
  CALLBACK_PATH = "/users/auth/apple/callback"
  TTL = 10.minutes
  CARRIED_KEYS = %w[omniauth.state omniauth.nonce].freeze
  STATE_KEY = "omniauth.state"
  NONCE_KEY = "omniauth.nonce"

  def self.verifier
    @verifier ||= ActiveSupport::MessageVerifier.new(
      Rails.application.key_generator.generate_key("apple oauth state bridge", 32),
      url_safe: true,
      serializer: JSON
    )
  end

  def initialize(app)
    @app = app
  end

  def call(env)
    request = Rack::Request.new(env)

    if request.path_info == CALLBACK_PATH
      restore_from_cookie(request, env)
      status, headers, body = @app.call(env)
      expire_cookie(headers)
      return [status, headers, body]
    end

    status, headers, body = @app.call(env)
    store_in_cookie(env, headers) if request.path_info == AUTHORIZE_PATH && request.post?
    [status, headers, body]
  end

  private

  def restore_from_cookie(request, env)
    session = env["rack.session"]
    return if session.nil? || session[STATE_KEY].present?

    value = request.cookies[COOKIE_NAME]
    return if value.blank?

    payload = self.class.verifier.verified(value)
    return unless payload.is_a?(Hash)

    CARRIED_KEYS.each do |key|
      session[key] = payload[key] if payload[key].present?
    end
  end

  def store_in_cookie(env, headers)
    session = env["rack.session"]
    return if session.nil? || session[STATE_KEY].blank?

    payload = CARRIED_KEYS.index_with { |key| session[key] }.compact
    value = self.class.verifier.generate(payload, expires_in: TTL)

    Rack::Utils.set_cookie_header!(headers, COOKIE_NAME,
      value: value,
      path: COOKIE_PATH,
      max_age: TTL.to_i,
      same_site: :none,
      secure: true,
      httponly: true)
  end

  def expire_cookie(headers)
    Rack::Utils.delete_cookie_header!(headers, COOKIE_NAME, path: COOKIE_PATH, secure: true, same_site: :none, httponly: true)
  end
end
