# End-to-End Social Auth Test Checklist

Status for every item is **Pending** until live evidence is recorded in the
verification matrix (`VERIFICATION-MATRIX.md`). Mocked provider responses never count as
live verification.

## Test accounts (to be provided by the owner; never committed)

| Provider | Account type needed | Notes |
|---|---|---|
| Google | 1 new account (never signed up), 1 existing account with a password Season user using the same email | Use an account with a verified email. |
| Google | 1 account with an unverified email if the provider allows it | Expected: rejected with the email-required message. |
| Facebook | 1 new account, 1 account with an email matching an existing password user | Expected: the existing-email case shows the email-in-use message. |
| Apple | 1 new account (first authorisation), 1 account using Hide My Email | Confirm private relay. |

## Scenarios per provider-platform (run each row for Web, iOS, Android)

| # | Scenario | Expected result | Status |
|---|---|---|---|
| 1 | First-time sign-up with a verified provider email | Account created, confirmed, onboarding shown, session cookie set | Pending |
| 2 | Returning user, same provider | Signed in. No duplicate account created. `*_uid` unchanged. | Pending |
| 3 | Existing confirmed password user, same verified email | Signed in. `*_uid` persisted. Password still works. | Pending |
| 4 | Existing confirmed password user, email not verified by provider (Facebook) | Not signed in. Message: email-in-use. Account unchanged. | Pending |
| 5 | Existing **unconfirmed** account, same email | Not signed in. Message: confirm email first. | Pending |
| 6 | New account with unverified email (Apple unverified, Facebook) | Account created unconfirmed. Not signed in. Confirmation email sent. | Pending |
| 7 | Apple repeat sign-in without email | Signed in by `apple_uid`. | Pending |
| 8 | User cancels at provider consent | Returns to sign-in. No session. No error page. | Pending |
| 9 | Provider error (for example, bad client secret) | Returns to sign-in with the authentication-failed message. Error logged without secrets. | Pending |
| 10 | Callback with missing or tampered state | Rejected. No session. (Automated: `omniauth_state_session_test`.) | Pending (automated only) |
| 11 | Missing CSRF token on sign-in initiation | Rejected. No redirect to provider. (Automated: `omniauth_csrf_test`.) | Pending (automated only) |
| 12 | Session persists after app restart (mobile) and browser close (web) | Still signed in, within the 7-day session expiry | Pending |
| 13 | Logout, then sign in again with the same provider | Works. Logout clears session cookies. | Pending |
| 14 | Calendar disconnect after social sign-in | Still signed in with the same provider. `google_uid` kept. (Automated: `user_test`.) | Pending (automated only) |
| 15 | Email/password sign-in after social sign-in | Works unchanged | Pending |
| 16 | iOS: sign-in completes inside the app and returns to the app (not Safari) | Returns to the WebView signed in | Pending (Phase 3) |
| 17 | Android: sign-in completes inside the app and returns to the app | Returns to the WebView signed in | Pending (Phase 3) |
| 18 | Apple cross-site POST callback on Safari and iOS WKWebView | State accepted. Sign-in completes. | Pending |

## Automated suite that must stay green

Run before every merge:

```bash
bin/rails test
bundle exec rubocop --format simple
```

Current baseline after Phase 1: **674 runs, 0 failures, 0 errors** (`bin/rails test`).

Automated coverage is for logic and HTTP mapping. It does not replace rows 1 to 18 above.

## Evidence to record per run

- Date, environment (local, staging, production), platform and app version.
- Provider, account type (never the account email or password).
- Result for each scenario, with a screenshot path if relevant.
- Rails log excerpt around the callback. Redact tokens, codes, state, emails and IPs.

## Stop conditions

- Any scenario that creates a second account for the same provider identity: stop, do not
  continue, record it in the decision log.
- Any session created for an unconfirmed account: stop.

## Entry-point procedure (run for each of the 18 rows in VERIFICATION-MATRIX.md)

