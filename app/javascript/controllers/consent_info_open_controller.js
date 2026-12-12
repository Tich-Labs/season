import { Controller } from '@hotwired/stimulus'

// Opens the consent explainer modal by dispatching the `consent-info:open`
// CustomEvent that consent_info_modal_controller listens for. Replaces the
// previous inline `onclick="document.dispatchEvent(...)"`, which a nonce-based
// Content Security Policy blocks (inline event handlers can't carry a nonce).
export default class extends Controller {
  open (event) {
    document.dispatchEvent(
      new CustomEvent('consent-info:open', {
        detail: { type: event.currentTarget.dataset.consentType }
      })
    )
  }
}
