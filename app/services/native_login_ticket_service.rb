# frozen_string_literal: true

require "base64"

# Issues and redeems login tickets for the Hotwire Native handover.
#
# Issue: after a successful social sign-in started by the native app, the server
# creates a 256-bit random ticket bound to the app's PKCE S256 challenge. Only the
# SHA-256 digest is stored. The plaintext ticket is returned once, to the redirect.
#
# Redeem: the WebView presents the ticket and the PKCE verifier. The ticket is
# claimed atomically (UPDATE ... WHERE used_at IS NULL AND expires_at > now). A
# claim is final: a replay, an expired ticket or a wrong verifier all fail, and
# the ticket cannot be retried. Failures use one generic reason, so the caller
# learns nothing about which check failed.
class NativeLoginTicketService
  TTL = 60.seconds
  # Custom scheme used by both apps. Safe because the ticket is single use and bound
  # to the PKCE verifier: another app that intercepts the scheme cannot redeem it.
  CALLBACK_URL = "com.onrender.seasonv2.rubynative://native/callback"
  CHALLENGE_FORMAT = /\A[A-Za-z0-9_-]{43}\z/

  Issued = Data.define(:success, :ticket, :error) do
    def success? = success
  end

  Redeemed = Data.define(:success, :user, :error) do
    def success? = success
  end

  def self.issue(user:, code_challenge:)
    return Issued.new(success: false, ticket: nil, error: :invalid_challenge) unless valid_challenge?(code_challenge)

    ticket = SecureRandom.urlsafe_base64(32)
    NativeLoginTicket.create!(
      user: user,
      token_digest: digest(ticket),
      code_challenge: code_challenge,
      expires_at: TTL.from_now
    )
    Issued.new(success: true, ticket: ticket, error: nil)
  end

  def self.redeem(ticket:, code_verifier:)
    return unavailable if ticket.blank?

    now = Time.current
    # Atomic single-use claim: validations do not apply to this conditional update.
    claimed = NativeLoginTicket.where(token_digest: digest(ticket), used_at: nil)
      .where("expires_at > ?", now)
      .update_all(used_at: now) # rubocop:disable Rails/SkipsModelValidations
    return unavailable unless claimed == 1

    row = NativeLoginTicket.find_by!(token_digest: digest(ticket))
    return Redeemed.new(success: false, user: nil, error: :verifier_mismatch) unless verifier_matches?(row, code_verifier)
    return Redeemed.new(success: false, user: nil, error: :account_not_active) unless row.user.confirmed?

    Redeemed.new(success: true, user: row.user, error: nil)
  end

  def self.valid_challenge?(challenge)
    challenge.is_a?(String) && CHALLENGE_FORMAT.match?(challenge)
  end

  def self.digest(ticket)
    Digest::SHA256.hexdigest(ticket.to_s)
  end

  def self.verifier_matches?(row, code_verifier)
    computed = Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier.to_s), padding: false)
    ActiveSupport::SecurityUtils.secure_compare(computed, row.code_challenge)
  end

  def self.unavailable
    Redeemed.new(success: false, user: nil, error: :unavailable)
  end

  private_class_method :digest, :verifier_matches?, :unavailable
end
