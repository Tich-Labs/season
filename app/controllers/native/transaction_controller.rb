# The WebView starts a native sign-in transaction. The session marker written here
# lives in the WebView's own cookie store and binds the later POST handover to this
# WebView (login CSRF defence, ADR-001 section 18). Returns no content.
module Native
  class TransactionController < ApplicationController
    allow_unauthenticated_access
    skip_onboarding_requirement
    skip_policy_acceptance

    def show
      challenge = params[:code_challenge].to_s
      unless NativeLoginTicketService.valid_challenge?(challenge)
        head :unprocessable_content
        return
      end

      session[:native_tx] = {"challenge" => challenge, "started_at" => Time.current.to_i}
      response.headers["Cache-Control"] = "no-store"
      head :no_content
    end
  end
end
