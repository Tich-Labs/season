# Playwright Authentication Journey Report

Date: 2026-11-28. Scope: social authentication, Login and Sign Up (Option B), email regression,
policy acceptance, account activation, redirects, session and logout, cancellation and errors.
Not in scope: the rest of the application.

## 1. How it runs (isolated)

- Database: `season_e2e` (separate from development and production). Schema loaded from the
  committed `db/schema.rb`. Test accounts are created and removed by `tests/support/test-user.js`,
  which refuses to run unless `DATABASE_URL` names `season_e2e`.
- Server: `DATABASE_URL=postgresql://localhost/season_e2e bin/rails server -p 3000`.
- Tests: `DATABASE_URL=postgresql://localhost/season_e2e npx playwright test tests/social-auth --project=auth-chromium-desktop ...`
- Failures keep a screenshot and a trace (`test-results/social-auth/`).
- Provider pages are never loaded. Requests to `accounts.google.com`, `www.facebook.com` and
  `appleid.apple.com` are captured and aborted. Provider cancel and error responses are simulated by calling
  the app's callback with the real OAuth state from the browser session.

## 2. Result

| Project | Passed | Known issue (skipped) | Failed |
|---|---|---|---|
| Chromium desktop | 37 | 0 | 0 |
| Chromium mobile (Pixel 5) | 37 | 0 | 0 |
| WebKit desktop | 32 | 5 | 0 |
| WebKit mobile (iPhone 13) | 32 | 5 | 0 |
| Firefox desktop | 37 | 0 | 0 |
| **Total** | **175** | **10** | **0** |

The known-issue cases are WebKit-only and are explained in section 4. They are not counted as passes.
Each run was repeated three times for the Firefox submit-guard test, which had a readiness race, and passed each time.

## 3. Matrix (per scenario and browser)

| Scenario | Chromium desktop 1280 | Chromium mobile (Pixel 5, 393) | WebKit desktop (Safari engine) | WebKit mobile (iPhone 13, 390) | Firefox desktop |
|---|---|---|---|---|---|
| Account activation › an unconfirmed account cannot sign in and is told to confirm its email | pass | pass | pass | pass | pass |
| Apple cross-site control: without the bridge cookie the same return IS rejected as CSRF | pass | pass | known issue | known issue | pass |
| Apple cross-site return: the bridge cookie carries the state, so the callback is not rejected as CSRF | pass | pass | known issue | known issue | pass |
| Cancellation and failure return to the originating screen › Login: a provider error returns to /session/new with a localised message | pass | pass | pass | pass | pass |
| Cancellation and failure return to the originating screen › Login: user cancels at Google, lands back on /session/new with no error message | pass | pass | pass | pass | pass |
| Cancellation and failure return to the originating screen › Sign Up: a provider error returns to /registration/new with a localised message | pass | pass | pass | pass | pass |
| Cancellation and failure return to the originating screen › Sign Up: user cancels at Google, lands back on /registration/new with no error message | pass | pass | pass | pass | pass |
| Cancellation and failure return to the originating screen › a callback with no session state is rejected and does not sign anyone in | pass | pass | pass | pass | pass |
| Continue with Apple from Login sends the browser to appleid.apple.com | pass | pass | known issue | known issue | pass |
| Continue with Facebook from Sign Up sends the browser to www.facebook.com | pass | pass | pass | pass | pass |
| Continue with Google from Login sends the browser to accounts.google.com | pass | pass | pass | pass | pass |
| Continue with Google from Sign Up sends the browser to accounts.google.com | pass | pass | pass | pass | pass |
| Email sign-up (regression) › a wrong password shows the inline error and no session | pass | pass | pass | pass | pass |
| Email sign-up (regression) › sign-up with the checkbox creates the account and shows the check-email page | pass | pass | pass | pass | pass |
| Email sign-up (regression) › the terms checkbox is required in the browser | pass | pass | pass | pass | pass |
| Loading state and duplicate submission › a double click sends one sign-in request | pass | pass | pass | pass | pass |
| Loading state and duplicate submission › at submit, the button is disabled and the form is busy before the request leaves the page | pass | pass | pass | pass | pass |
| Login: Option B social buttons › buttons are equal size, at least 44 px tall, and fit the viewport | pass | pass | pass | pass | pass |
| Login: Option B social buttons › each button carries the screen origin and the submit guard | pass | pass | pass | pass | pass |
| Login: Option B social buttons › keyboard: Tab moves between the three provider buttons in order | pass | pass | known issue | known issue | pass |
| Login: Option B social buttons › no horizontal scrolling on this viewport | pass | pass | pass | pass | pass |
| Login: Option B social buttons › screen readers: each button has the visible label as its accessible name | pass | pass | pass | pass | pass |
| Login: Option B social buttons › three stacked buttons in the approved order and labels | pass | pass | pass | pass | pass |
| Policy acceptance gate › accepting with the checkbox records acceptance and continues into the app | pass | pass | pass | pass | pass |
| Policy acceptance gate › an account without current acceptance is sent to the acceptance page, not the app | pass | pass | pass | pass | pass |
| Policy acceptance gate › protected pages redirect to the acceptance page before acceptance | pass | pass | pass | pass | pass |
| Policy acceptance gate › terms and privacy links stay reachable on the acceptance page | pass | pass | pass | pass | pass |
| Policy acceptance gate › the acceptance page cannot be submitted without the checkbox | pass | pass | pass | pass | pass |
| Session persistence and logout › an accepted user stays signed in across reloads and new pages | pass | pass | pass | pass | pass |
| Session persistence and logout › logout ends the session; protected pages then require sign-in again | pass | pass | pass | pass | pass |
| Session persistence and logout › the user can sign in again after logout | pass | pass | pass | pass | pass |
| Sign Up: Option B social buttons › buttons are equal size, at least 44 px tall, and fit the viewport | pass | pass | pass | pass | pass |
| Sign Up: Option B social buttons › each button carries the screen origin and the submit guard | pass | pass | pass | pass | pass |
| Sign Up: Option B social buttons › keyboard: Tab moves between the three provider buttons in order | pass | pass | known issue | known issue | pass |
| Sign Up: Option B social buttons › no horizontal scrolling on this viewport | pass | pass | pass | pass | pass |
| Sign Up: Option B social buttons › screen readers: each button has the visible label as its accessible name | pass | pass | pass | pass | pass |
| Sign Up: Option B social buttons › three stacked buttons in the approved order and labels | pass | pass | pass | pass | pass |

