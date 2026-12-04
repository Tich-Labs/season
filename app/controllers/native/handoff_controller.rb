# Redeems a login ticket in the WebView with a POST. Only POST can establish a
# session (there is no GET route). The request must carry the PKCE verifier and must
# come from the WebView that started the transaction.
#
# CSRF: there is no session token before sign-in, so the per-action exemption below
# is replaced by two checks that a cross-site forgery cannot satisfy:
#   1. the transaction marker, which is stored in this WebView's SameSite=Lax session
#      cookie and is not sent on cross-site POSTs; and
#   2. Sec-Fetch-Site must be "none" or "same-origin" when the browser sends it.
# The transaction is checked before the ticket is claimed, so a forged request cannot
# burn a legitimate ticket.
module Native
  class HandoffController < ApplicationController
    TRANSACTION_TTL = 5.minutes

    allow_unauthenticated_access
    skip_onboarding_requirement
    skip_policy_acceptance
    skip_forgery_protection only: :create

    def create
      response.headers["Referrer-Policy"] = "no-referrer"
      response.headers["Cache-Control"] = "no-store"

      unless transaction_valid?(session[:native_tx], params[:verifier])
        session.delete(:native_tx)
        redirect_to new_session_path, alert: I18n.t("oauth.errors.authentication_failed")
        return
      end

      result = NativeLoginTicketService.redeem(ticket: params[:ticket], code_verifier: params[:verifier])
      session.delete(:native_tx)

      if result.success?
        login(result.user)
        redirect_to after_sign_in_path
      else
        redirect_to new_session_path, alert: I18n.t("oauth.errors.authentication_failed")
      end
    end

    private

    def transaction_valid?(transaction, verifier)
      return false unless transaction.is_a?(Hash)
      return false if cross_site_request?
      return false if Time.current.to_i - transaction["started_at"].to_i > TRANSACTION_TTL.to_i

      computed = Base64.urlsafe_encode64(Digest::SHA256.digest(verifier.to_s), padding: false)
      ActiveSupport::SecurityUtils.secure_compare(computed, transaction["challenge"].to_s)
    end

    def cross_site_request?
      site = request.headers["Sec-Fetch-Site"]
      site.present? && %w[none same-origin].exclude?(site)
    end
  end
end
