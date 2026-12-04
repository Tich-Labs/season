# frozen_string_literal: true

require "test_helper"

# Server-side browser-to-WebView handover (ADR-001 section 18, amended in 3-P1).
#
# Flow: the WebView starts a transaction (GET /native/transaction, which sets a
# session marker in the WebView cookie store). The system browser completes
# sign-in and receives a ticket via a URL fragment. The WebView redeems the ticket
# with a POST that carries the PKCE verifier. Provider responses are mocked.
class NativeHandoffTest < ActionDispatch::IntegrationTest
  setup do
    @alice = users(:alice)
    @verifier = SecureRandom.urlsafe_base64(48)
    @challenge = Base64.urlsafe_encode64(Digest::SHA256.digest(@verifier), padding: false)
    OmniAuth.config.test_mode = true
  end

  teardown do
    OmniAuth.config.test_mode = false
    %i[google_oauth2 facebook apple].each { |p| OmniAuth.config.mock_auth.delete(p) }
  end

  def mock_verified(email: @alice.email)
    OmniAuth.config.mock_auth[:google_oauth2] = OmniAuth::AuthHash.new(
      provider: "google_oauth2", uid: "g-native-#{SecureRandom.hex(3)}",
      info: {name: "Native", email: email, email_verified: true}
    )
  end

  # WebView: start the transaction (sets the marker in this cookie context).
  def start_webview_transaction(challenge: @challenge)
    get "/native/transaction", params: {code_challenge: challenge}
  end

  # System browser: sign in with the challenge; returns the bridge page body.
  def complete_sign_in_in_system_browser(email: @alice.email)
    post "/users/auth/google_oauth2", params: {origin: "native:#{@challenge}"}
    mock_verified(email: email)
    get "/users/auth/google_oauth2/callback"
    response.body
  end

  def ticket_from_bridge(body)
    body[/ticket=([A-Za-z0-9_-]{43})/, 1]
  end

  def redeem(ticket:, verifier: @verifier, headers: {})
    post "/native/handoff", params: {ticket: ticket, verifier: verifier}, headers: headers
  end

  # --- transaction (WebView) -------------------------------------------------

  test "starting a transaction sets a marker in the WebView session and returns no content" do
    start_webview_transaction

    assert_response :no_content
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_nil session[:user_id], "starting a transaction must not sign anyone in"
  end

  test "a malformed transaction challenge is refused" do
    get "/native/transaction", params: {code_challenge: "short"}

    assert_response :unprocessable_content
  end

  # --- system browser --------------------------------------------------------

  test "the native sign-in page posts the challenge to the provider with a CSRF-protected form" do
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    get "/native/sign_in/google_oauth2", params: {code_challenge: @challenge}

    assert_response :success
    assert_select %(form[action="/users/auth/google_oauth2"][method="post"] input[name="origin"][value="native:#{@challenge}:login"])
    assert_select %(form[action="/users/auth/google_oauth2"] input[name="authenticity_token"])
  ensure
    ActionController::Base.allow_forgery_protection = original
  end

  test "a completed system-browser sign-in issues a ticket and does not sign the system browser in" do
    body = complete_sign_in_in_system_browser

    assert ticket_from_bridge(body).present?
    assert_nil session[:user_id]
    assert_equal 1, NativeLoginTicket.count
  end

  test "the ticket is delivered in a URL fragment, never in a Location header" do
    complete_sign_in_in_system_browser

    assert_nil response.headers["Location"]
    assert_response :success
  end

  test "the bridge page sends no referrer and is not cached" do
    complete_sign_in_in_system_browser

    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "a cancelled system-browser sign-in issues no ticket" do
    post "/users/auth/google_oauth2", params: {origin: "native:#{@challenge}"}
    OmniAuth.config.mock_auth[:google_oauth2] = :access_denied

    get "/users/auth/google_oauth2/callback"

    assert_equal 0, NativeLoginTicket.count
    assert_no_match(/ticket=/, response.body)
  end

  test "an unconfirmed account gets no ticket" do
    @alice.update_columns(confirmed_at: nil)

    body = complete_sign_in_in_system_browser

    assert_equal 0, NativeLoginTicket.count
    assert_nil ticket_from_bridge(body)
  end

  # --- redemption (WebView, POST) -----------------------------------------------

  test "GET cannot redeem a ticket: the handover route accepts POST only" do
    body = complete_sign_in_in_system_browser
    ticket = ticket_from_bridge(body)
    start_webview_transaction

    get "/native/handoff", params: {ticket: ticket, verifier: @verifier}

    assert_response :not_found
    assert_nil session[:user_id]
    assert_equal 0, NativeLoginTicket.where.not(used_at: nil).count
  end

  test "the WebView redeems the ticket with a POST, signs in, and rotates the session" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    start_webview_transaction
    before_id = session.id

    redeem(ticket: ticket, headers: {"Sec-Fetch-Site" => "none"})

    assert_equal @alice.id, session[:user_id]
    assert_not_equal before_id, session.id, "session must be rotated on handover"
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "the transaction marker is consumed by a successful handover" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    start_webview_transaction
    redeem(ticket: ticket)

    assert_nil session[:native_tx]
  end

  test "a replayed POST is refused" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    start_webview_transaction
    redeem(ticket: ticket)
    reset!
    start_webview_transaction
    redeem(ticket: ticket)

    assert_nil session[:user_id]
    assert_redirected_to new_session_path
  end

  test "a wrong verifier is refused" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    start_webview_transaction

    redeem(ticket: ticket, verifier: "wrong-verifier-value")

    assert_nil session[:user_id]
  end

  test "an expired ticket (over 60 seconds) is refused" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    start_webview_transaction

    travel 61.seconds do
      redeem(ticket: ticket)
    end

    assert_nil session[:user_id]
  end

  test "an expired WebView transaction (over 5 minutes) is refused" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    start_webview_transaction

    travel 6.minutes do
      redeem(ticket: ticket)
    end

    assert_nil session[:user_id]
  end

  # --- login CSRF and cross-site POSTs ------------------------------------------

  test "login CSRF: a valid ticket and verifier posted without this WebView's transaction are refused" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    reset! # the victim's browser has no native transaction

    redeem(ticket: ticket, headers: {"Sec-Fetch-Site" => "cross-site"})

    assert_nil session[:user_id]
  end

  test "a refused forged POST does not consume the ticket" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    redeem(ticket: ticket) # no transaction: refused before the ticket is claimed

    assert_nil NativeLoginTicket.last.used_at

    start_webview_transaction
    redeem(ticket: ticket)
    assert_equal @alice.id, session[:user_id]
  end

  test "a cross-site POST is refused even with a valid transaction" do
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    start_webview_transaction

    redeem(ticket: ticket, headers: {"Sec-Fetch-Site" => "cross-site"})

    assert_nil session[:user_id]
    assert_nil NativeLoginTicket.last.used_at
  end

  # --- policy gate ----------------------------------------------------------------

  test "the handover does not bypass the policy gate" do
    @alice.policy_acceptances.delete_all
    ticket = ticket_from_bridge(complete_sign_in_in_system_browser)
    start_webview_transaction

    redeem(ticket: ticket)
    follow_redirect!

    assert_equal @alice.id, session[:user_id]
    assert_redirected_to policy_accept_path
  end

  test "a password sign-in in the browser is unchanged by the handover feature" do
    post session_path, params: {email: @alice.email, password: "password123"}

    assert_equal @alice.id, session[:user_id]
  end
end
