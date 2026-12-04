import { Controller } from "@hotwired/stimulus"

// Prevents repeated submission of authentication forms (social and email).
// The first submit disables the form's buttons and marks the form busy. A second
// submit in the same page is cancelled. Visual styling is unchanged.
export default class extends Controller {
  connect() {
    this.submitted = false
  }

  start(event) {
    if (this.submitted) {
      event.preventDefault()
      return
    }
    this.submitted = true
    this.element.setAttribute("aria-busy", "true")
    this.element.querySelectorAll("button, input[type=submit]").forEach((control) => {
      control.disabled = true
    })
  }
}
