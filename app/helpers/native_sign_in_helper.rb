# frozen_string_literal: true

# Attributes for a social sign-in button. Inside the native app the click is handed to
# the native shell (system browser sign-in). In a browser the attributes are absent and
# the form submits as it always has.
module NativeSignInHelper
  def native_button_data(origin, provider)
    return {} unless native_app?

    {
      controller: "native-sign-in",
      action: "click->native-sign-in#start",
      native_sign_in_provider_value: provider,
      native_sign_in_screen_value: origin
    }
  end
end
