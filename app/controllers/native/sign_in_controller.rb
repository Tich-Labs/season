# Starts a native sign-in from the system browser. Renders a CSRF-protected POST
# to the provider (OmniAuth requires POST). The app's PKCE challenge travels in
# the server-side origin, not in a URL the provider sees.
module Native
  class SignInController < ApplicationController
    layout "launch"

    allow_unauthenticated_access
    skip_onboarding_requirement
    skip_policy_acceptance

    PROVIDERS = %w[google_oauth2 facebook apple].freeze

    def show
      @provider = params[:provider].to_s
      challenge = params[:code_challenge].to_s

      unless PROVIDERS.include?(@provider) && NativeLoginTicketService.valid_challenge?(challenge)
        head :unprocessable_content
        return
      end

      screen = (params[:screen].to_s == "registration") ? "registration" : "login"
      @origin = "native:#{challenge}:#{screen}"
    end
  end
end
