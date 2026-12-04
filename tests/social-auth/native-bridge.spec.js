const { test, expect } = require('@playwright/test')
const { PROVIDERS, blockProviders } = require('./helpers')

// The native-app bridge contract, checked in the browser. A stub replaces window.nativeBridge
// (the real one exists only inside the Season app), so this checks the web side only. The
// native side is covered by Swift logic tests (ios/SeasonApp/NativeSignInTests) and Kotlin
// unit tests, and by the emulator run in the report.

const NATIVE_UA = 'Season Native Hotwire Native; Turbo Native'

test.describe('Native sign-in bridge (web side)', () => {
  test.use({ userAgent: NATIVE_UA })

  test('a click in the native app sends one envelope with the provider and screen, and does not submit', async ({ page }) => {
    await blockProviders(page)
    await page.goto('/session/new')
    await page.evaluate(() => { window.__msgs = []; window.nativeBridge = { receive: (m) => window.__msgs.push(m) } })
    await page.locator(`form[action="${PROVIDERS.google.path}"] button`).click()
    await page.waitForTimeout(400)
    const msgs = await page.evaluate(() => window.__msgs)
    expect(msgs).toHaveLength(1)
    expect(msgs[0]).toMatchObject({ component: 'native-sign-in', event: 'start' })
    expect(msgs[0].data).toMatchObject({ provider: 'google_oauth2', screen: 'login' })
    expect(msgs[0].data.metadata.url).toContain('/session/new')
    expect(typeof msgs[0].id).toBe('string')
    expect(new URL(page.url()).pathname).toBe('/session/new')
  })

  test('on Sign Up the native click carries the registration screen', async ({ page }) => {
    await blockProviders(page)
    await page.goto('/registration/new')
    await page.evaluate(() => { window.__msgs = []; window.nativeBridge = { receive: (m) => window.__msgs.push(m) } })
    await page.locator(`form[action="${PROVIDERS.apple.path}"] button`).click()
    await page.waitForTimeout(400)
    const msgs = await page.evaluate(() => window.__msgs)
    expect(msgs[0].data).toMatchObject({ provider: 'apple', screen: 'registration' })
  })
})

test.describe('Browser (no native bridge)', () => {
  test('a click submits the form normally and sends nothing to a bridge', async ({ page }) => {
    await blockProviders(page)
    await page.goto('/session/new')
    const posted = page.waitForRequest((r) => r.method() === 'POST' && r.url().endsWith(PROVIDERS.google.path))
    await page.locator(`form[action="${PROVIDERS.google.path}"] button`).click()
    await posted
    expect(await page.evaluate(() => typeof window.nativeBridge)).toBe('undefined')
  })
})

test.describe('Narrow screens (320 px, as on small Android phones)', () => {
  test.use({ viewport: { width: 320, height: 640 } })

  for (const screen of [['Login', '/session/new'], ['Sign Up', '/registration/new']]) {
    test(`${screen[0]}: all three buttons are one line and equal height`, async ({ page }) => {
      await page.goto(screen[1])
      const boxes = await page.locator('[data-social-auth] button').evaluateAll((els) =>
        els.map((b) => ({ h: b.getBoundingClientRect().height, text: b.querySelector('span').getBoundingClientRect().height }))
      )
      expect(boxes).toHaveLength(3)
      for (const box of boxes) {
        expect(box.h).toBe(52)
        expect(box.text).toBeLessThan(30) // a single line of text
      }
    })
  }
})
