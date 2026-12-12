import { Controller } from '@hotwired/stimulus'

// Replaces inline `onclick="history.back()"` handlers, which a nonce-based
// Content Security Policy always blocks (nonces apply to <script> tags only,
// never to inline event-handler attributes).
export default class extends Controller {
  back (event) {
    if (window.history.length > 1) {
      event.preventDefault()
      window.history.back()
    }
  }
}
