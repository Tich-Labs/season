# Apple's form_post callback is cross-site, so the SameSite=Lax session cookie
# is not sent with it. This middleware carries the OAuth state/nonce for Apple
# sign-in attempts in a dedicated SameSite=None cookie instead. See
# lib/apple_oauth_state_bridge.rb.
#
# Inserted after the session store (so the session is available) and before the
# OmniAuth strategies, which Devise appends later in the stack.
require_relative "../../lib/apple_oauth_state_bridge"
Rails.application.config.middleware.insert_after ActionDispatch::Session::CookieStore, AppleOauthStateBridge
