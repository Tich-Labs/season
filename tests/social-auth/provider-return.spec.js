const { test, expect } = require('@playwright/test')
const { PROVIDERS, blockProviders, startProviderSignIn, logOffset, logSince } = require('./helpers')

// Provider redirects and returns. The provider's responses (cancel, error) are SIMULATED
// by calling the app's callback with the real OAuth state from the browser session.
// A real provider's consent screen is not involved.

for (const [key, screen, url] of [
  ['google', 'Sign Up', '/registration/new'],
  ['google', 'Login', '/session/new'],
  ['facebook', 'Sign Up', '/registration/new'],
  ['apple', 'Login', '/session/new'],
]) {
  test(`${PROVIDERS[key].label} from ${screen} sends the browser to ${PROVIDERS[key].host}`, async ({ page, browserName }) => {
    test.fixme(key === 'apple' && browserName === 'webkit', 'Playwright WebKit Apple POST issue (see PLAYWRIGHT-REPORT.md)')
    await blockProviders(page)
    await page.goto(url)
    const { url: target } = await startProviderSignIn(page, key)
    expect(new URL(target).hostname).toBe(PROVIDERS[key].host)
    expect(new URL(target).searchParams.get('redirect_uri')).toContain(`${PROVIDERS[key].path}/callback`)
  })
}

test.describe('Cancellation and failure return to the originating screen', () => {
  for (const [screen, url, back] of [
    ['Sign Up', '/registration/new', '/registration/new'],
    ['Login', '/session/new', '/session/new'],
  ]) {
    test(`${screen}: user cancels at Google, lands back on ${back} with no error message`, async ({ page }) => {
      await blockProviders(page)
      await page.goto(url)
      const { state } = await startProviderSignIn(page, 'google')
      await page.goto(`/users/auth/google_oauth2/callback?error=access_denied&state=${state}`)
      await expect(page).toHaveURL(new RegExp(`${back}$`))
      await expect(page.getByText('Authentication failed')).toHaveCount(0)
    })

    test(`${screen}: a provider error returns to ${back} with a localised message`, async ({ page }) => {
      await blockProviders(page)
      await page.goto(url)
      const { state } = await startProviderSignIn(page, 'google')
      await page.goto(`/users/auth/google_oauth2/callback?error=server_error&state=${state}`)
      await expect(page).toHaveURL(new RegExp(`${back}$`))
      await expect(page.getByText('Authentication failed. Please try again.')).toBeVisible()
    })
  }

  test('a callback with no session state is rejected and does not sign anyone in', async ({ page }) => {
    const offset = logOffset()
    await page.goto('/users/auth/google_oauth2/callback?code=E2E-NOT-A-CODE&state=E2E-NOT-A-STATE')
    await expect(page).toHaveURL(/\/session\/new$/)
    await expect(page.getByText('Authentication failed. Please try again.')).toBeVisible()
    const log = logSince(offset)
    expect(log).toMatch(/OmniAuth Failure|csrf_detected|Authentication failure/)
    await expect(page.locator('a[href="/calendar"]')).toHaveCount(0)
  })
})
