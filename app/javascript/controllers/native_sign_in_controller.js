import { Controller } from "@hotwired/stimulus"

// Inside the Season native app, a social sign-in button hands the sign-in to the native
// shell, which opens the system browser (ASWebAuthenticationSession / Custom Tabs).
// Outside the app, window.nativeBridge does not exist and the button submits the form
// normally, so browsers are unaffected.
//
// Message envelope (identical on iOS and Android, as used by Hotwire Native):
//   { id, component, event, data: { metadata: { url }, ...payload } }
export default class extends Controller {
  static values = { provider: String, screen: String }

  start(event) {
    const bridge = window.nativeBridge
    if (!bridge || typeof bridge.receive !== "function") return

    event.preventDefault()
    bridge.receive({
      id: crypto.randomUUID(),
      component: "native-sign-in",
      event: "start",
      data: {
        metadata: { url: window.location.href },
        provider: this.providerValue,
        screen: this.screenValue
      }
    })
  }
}
