/* global fetch */
import { Controller } from '@hotwired/stimulus'

export default class extends Controller {
  static targets = ['option', 'connectLink', 'directionInput', 'status']
  static values = { saveUrl: String }

  connect () {
    this.#apply(this.element.dataset.selected || 'one_way')
  }

  async select (event) {
    const direction = event.currentTarget.dataset.direction
    const previous = this.element.dataset.selected || 'one_way'
    if (direction === previous && !this.hasSaveUrlValue) return

    if (direction === 'two_way' && previous !== 'two_way' && this.element.dataset.confirmTwoWayText) {
      if (!window.confirm(this.element.dataset.confirmTwoWayText)) return
    }

    this.#apply(direction)

    if (!this.hasSaveUrlValue) return

    this.#setBusy(true)
    this.#showStatus(this.element.dataset.savingText || 'Saving...')
    if (await this.#persist(direction)) {
      this.element.dataset.selected = direction
      this.#showStatus(this.element.dataset.savedText || 'Saved', false)
    } else {
      this.#apply(previous)
      this.#showStatus(this.element.dataset.errorText || 'Could not save sync direction. Please try again.', true)
    }
    this.#setBusy(false)
  }

  #apply (selected) {
    this.optionTargets.forEach(option => {
      const active = option.dataset.direction === selected
      option.setAttribute('aria-pressed', active.toString())
      option.classList.toggle('bg-brand-error', active)
      option.classList.toggle('border-brand-primary', active)
      option.classList.toggle('bg-white', !active)
      option.classList.toggle('border-brand-divider', !active)

      const dot = option.querySelector('[data-dot]')
      dot.classList.toggle('border-brand-primary', active)
      dot.classList.toggle('border-brand-secondary', !active)
      option.querySelector('[data-dot-inner]').classList.toggle('hidden', !active)
    })

    this.connectLinkTargets.forEach(link => {
      const url = new URL(link.href)
      url.searchParams.set('direction', selected)
      link.href = url.toString()
    })

    if (this.hasDirectionInputTarget) this.directionInputTarget.value = selected
  }

  async #persist (direction) {
    try {
      const response = await fetch(this.saveUrlValue, {
        method: 'PATCH',
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'X-CSRF-Token': document.querySelector('meta[name="csrf-token"]')?.content
        },
        body: JSON.stringify({ direction })
      })
      return response.ok
    } catch (_error) {
      return false
    }
  }

  #setBusy (busy) {
    this.element.querySelectorAll('[data-sync-direction-action]').forEach(el => {
      el.disabled = busy
      el.classList.toggle('opacity-50', busy)
      el.classList.toggle('pointer-events-none', busy)
    })
  }

  #showStatus (message, error = false) {
    if (!this.hasStatusTarget) return
    this.statusTarget.textContent = message
    this.statusTarget.classList.remove('hidden')
    this.statusTarget.classList.toggle('text-red-600', error)
    this.statusTarget.classList.toggle('text-green-700', !error)
  }
}
