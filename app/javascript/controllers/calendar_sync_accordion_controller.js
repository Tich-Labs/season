import { Controller } from '@hotwired/stimulus'

// Accordion for the two calendar providers on /settings/calendar. Expanding
// one provider's sync controls collapses the other, so only one calendar
// section is open at a time.
export default class extends Controller {
  static targets = ['panel', 'body']

  toggle (event) {
    const panel = event.currentTarget.closest('[data-calendar-sync-accordion-target="panel"]')
    if (!panel) return
    this.#open(panel.dataset.expanded === 'true' ? null : panel.dataset.panelKey)
  }

  #open (key) {
    this.panelTargets.forEach(panel => {
      const active = panel.dataset.panelKey === key
      panel.dataset.expanded = active ? 'true' : 'false'
      panel.setAttribute('aria-expanded', String(active))
      const body = this.#body(panel)
      if (body) body.hidden = !active
      const chevron = panel.querySelector('[data-accordion-chevron]')
      if (chevron) chevron.classList.toggle('rotate-180', active)
    })
  }

  #body (panel) {
    return panel.querySelector('[data-calendar-sync-accordion-target="body"]')
  }
}
