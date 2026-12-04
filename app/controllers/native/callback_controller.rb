# Landing page for the HTTPS callback that the system browser session returns to.
# The app intercepts this URL and redeems the ticket in its WebView. The page
# itself does not sign anyone in and does not reflect the ticket.
module Native
  class CallbackController < ApplicationController
    layout "launch"

    allow_unauthenticated_access
    skip_onboarding_requirement
    skip_policy_acceptance

    def show
      response.headers["Referrer-Policy"] = "no-referrer"
      response.headers["Cache-Control"] = "no-store"
    end
  end
end
