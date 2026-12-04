const { test, expect } = require('@playwright/test')
const { PROVIDERS, blockProviders } = require('./helpers')

// Option B: one shared component on Login and Sign Up. Browser verification.
const SCREENS = [
  { name: 'Login', url: '/session/new', origin: 'login' },
  { name: 'Sign Up', url: '/registration/new', origin: 'registration' },
]
const ORDER = ['apple', 'facebook', 'google']

for (const screen of SCREENS) {
  test.describe(`${screen.name}: Option B social buttons`, () => {
    test('three stacked buttons in the approved order and labels', async ({ page }) => {
      await page.goto(screen.url)
      const buttons = page.locator('[data-social-auth] button')
      await expect(buttons).toHaveCount(3)
      for (let i = 0; i < ORDER.length; i++) {
        await expect(buttons.nth(i)).toHaveText(PROVIDERS[ORDER[i]].label)
      }
      const tops = []
      for (let i = 0; i < 3; i++) tops.push((await buttons.nth(i).boundingBox()).y)
      expect(tops[0]).toBeLessThan(tops[1])
      expect(tops[1]).toBeLessThan(tops[2])
    })

    test('buttons are equal size, at least 44 px tall, and fit the viewport', async ({ page }) => {
      await page.goto(screen.url)
      const boxes = []
      for (const b of await page.locator('[data-social-auth] button').all()) boxes.push(await b.boundingBox())
      for (const box of boxes) {
        expect(box.height).toBeGreaterThanOrEqual(44)
        expect(Math.abs(box.width - boxes[0].width)).toBeLessThanOrEqual(1)
      }
      const viewport = page.viewportSize()
      expect(boxes[0].width).toBeLessThanOrEqual(viewport.width)
    })

    test('no horizontal scrolling on this viewport', async ({ page }) => {
      await page.goto(screen.url)
      const overflow = await page.evaluate(
        () => document.documentElement.scrollWidth > document.documentElement.clientWidth
      )
      expect(overflow).toBe(false)
    })

    test('each button carries the screen origin and the submit guard', async ({ page }) => {
      await page.goto(screen.url)
      for (const key of ORDER) {
        const form = page.locator(`form[action="${PROVIDERS[key].path}"]`)
        await expect(form.locator('input[name="origin"]')).toHaveValue(screen.origin)
        await expect(form).toHaveAttribute('data-controller', 'submit-guard')
      }
    })

    test('keyboard: Tab moves between the three provider buttons in order', async ({ page, browserName }) => {
      // Safari (WebKit) skips buttons on Tab unless 'Press Tab to highlight each item' is on; a manual check.
      test.skip(browserName === 'webkit', 'WebKit default: Tab does not focus buttons (Safari setting); verify manually')
      await page.goto(screen.url)
      await page.getByRole('button', { name: PROVIDERS.apple.label }).focus()
      await page.keyboard.press('Tab')
      await expect(page.getByRole('button', { name: PROVIDERS.facebook.label })).toBeFocused()
      await page.keyboard.press('Tab')
      await expect(page.getByRole('button', { name: PROVIDERS.google.label })).toBeFocused()
    })

    test('screen readers: each button has the visible label as its accessible name', async ({ page }) => {
      await page.goto(screen.url)
      for (const key of ORDER) {
        await expect(page.getByRole('button', { name: PROVIDERS[key].label, exact: true })).toBeVisible()
      }
    })
  })
}

test.describe('Loading state and duplicate submission', () => {
  test('at submit, the button is disabled and the form is busy before the request leaves the page', async ({ page }) => {
    await blockProviders(page)
    const reported = []
    await page.exposeFunction('e2eReportGuard', (state) => reported.push(state))
    await page.goto('/registration/new')
    // Wait for the module scripts (Stimulus and the submit-guard) to connect before clicking.
    await page.waitForLoadState('networkidle')
    // Report the state during the submit event, after the submit-guard has run.
    await page.evaluate(() => {
      window.addEventListener('submit', (e) => {
        const f = e.target
        // Read after the whole submit dispatch (the submit-guard has run by then), so the
        // result does not depend on which listener the engine calls first.
        setTimeout(() => window.e2eReportGuard({
          disabled: [...f.querySelectorAll('button')].map((b) => b.disabled),
          busy: f.getAttribute('aria-busy'),
        }), 0)
      }, { once: true })
    })
    await page.locator('form[action="/users/auth/google_oauth2"] button').click()
    await expect.poll(() => reported.length).toBe(1)
    expect(reported[0]).toEqual({ disabled: [true], busy: 'true' })
  })

  test('a double click sends one sign-in request', async ({ page }) => {
    await blockProviders(page)
    let posts = 0
    page.on('request', (r) => {
      if (r.method() === 'POST' && r.url().endsWith('/users/auth/google_oauth2')) posts++
    })
    await page.goto('/registration/new')
    await page.locator('form[action="/users/auth/google_oauth2"] button').dblclick()
    await page.waitForTimeout(800)
    expect(posts).toBe(1)
  })
})
