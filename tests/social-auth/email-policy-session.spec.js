const { test, expect } = require('@playwright/test')
const { createGatedUser, createAcceptedUser, createUnconfirmedUser, deleteUser } = require('../support/test-user')

// Email regression, policy acceptance, account activation, session and logout.
// All accounts are synthetic and created in the isolated season_e2e database.

const PASSWORD = 'E2EPassword123!'
const stamp = () => `${Date.now()}-${Math.random().toString(36).slice(2, 7)}`
const created = []
function account(create) {
  const email = `e2e-${stamp()}@example.com`
  create(email, PASSWORD)
  created.push(email)
  return email
}
test.afterAll(() => {
  for (const email of created) deleteUser(email)
})

async function signInWithEmail(page, email, password = PASSWORD) {
  await page.goto('/session/new')
  await page.fill('#email', email)
  await page.fill('#password_field', password)
  await page.locator('#email-login-form input[type="submit"]').click()
}

test.describe('Email sign-up (regression)', () => {
  test('the terms checkbox is required in the browser', async ({ page }) => {
    await page.goto('/registration/new')
    await expect(page.locator('input[name="terms_accepted"]')).toHaveAttribute('required', '')
  })

  test('sign-up with the checkbox creates the account and shows the check-email page', async ({ page }) => {
    const email = `e2e-signup-${stamp()}@example.com`
    created.push(email)
    await page.goto('/registration/new')
    await page.fill('#email', email)
    await page.fill('#password_field', PASSWORD)
    await page.fill('#password_confirmation_field', PASSWORD)
    await page.check('input[name="terms_accepted"]')
    await page.locator('form[action="/registration"] input[type="submit"]').click()
    await expect(page).toHaveURL(/check_email/)
  })

  test('a wrong password shows the inline error and no session', async ({ page }) => {
    const email = account(createAcceptedUser)
    await signInWithEmail(page, email, 'WrongPassword999!')
    await expect(page.getByText('Wrong E-mail or password.')).toBeVisible()
    await expect(page).toHaveURL(/\/session/)
  })
})

test.describe('Account activation', () => {
  test('an unconfirmed account cannot sign in and is told to confirm its email', async ({ page }) => {
    const email = account(createUnconfirmedUser)
    await signInWithEmail(page, email)
    await expect(page.getByText(/confirm your email|Confirm your email/i).first()).toBeVisible()
    await expect(page).toHaveURL(/\/session/)
  })
})

test.describe('Policy acceptance gate', () => {
  test('an account without current acceptance is sent to the acceptance page, not the app', async ({ page }) => {
    const email = account(createGatedUser)
    await signInWithEmail(page, email)
    await expect(page).toHaveURL(/\/policy\/accept$/)
    await expect(page.getByRole('heading', { name: /terms and privacy/i })).toBeVisible()
  })

  test('protected pages redirect to the acceptance page before acceptance', async ({ page }) => {
    const email = account(createGatedUser)
    await signInWithEmail(page, email)
    await expect(page).toHaveURL(/\/policy\/accept$/)
    await page.goto('/calendar')
    await expect(page).toHaveURL(/\/policy\/accept$/)
  })

  test('accepting with the checkbox records acceptance and continues into the app', async ({ page }) => {
    const email = account(createGatedUser)
    await signInWithEmail(page, email)
    await page.check('input[name="terms_accepted"]')
    await page.getByRole('button', { name: /^continue$/i }).click()
    await expect(page).not.toHaveURL(/\/policy\/accept$/)
  })

  test('the acceptance page cannot be submitted without the checkbox', async ({ page }) => {
    const email = account(createGatedUser)
    await signInWithEmail(page, email)
    await expect(page).toHaveURL(/\/policy\/accept$/)
    await page.locator('input[name="terms_accepted"]').evaluate((el) => el.removeAttribute('required'))
    await page.getByRole('button', { name: /^continue$/i }).click()
    await expect(page).toHaveURL(/\/policy\/accept$/)
    await expect(page.getByText(/accept the terms|must accept/i).first()).toBeVisible()
  })

  test('terms and privacy links stay reachable on the acceptance page', async ({ page }) => {
    const email = account(createGatedUser)
    await signInWithEmail(page, email)
    await page.getByRole('link', { name: /terms of use/i }).click()
    await expect(page).toHaveURL(/\/terms/)
  })
})

test.describe('Session persistence and logout', () => {
  test('an accepted user stays signed in across reloads and new pages', async ({ page }) => {
    const email = account(createAcceptedUser)
    await signInWithEmail(page, email)
    await expect(page).not.toHaveURL(/\/session/)
    await page.reload()
    await expect(page).not.toHaveURL(/\/session/)
    await page.goto('/calendar')
    await expect(page).not.toHaveURL(/\/session/)
  })

  test('logout ends the session; protected pages then require sign-in again', async ({ page }) => {
    const email = account(createAcceptedUser)
    await signInWithEmail(page, email)
    await page.goto('/settings/edit')
    await page.locator('form[action="/session"] button').first().click()
    await expect(page).toHaveURL(/\/session\/new$|\/$/)
    await page.goto('/calendar')
    await expect(page).toHaveURL(/\/session\/new$/)
  })

  test('the user can sign in again after logout', async ({ page }) => {
    const email = account(createAcceptedUser)
    await signInWithEmail(page, email)
    await page.goto('/settings/edit')
    await page.locator('form[action="/session"] button').first().click()
    await signInWithEmail(page, email)
    await expect(page).not.toHaveURL(/\/session/)
  })
})