## 4. Known issues (WebKit only)

**A. Apple POST never completes in Playwright WebKit (3 cases per WebKit project: 2 cross-site tests and Apple-from-Login).**
- Evidence: a browser POST to `/users/auth/apple` gets no response in WebKit (no response event, no request
  failure, no cookie). Chromium gets a 302 in about 160 ms. The server log shows the request arrived.
- Replaying the app's exact response headers from a stub server: the full set hangs WebKit. Removing the bridge cookie
  (`season_apple_oauth`) or shortening the CSP makes it complete. A neutral header of similar size does not trigger it.
  The combination is therefore engine-specific and not a general size limit.
- What this does NOT show: that Safari or iOS WKWebView fails. Playwright WebKit is not Safari.
- Required next step: a real Safari and an iOS device run of the Apple sign-in. Treat this as an open risk until then.
- The Apple cross-site tests are `test.fixme` for WebKit. Do not remove the fixme until the cause is understood.

**B. Keyboard Tab order in WebKit.** Safari skips buttons on Tab unless "Press Tab to highlight each item" is on.
The Tab test is skipped for WebKit only. Verify keyboard behaviour in Safari by hand.

## 5. Bugs found and fixed by these tests

| Found by | Defect | Fix | Regression test |
|---|---|---|---|
| Chromium (Playwright) | Sign Up screen never displayed a failed social sign-in message (no alert block; Login had one) | Added the alert block to `registrations/new.html.erb` | `AuthErrorDisplayTest` (Rails) |
| Chromium (Playwright) | Terms and Privacy pages redirected a signed-in user to onboarding, so policy links were unreadable before onboarding | `LegalController` skips the onboarding gate | `LegalPagesAccessTest` (Rails) |

## 6. Verification classification

1. **Rails integration verification:** 823 runs, 0 failures, 0 skips (including the 2 new regression tests).
2. **Playwright browser verification:** this report. Mocked provider responses (no provider page loaded).
3. **Live provider verification:** NOT done. Requires real provider accounts and console configuration. Not claimed.
4. **Native device verification:** NOT done. The iOS and Android apps have not changed.

Playwright results must not be presented as live provider or device verification.

## 7. Remaining gaps (explicit)

- Provider success responses (a real Google, Facebook or Apple account signing in) cannot be produced without the provider.
  The success path after a provider return is therefore covered only by Rails tests with mocked responses.
- Session persistence is tested in one browser context. A cross-restart test needs a real browser profile restart.
- Facebook unconfirmed sign-up is covered in Rails only (no browser test) because it needs a provider success response.
- Spanish is out of scope for this report.

## 8. Test data

All accounts use the `e2e-` prefix and `@example.com` addresses. None existed before the run. After the run, zero
synthetic accounts remain in `season_e2e` or in the development database.
