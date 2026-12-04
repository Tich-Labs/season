module Users
  class OmniauthCallbacksController < Devise::OmniauthCallbacksController
    allow_unauthenticated_access
    skip_onboarding_requirement
    skip_policy_acceptance
    skip_before_action :verify_authenticity_token, only: [:google_oauth2, :facebook, :apple, :failure]

    def google_oauth2
      handle_oauth("google_oauth2")
    end

    def facebook
      handle_oauth("facebook")
    end

    def apple
      handle_oauth("apple")
    end

    def failure
      error = request.env["omniauth.error"]
      error_type = request.env["omniauth.error.type"]

      if cancellation?(error_type)
        Rails.logger.info "[OmniAuth Cancelled] strategy=#{params[:strategy]&.inspect} error_type=#{error_type.inspect}"
        return native_error!("cancelled") if native_origin?

        redirect_to auth_return_path
        return
      end

      Rails.logger.error "[OmniAuth Failure] strategy=#{params[:strategy]&.inspect} error=#{error&.class}: #{error&.message} error_type=#{error_type&.inspect} origin=#{safe_origin(request.env["omniauth.origin"])}"
      return native_error!("failed") if native_origin?

      redirect_to auth_return_path, alert: I18n.t("oauth.errors.authentication_failed")
    end

    private

    # User cancelled at the provider. Not an error, so no alert is shown.
    CANCELLATION_ERRORS = %w[access_denied user_cancelled_authorize].freeze

    def cancellation?(error_type)
      CANCELLATION_ERRORS.include?(error_type.to_s)
    end

    # Return to the screen the person started from. Only two values are
    # honoured, so the origin can never redirect to an arbitrary URL.
    def auth_return_path
      case request.env["omniauth.origin"].to_s
      when "registration" then new_registration_path
      when LINK_ORIGIN then edit_settings_path
      else new_session_path
      end
    end

    LINK_ORIGIN = "settings_link"
    RECENT_AUTHENTICATION = 15.minutes

    # Native sign-in origin: "native:<PKCE challenge>[:login|registration]". Anything
    # else is an ordinary web origin. The session is never signed in on this path.
    NATIVE_ORIGIN = /\Anative:([A-Za-z0-9_-]{43})(?::(login|registration))?\z/

    def native_origin_match
      request.env["omniauth.origin"].to_s.match(NATIVE_ORIGIN)
    end

    def native_origin?
      native_origin_match.present?
    end

    def native_challenge
      native_origin_match&.[](1)
    end

    def native_screen
      native_origin_match&.[](2) || "login"
    end

    def issue_native_ticket(user)
      issued = NativeLoginTicketService.issue(user: user, code_challenge: native_challenge)
      return native_error!("failed") unless issued.success?

      render_native_bridge("ticket=#{issued.ticket}")
    end

    # Hands a result to the app through the callback scheme fragment. Fragments are not
    # sent to the server, so the value stays out of logs and Location headers.
    def render_native_bridge(fragment)
      response.headers["Referrer-Policy"] = "no-referrer"
      response.headers["Cache-Control"] = "no-store"
      @handoff_target = "#{NativeLoginTicketService::CALLBACK_URL}##{fragment}"
      render "native/bridge/show", layout: "launch"
    end

    def native_error!(reason)
      render_native_bridge("error=#{reason}&screen=#{native_screen}")
    end

    def link_origin?
      request.env["omniauth.origin"].to_s == LINK_ORIGIN
    end

    # Preconditions for connecting a provider. Each failure leaves the account
    # unchanged and says why.
    def handle_link(provider_name, auth)
      unless authenticated?
        redirect_to new_session_path, alert: I18n.t("oauth.errors.authentication_failed")
        return
      end

      unless recently_authenticated?
        redirect_to edit_settings_path, alert: I18n.t("oauth.link.reauthenticate")
        return
      end

      unless current_user.policy_accepted?
        redirect_to policy_accept_path
        return
      end

      result = ProviderLinkService.call(user: current_user, provider: provider_name, auth: auth)
      if result.success?
        redirect_to edit_settings_path, notice: I18n.t("oauth.link.linked", provider: provider_label(provider_name))
      else
        redirect_to edit_settings_path, alert: I18n.t("oauth.link.#{result.status}")
      end
    end

    def recently_authenticated?
      at = session[:authenticated_at].to_i
      at.positive? && Time.current.to_i - at <= RECENT_AUTHENTICATION.to_i
    end

    def provider_label(provider_name)
      {"google_oauth2" => "Google", "facebook" => "Facebook", "apple" => "Apple"}.fetch(provider_name.to_s, provider_name.to_s)
    end

    # The origin can carry a referrer with a query string (which may hold
    # tokens or tickets). Log the path only. P-3 in ADR-001 section 17.
    def safe_origin(origin)
      return "-" if origin.blank?

      uri = URI.parse(origin.to_s)
      uri.path.presence || "/"
    rescue URI::InvalidURIError
      "-"
    end

    # Maps the identity-resolution outcome to a response. Sessions are created
    # only for :signed_in (see OauthSignInService for the linking policy).
    def handle_oauth(provider_name)
      auth = request.env["omniauth.auth"]

      unless auth
        return native_error!("failed") if native_origin?

        redirect_to auth_return_path, alert: I18n.t("oauth.errors.authentication_failed")
        return
      end

      # Connect a provider to the signed-in account (Settings). Never signs in.
      if link_origin?
        handle_link(provider_name, auth)
        return
      end

      email = auth.info&.email.presence
      if email.nil? && auth.uid.blank?
        return native_error!("failed") if native_origin?

        redirect_to auth_return_path, alert: I18n.t("oauth.errors.email_required", provider: provider_name.to_s.titleize)
        return
      end

      result = OauthSignInService.call(provider: provider_name, auth: auth)

      case result.status
      when :signed_in
        if native_origin?
          issue_native_ticket(result.user)
        else
          login result.user
          redirect_to after_sign_in_path
        end
      when :unconfirmed
        return native_error!("unconfirmed") if native_origin?

        redirect_to auth_return_path, alert: I18n.t("oauth.errors.unconfirmed")
      when :email_in_use
        return native_error!("email_in_use") if native_origin?

        redirect_to auth_return_path, alert: I18n.t("oauth.errors.email_in_use")
      else
        return native_error!("failed") if native_origin?

        message = email.nil? ? "oauth.errors.email_required" : "oauth.errors.creation_failed"
        redirect_to auth_return_path, alert: I18n.t(message, provider: provider_name.to_s.titleize)
      end
    end
  end
end
