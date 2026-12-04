import { defineConfig, devices } from '@playwright/test'

// Social authentication browser journeys run against an ISOLATED Rails server:
//   DATABASE_URL=postgresql://localhost/season_e2e bin/rails server -p 3000
// (season_e2e is a separate database; never point these tests at development or production data.)
// Each project below is a browser + viewport combination. Use --project to select them.

const authProjects = [
  { name: 'auth-chromium-desktop', use: { ...devices['Desktop Chrome'] } },
  { name: 'auth-chromium-mobile', use: { ...devices['Pixel 5'] } },
  { name: 'auth-webkit-desktop', use: { ...devices['Desktop Safari'] } },
  { name: 'auth-webkit-mobile', use: { ...devices['iPhone 13'] } },
  { name: 'auth-firefox-desktop', use: { ...devices['Desktop Firefox'] } },
].map((p) => ({
  ...p,
  testMatch: /social-auth\/.*\.spec\.js/,
  use: { ...p.use, screenshot: 'only-on-failure', trace: 'retain-on-failure' },
}))

export default defineConfig({
  testDir: './tests',
  fullyParallel: false,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: 1,
  reporter: [['list'], ['html', { open: 'never' }]],
  outputDir: 'test-results/social-auth',
  use: {
    baseURL: 'http://localhost:3000',
    trace: 'on-first-retry',
  },
  projects: [
    { name: 'chromium', use: { ...devices['Desktop Chrome'] } },
    { name: 'Mobile Chrome', use: { ...devices['Pixel 5'] } },
    ...authProjects,
  ],
})