1. Open the screen (login or registration) on the platform.
2. Confirm the button's accessible name matches the screen's wording ("Sign in with X" or "Sign up with X").
3. Tap or click. Confirm a loading state appears and a second tap does nothing (U-3).
4. Complete or cancel the provider step.
5. Confirm the app returns to the **originating** screen on cancel and failure (U-1, U-2).
6. Confirm success lands on onboarding (new user) or the home screen (returning user).
7. Close and reopen the app or browser. Confirm the session persists until logout.
8. Log out. Sign in again with the same provider. Confirm no duplicate account.
9. Confirm the Rails log has no authorization code, state, ticket, token or email (P-2).

## Account lifecycle scenarios (ADR section 13)

| # | Scenario | Expected | Status |
|---|---|---|---|
| L-1 | New user from the login screen | Account created. Terms gate, then onboarding. | Account part verified (mock). Terms gate: automated pass (`policy_gate_test`). Live pending. |
| L-2 | Existing user from the registration screen | Signed in. No duplicate. | Mock verified. Live pending. |
| L-3 | Existing password user, Google or Apple (verified email) | Linked. Password still works. | Mock verified. Live pending. Password-after-link check pending. |
| L-3b | Existing password user, Facebook (unverified email) | Refused. Account unchanged. Message shown. | Mock verified. Live pending. |
| L-4 | Social user adds a second provider with the same verified email | Linked. Signed in. | Mock verified. Live pending. |
| L-4b | Social user adds a second provider with a different or relay email | **Expected to create a second account today (known gap F-L1).** Record the result. Do not treat as a pass. | Known gap. |
| L-5 | Identity cannot be associated | No session. No account change. Message. | Mock verified. Next-step route **Pending** (link from Settings). |

## Terms and privacy acceptance scenarios (ADR section 14)

These fail today. They pass only after the gate is implemented.

| # | Scenario | Expected | Status today |
|---|---|---|---|
| T-1 | Social sign-up, new account | Redirected to `/policy/accept` before onboarding | Automated pass. Live pending. |
| T-2 | Email sign-up | Acceptance row created in the same transaction as the account | Automated pass. |
| T-3 | Protected URL with no acceptance | Redirect to `/policy/accept` | Automated pass. |
| T-4 | Returning user, current version accepted | No prompt | Automated pass. |
| T-5 | Version bump | Prompt once, then no prompt | Automated pass. |
| T-6 | Accept page submitted without the checkbox | Rejected server-side. No row. | Automated pass. |
| T-7 | Acceptance inferred from OAuth consent | Never. Confirm no row without the checkbox. | Automated pass (callbacks never write acceptance). |
| T-8 | Allow-listed URLs with no acceptance (`/terms`, `/privacy`, logout, account deletion) | Reachable | Automated pass. |
| T-9 | Health-data consent (Art. 9, T-4) | Explicit, separate checkbox. Gate enforced. | **Not implemented**: legal review first (`HEALTH-DATA-CONSENT-ASSESSMENT.md`). |

## User experience scenarios (ADR section 15)

| # | Scenario | Expected | Status today |
|---|---|---|---|
| U-1 | Failure started on the registration screen | Returns to the registration screen | Automated pass. |
| U-2 | User cancels consent | Silent return. No error. | Automated pass. Live pending (Apple cancel code). |
| U-3 | Double tap on a social button | One request only. Loading state shown. | Automated (markup). Browser behaviour pending. |
| U-5 | Error copy on sign-in | Wording suits sign-in | Pending review |
| U-7 | Returning user and new user destinations | Home and onboarding respectively | Mock verified. Live pending. |

## Privacy and data minimisation scenarios (ADR section 17)

| # | Scenario | Expected | Status today |
|---|---|---|---|
| P-1 | Consent screen at each provider | Only email, name (and public profile for Facebook). No calendar permission. | Pending live. Scopes verified in config. |
| P-2 | Rails log after a callback | No `code` or `state` values | Automated pass (`oauth_log_redaction_test`). |
| P-3 | Failure log line | No query string in `origin` | Automated pass. |
| P-4 | Sentry event on a callback error | No request data, cookies, headers or email | Pending. `before_send` configured. |
| P-5 | Provider request parameters | Only client ID, scope, redirect URI, state, nonce | Pending live capture. |
| P-6 | Calendar connect after social sign-in | Separate consent. Sign-in tokens untouched. | Mock verified (`user_test`, `sessions_controller_test`). |

## Regression scenarios (must keep passing)

