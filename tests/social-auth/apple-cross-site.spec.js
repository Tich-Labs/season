const { test, expect } = require('@playwright/test')
const http = require('http')
const { PROVIDERS, blockProviders, startProviderSignIn, logOffset, logSince } = require('./helpers')

// Apple returns the browser with a CROSS-SITE form POST (response_mode=form_post).
// This spec reproduces that from a different origin (127.0.0.1:4555 -> localhost:3000).
// It is a Playwright WebKit/Chromium check of cookie behaviour. It is NOT a Safari or
// WKWebView device test, and it is NOT an Apple response (the code below is a fake).

const ATTACKER_PORT = 4555
// KNOWN ISSUE (Playwright WebKit only): with the full Apple response headers, WebKit never
// completes the POST to /users/auth/apple (no response event). Chromium completes it.
// Shortening either the CSP or the bridge cookie makes WebKit complete it, so the trigger is
// the header combination in this engine. Safari and iOS WKWebView are NOT tested here.
// See docs/social-auth/PLAYWRIGHT-REPORT.md. Remove the fixme when the engine behaviour is resolved.
const WEBKIT_KNOWN_ISSUE = 'Playwright WebKit never completes the Apple POST with the full header set (see PLAYWRIGHT-REPORT.md)'
let server

test.beforeAll(async () => {
  server = http.createServer((req, res) => {
    const u = new URL(req.url, 'http://127.0.0.1')
    const state = u.searchParams.get('state') || ''
    res.setHeader('content-type', 'text/html')
    res.end(`<!doctype html><form id="f" method="POST" action="http://localhost:3000/users/auth/apple/callback">
      <input name="state" value="${state}"><input name="code" value="E2E-FAKE-CODE"></form>
      <script>document.getElementById("f").submit()</script>`)
  })
  await new Promise((r) => server.listen(ATTACKER_PORT, '127.0.0.1', r))
})
test.afterAll(async () => {
  await new Promise((r) => server.close(r))
})

async function crossSiteReturn(page, state) {
  await page.goto(`http://127.0.0.1:${ATTACKER_PORT}/?state=${encodeURIComponent(state)}`)
  await page.waitForLoadState('load')
  await page.waitForTimeout(1500)
}

test('Apple cross-site return: the bridge cookie carries the state, so the callback is not rejected as CSRF', async ({ page, context, browserName }) => {
  test.fixme(browserName === 'webkit', WEBKIT_KNOWN_ISSUE)
  await blockProviders(page)
  await page.goto('/session/new')
  const { state } = await startProviderSignIn(page, 'apple')
  const bridge = (await context.cookies()).find((c) => c.name === 'season_apple_oauth')
  expect(bridge, 'bridge cookie must be set by the Apple sign-in request').toBeTruthy()

  const offset = logOffset()
  await crossSiteReturn(page, state)
  const log = logSince(offset)
  expect(log, 'callback must reach the Apple strategy').toMatch(/Started POST "\/users\/auth\/apple\/callback"/)
  expect(log).not.toMatch(/csrf_detected/)
})

test('Apple cross-site control: without the bridge cookie the same return IS rejected as CSRF', async ({ page, context, browserName }) => {
  test.fixme(browserName === 'webkit', WEBKIT_KNOWN_ISSUE)
  await blockProviders(page)
  await page.goto('/session/new')
  const { state } = await startProviderSignIn(page, 'apple')
  await context.clearCookies({ name: 'season_apple_oauth' })

  const offset = logOffset()
  await crossSiteReturn(page, state)
  expect(logSince(offset)).toMatch(/csrf_detected|bytesize/)
})
