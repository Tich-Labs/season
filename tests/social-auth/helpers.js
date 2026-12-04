const fs = require('fs')
const path = require('path')

// Provider pages are never loaded. Requests to them are captured and aborted, so no
// provider account or consent screen is involved. Anything that depends on a provider
// accepting the app is NOT covered here (see the report: live provider verification).
const PROVIDER_HOSTS = /https:\/\/(accounts\.google\.com|www\.facebook\.com|appleid\.apple\.com)\//

const PROVIDERS = {
  apple: { label: 'Continue with Apple', host: 'appleid.apple.com', path: '/users/auth/apple' },
  facebook: { label: 'Continue with Facebook', host: 'www.facebook.com', path: '/users/auth/facebook' },
  google: { label: 'Continue with Google', host: 'accounts.google.com', path: '/users/auth/google_oauth2' },
}

async function blockProviders(page) {
  await page.route(PROVIDER_HOSTS, (route) => route.abort())
}

// Clicks a provider button and returns the state the provider would have received.
async function startProviderSignIn(page, key) {
  const provider = PROVIDERS[key]
  const providerRequest = page.waitForRequest((req) => req.url().includes(provider.host))
  await page.locator(`form[action="${provider.path}"] button`).click()
  const req = await providerRequest
  return { url: req.url(), state: new URL(req.url()).searchParams.get('state') }
}

// Rails log lines written after `offset` bytes (used to read OmniAuth failure reasons).
const LOG = path.resolve(__dirname, '../../log/development.log')
function logOffset() {
  return fs.existsSync(LOG) ? fs.statSync(LOG).size : 0
}
function logSince(offset) {
  if (!fs.existsSync(LOG)) return ''
  const buf = fs.readFileSync(LOG)
  return buf.subarray(offset).toString('utf8')
}

module.exports = { PROVIDERS, PROVIDER_HOSTS, blockProviders, startProviderSignIn, logOffset, logSince }