- Email and password login, including wrong password and unknown email.
- Email and password registration, including duplicate email and missing checkbox.
- Password visibility toggle on both screens.
- Forgot password link and reset flow.
- Terms and privacy links on the registration screen.
- Navigation between login and registration.
- Onboarding steps and the authenticated home screen for email users.

## Phase 2B: login ticket handover (automated; live and device pending)

| # | Scenario | Expected | Status |
|---|---|---|---|
| H-1 | Native sign-in page with a valid challenge | CSRF-protected POST to the provider with `origin=native:C` | Automated pass |
| H-2 | Malformed challenge | Refused | Automated pass |
| H-3 | Completed sign-in in the system browser | Ticket issued. System browser NOT signed in. | Automated pass |
| H-4 | Callback page | No session. `Referrer-Policy: no-referrer`. | Automated pass |
| H-5 | WebView redeems with the correct verifier | Signed in. Session rotated. `no-store`. | Automated pass |
| H-6 | Replay | Refused | Automated pass |
| H-7 | Wrong verifier | Refused. Ticket burned. | Automated pass |
| H-8 | Expired ticket (over 60 s) | Refused | Automated pass |
| H-9 | Cancelled in the system browser | No ticket | Automated pass |
| H-10 | Unconfirmed account | No ticket | Automated pass |
| H-11 | Handover for a user without policy acceptance | Signed in. Gate applies on the destination. | Automated pass |
| H-12 | Real device: ASWebAuthenticationSession returns the ticket to the app | Returns to the WebView signed in | **Pending Phase 3** |
| H-13 | Real device: Custom Tabs returns the ticket to the app | Returns to the WebView signed in | **Pending Phase 3** |

## Phase 2A: connect provider from Settings (automated; live pending)

| # | Scenario | Expected | Status |
|---|---|---|---|
| S-1 | Recently signed in, connects Google / Facebook / Apple | Linked. Returns to Settings. | Automated pass |
| S-2 | Apple connect with a private relay address | Linked. No merge. | Automated pass |
| S-3 | Signed out | Refused | Automated pass |
| S-4 | Authentication older than 15 minutes | Refused. Message: sign in again. | Automated pass |
| S-5 | Policy not accepted | Refused. Gate applies. | Automated pass |
| S-6 | Identity belongs to another account | Refused. Neither changed. | Automated pass |
| S-7 | Different identity already linked for this provider | Refused. Not replaced. | Automated pass |
| S-8 | Cancelled at the provider | Silent return to Settings | Automated pass |
| S-9 | Calendar tokens after Google connect | Unchanged | Automated pass |
| S-10 | Live connect for each provider | Pending |  |


## Phase 3 additions (2026-11-27)

| # | Scenario | Expected | Status |
|---|---|---|---|
| UI-1 | Login: three stacked buttons, Apple, Facebook, Google, labelled "Continue with …" | Rendered, 322×52, no overflow | Automated (web) and screenshot (desktop and mobile) |
| UI-2 | Sign Up: the same component, origin `registration` | Rendered | Automated (web) |
| UI-3 | Button press: loading state and no second submit | Buttons disabled, `aria-busy` set | Automated (markup). Browser behaviour pending. |
| UI-4 | Error state: wrong password | Localised alert, field highlighted | Screenshot (mobile). Automated (`sessions_controller_test`). |
| UI-5 | Gated user lands on `/policy/accept` | Acceptance page, no protected access | Headless browser, screenshot. Automated (`policy_gate_test`). |
| UI-6 | Spanish labels and errors | No silent English fallback for critical copy | Automated (`i18n_test`). Translations are drafts. |
| H-P1 | Handover: GET cannot redeem | Route not found | Automated |
| H-P2 | Handover: POST with the transaction redeems and rotates the session | Signed in | Automated |
| H-P3 | Login CSRF: victim's WebView without transaction | Refused, ticket not consumed | Automated |
| H-P4 | Cross-site POST | Refused | Automated |
| P-1 | Weekly feedback email suspended by default | No email enqueued, response saved | Automated |
| P-2 | Period reminder has no predicted dates | Absent in HTML and text | Automated |
| N-1 | iOS handover on a device | Pending (native not started) | Pending |
| N-2 | Android handover on a device | Pending (native not started) | Pending |
