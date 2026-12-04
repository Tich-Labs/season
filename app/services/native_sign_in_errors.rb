# frozen_string_literal: true

# Reasons a native sign-in can return, mapped to the existing localised messages.
# Only these keys are honoured. Anything else is ignored, so the query string can
# never inject text into the page.
module NativeSignInErrors
  ALERT_KEYS = {
    "failed" => "oauth.errors.authentication_failed",
    "unconfirmed" => "oauth.errors.unconfirmed",
    "email_in_use" => "oauth.errors.email_in_use"
  }.freeze

  def self.alert_for(reason)
    key = ALERT_KEYS[reason.to_s]
    key && I18n.t(key)
  end
end
