# ADR-001: Native Social Authentication Architecture

- **Status:** Proposed. Awaiting architectural review. No significant iOS or Android
  implementation changes until accepted.
- **Date:** 2026-11-27
- **Scope:** Google, Facebook and Apple sign-in and sign-up on Web, iOS (Hotwire Native)
  and Android (Hotwire Native). Google Calendar authorisation is out of scope except where
  it touches login identity.

## 1. Context: current architecture (facts, verified in code)

- Hotwire Native shells on iOS and Android load `https://seasonv2.onrender.com`.
  They set user agent prefix `Season Native` (`ios/.../AppDelegate.swift:12`,
  `android/.../MainActivity.kt:35`).
- Social sign-in is the server-rendered OmniAuth form POST
  (`app/views/sessions/new.html.erb`, `registrations/new.html.erb`).
  It runs **inside the WebView** on both platforms.
- There is no native social SDK on either platform, no custom URL scheme, and no
  native token bridge.
- Login is a Rails session cookie set in the WebView (`Authentication#login`).
- Google Calendar connect already uses `ASWebAuthenticationSession` on iOS with an
  HTTPS universal-link callback. Android has the App Link path but no native handoff.

### Confirmed findings (Phase 1 evidence)

| # | Finding | Evidence |
|---|---|---|
| F1 | Apple's `form_post` callback is cross-site. The Rails session cookie is `SameSite=Lax`, so it is not sent. OmniAuth rejects the callback because the state is missing. | Chromium experiment (see MIGRATION-SAFETY section 6 and DECISION-LOG). Cross-site POST: `NoMethodError bytesize for nil`. Same-site control: state matched. |
| F2 | The embedded-WebView sign-in is the path the app uses today. Its consent step runs inside the app, which providers may refuse. | Provider policy, **not yet confirmed on a device**. Phase 3 must confirm. |
| F3 | Session cookies do not cross contexts. `ASWebAuthenticationSession` uses Safari's cookie store, and WKWebView uses a separate store. A login completed in the system browser does not sign in the WebView. | Platform behaviour. Must be verified on a device in Phase 3. |

## 2. Decision drivers

1. Keep Rails as the single source of account and identity logic (no duplicated
   logic per platform).
2. Use supported mechanisms for native apps (no embedded WebView for provider consent).
3. Never weaken CSRF or cookie protections to make a flow work.
4. Keep the Calendar authorisation flow separate from sign-in.
5. Small, reviewable increments.

## 3. Options considered

| Option | Description | Assessment |
|---|---|---|
| A. Status quo | Consent in the Hotwire WebView | Rejected. Fails F2 risk. Cookie loss on iOS (F1-style). |
| B. System browser + single-use handoff | Consent in `ASWebAuthenticationSession` (iOS) or Custom Tabs (Android). Rails completes OmniAuth and issues a short-lived, PKCE-bound login ticket. The app opens the ticket URL in the WebView, which then establishes the session cookie. | **Recommended.** One code path on the server. Works for all three providers. Reuses existing AASA and assetlinks setup. |
| C. Native SDKs for each provider | Google Sign-In, Facebook SDK, `ASAuthorizationController` (Apple) on each platform. Server verifies ID tokens. | Viable but costly: three SDKs × two platforms, more console config, and per-provider token verification. Best candidate for **Apple only** later. |
| D. Copy cookies from the system browser into the WebView | Requires reading `ASWebAuthenticationSession` cookies. | Rejected. Not supported by the platform. |
| E. Bearer tokens for the native app | Issue API tokens and call JSON endpoints | Rejected for this scope. The app is server-rendered. This is a large change. |

## 4. Proposed architecture (Option B)

### Sequence: iOS, Google (same shape for Facebook; Apple adds the bridge cookie)

```mermaid
sequenceDiagram
  participant App as iOS app (WKWebView)
  participant ASWeb as ASWebAuthenticationSession (Safari cookie store)
  participant Rails as Rails (seasonv2.onrender.com)
  participant G as Google

  App->>App: generate PKCE verifier V, challenge C = S256(V)
  App->>ASWeb: open /native/sign_in/google?code_challenge=C
  ASWeb->>Rails: POST /users/auth/google_oauth2 (OmniAuth state in session)
  Rails-->>ASWeb: 302 accounts.google.com?state=...
  ASWeb->>G: consent
  G-->>Rails: GET /users/auth/google_oauth2/callback?code&state
  Rails->>Rails: OauthSignInService (policy in ADR section 5)
  Rails->>Rails: create ticket T (random, hashed at rest, 60 s, bound to C)
  Rails-->>ASWeb: 302 https://seasonv2.onrender.com/native/callback?ticket=T
  ASWeb-->>App: callback URL (universal link, iOS 17.4+)
  App->>App: load WKWebView at /native/handoff?ticket=T&verifier=V
  App->>Rails: GET /native/handoff?ticket=T&verifier=V (WKWebView)
  Rails->>Rails: check hash(T), not used, not expired, S256(V) == C
  Rails->>Rails: mark T used (atomic), login(user) → session cookie in WKWebView
  Rails-->>App: 302 after_sign_in_path (inside WKWebView)
```

### Components

| Component | Responsibility | Status |
|---|---|---|
| `OauthSignInService` | Identity policy (shared by all platforms) | Implemented in Phase 1 |
| `AppleOauthStateBridge` | Apple form_post state carrier (SameSite=None cookie) | Implemented in Phase 1 |
| `NativeLoginTicket` (model + table) | Hashed, single-use, PKCE-bound, 60 s ticket | **Phase 2 design only** |
| `Native::SignInController` | Starts flow for native clients with `code_challenge` | **Phase 2 design only** |
| `Native::HandoffController` | Exchanges ticket for session in WKWebView / Custom Tab WebView | **Phase 2 design only** |
| `ConfigurationsController` / AASA / assetlinks | Declare the callback path as an app link | Extend existing |

### Security requirements for the ticket

- Random 256-bit value. Store only `SHA256(ticket)`.
- Expires after 60 seconds. Single use, consumed with an atomic `UPDATE ... WHERE used_at IS NULL`.
- Bound to a PKCE `code_challenge`. Exchange requires the matching `code_verifier`. A
  ticket intercepted from the callback is useless without the verifier.
- Only issued after a successful `:signed_in` result. Unconfirmed accounts never receive a ticket.
- Sent only over HTTPS. Excluded from request logs (add `ticket` and `verifier` to
  `config/initializers/filter_parameter_logging.rb`).
- The handoff response sets `Referrer-Policy: no-referrer` and does no third-party
  loads.
- Logged-in session is created with the same `login` path as today.

## 5. Identity policy (already implemented, shared across platforms)

- A stored provider uid is authoritative.
- Email links to an existing account only when the provider verifies the email, the
  account is confirmed, and no different identity for that provider is stored.
- Facebook email is never treated as verified.
- Unconfirmed accounts never receive a session.
- Calendar tokens are never read or written by sign-in.

## 6. Provider-specific requirements

| Provider | Browser flow (Option B) | Native SDK (Option C, optional) |
|---|---|---|
| Google | Web OAuth client, redirect `https://seasonv2.onrender.com/users/auth/google_oauth2/callback`. Provider policy: consent should not run in an embedded WebView (to confirm). | iOS and Android OAuth clients with bundle ID / package and SHA-1 key config. Server must verify the ID token signature and audience. |
| Facebook | Web redirect URI. App must be Live with `email` permission available. | iOS URL scheme `fb<APP_ID>`, `LSApplicationQueriesSchemes`, Android key hashes. |
| Apple | Services ID, return URL `.../users/auth/apple/callback`, `form_post`, bridge cookie. | App ID with Sign in with Apple capability. Native token audience is the **bundle ID**, not the Services ID. The server must accept both audiences if native is added. |

## 7. iOS implementation requirements (Phase 3)

- `ASWebAuthenticationSession` with HTTPS callback (iOS 17.4+; deployment target is 17.4).
  `prefersEphemeralWebBrowserSession = false` is **not** a security measure. Decide per
  provider, and test sign-in persistence.
- Associated domains already include `applinks:seasonv2.onrender.com`. Add the
  native callback path to AASA (`app_links_controller.rb`).
- Add a native bridge component so the app can pass `code_challenge` and open the
  ticket URL in the WKWebView (path configuration rules).
- Cancellation: `ASWebAuthenticationSessionError.canceledLogin` returns to sign-in with no alert.
- Deep link return must not reload the sign-in screen twice.

## 8. Android implementation requirements (Phase 3)

- Custom Tabs (`androidx.browser`) for consent. Prefer HTTPS App Link callbacks
  (`assetlinks.json` already served) over custom schemes.
- Add the callback path as an intent filter with `autoVerify`.
- `MainActivity` routes the callback to the WebView handoff URL.
- Cancellation: back from Custom Tab returns to sign-in with no alert.
- Release signing fingerprint must match `ANDROID_APP_LINKS_SHA256` (`app_links_controller.rb`).

## 9. External configuration dependencies

See `docs/social-auth/EXTERNAL-CONFIG-CHECKLIST.md`. Headlines:
- AASA and assetlinks must list the new callback path. A missing path means the callback
  opens in Safari or Chrome, not the app.
- Apple Services ID return URL and Google/Facebook redirect URIs for the web callback
  do not change under Option B.

## 10. Alternatives not chosen, and when to revisit

- Option C for Apple on iOS becomes attractive if Apple's web flow proves unreliable in
  the WebView after Option B. It is also the Apple-recommended pattern. Decide
  after Phase 3 device results.
- App Store Review Guideline 4.8 requires an equivalent Sign in with Apple option when
  third-party login is offered on iOS. The current Apple button is the web flow. Confirm
  with App Review guidance before release. **Not verified here.**

## 11. Maintenance and testing implications

- One identity policy (`OauthSignInService`), one ticket model, tested on the server.
- Native paths are testable server-side with request specs (ticket issuance, reuse,
  expiry, verifier mismatch). Device tests are needed only for the platform hand-off.
- Each new provider or platform adds console configuration, not new identity logic.

## 12. Release implications

- AASA and assetlinks changes are deployed with the Rails app. Rollout order: server
  (new routes behind a flag), then app build with the bridge, then enable the flag.
- Existing app versions keep the current WebView flow until they update. Keep it working
  until adoption is acceptable.

## 13. Account lifecycle: findings and expected behaviour (Phase 2 review)

Code paths: `OauthSignInService` (identity policy), `Users::OmniauthCallbacksController`.
The table compares the expected behaviour with what the code does today.

| # | Scenario | Expected | Current behaviour | Gap |
|---|---|---|---|---|
| L-1 | New user starts on the **login** screen | Account created after provider authentication. Policy acceptance (section 14) before app use. Then onboarding. | Account created as on registration. No acceptance step. Then onboarding. | T-1, U-1 |
| L-2 | Existing user starts on the **registration** screen | Signed in. No duplicate. Correct destination. | Matched by stored uid or by verified email, then signed in. Unverified email match refused with `email_in_use` on the login screen. | U-1 (returns to login screen) |
| L-3 | Existing **email/password** user chooses social sign-in | Google or Apple with verified email and confirmed account: link the identity, keep the password, sign in. Facebook (unverified email): refuse, change nothing. | As expected. | F-L2: no way to link Facebook later, so the user is blocked from Facebook for that account. |
| L-4 | Existing **social** user chooses a **different** provider | Same verified email: link second identity and sign in. | Implemented when emails match. | F-L1: different or Apple relay email creates a **second account**. |
| L-5 | Identity cannot be associated securely | No session. No account change. Clear message. Route to a secure next step. | Refused with `email_in_use`, `unconfirmed` or `failed`. No next step exists. | F-L2 |

**F-L1 (duplicate risk, confirmed by code):** Apple private relay addresses, or any provider
email that differs from the existing account email, do not match. The service creates a new
account. Email matching cannot catch this. Only an authenticated link flow can.

**F-L2 (dead end, confirmed by code):** there is no authenticated "connect provider" flow in
Settings. A user who cannot be linked automatically has no supported route to connect a
provider to their existing account.

**Proposed (decision needed):**
1. **Link from Settings.** A signed-in user starts a provider flow from Settings. The
   callback links the identity to `current_user` only if that provider identity is not already
   linked to another account. Email matching is not used. This closes F-L2 and gives a
   secure route for accounts that auto-linking refuses.
2. **Apple relay addresses.** When `is_private_email` is true, a new account is still created,
   but the user is told at onboarding that an account may already exist and how to connect it.
   Merging two accounts stays a manual, support-approved step. Owner decision: accept the
   residual risk, or block relay-address sign-up.

## 14. Terms and privacy acceptance: audit and proposal

### Audit findings

| ID | Finding | Evidence |
|---|---|---|
| T-1 | **Social sign-up bypasses terms acceptance.** No check in the request phase, the callback, or `OauthSignInService#create_account`. Accounts are created with no acceptance record. | `app/controllers/users/omniauth_callbacks_controller.rb`, `app/services/oauth_sign_in_service.rb` |
| T-2 | Email sign-up checks only that `terms_accepted=1` is **present**. It records **nothing**: no version, timestamp, language or text digest. This is a presence check, not evidence of acceptance. | `app/controllers/registrations_controller.rb:18` |
| T-3 | **No acceptance gate.** `require_onboarding_completed` applies to all authenticated controllers, but onboarding has no terms step. Any authenticated user reaches the app after onboarding. | `app/controllers/concerns/authentication.rb:7`, `app/models/user.rb:97-110` |
| T-4 | **Health-data consent is not enforced.** `ConsentCheck` (health gate, redirects to `/settings/consent`) is included in **no controller**. The beta funnel records explicit health consent (`ConsentRecord`). Signed-in users are not gated. This is an Art. 9 question for legal review. | `app/controllers/concerns/consent_check.rb`; grep finds no `include ConsentCheck` |
| T-5 | History: social sign-in was added 2026-04-06 (`3243ee3`). Terms enforcement on email sign-up was added 2026-05-06 (`54d6276`). Social accounts created before or after that date have no acceptance record. | `git log` |
| T-6 | Reusable pieces exist: `Legal::Content` exposes `version` (`"1.0"`) and `body_sha256`. The checkbox wording is in `devise.registrations.new.terms_html`. `Consents::Recorder` already applies this pattern for the beta funnel. | `app/models/legal/content.rb`, `config/locales/*.yml` |

**Answer to the audit question:** yes. Social registration bypasses the requirement entirely.
Email registration has a weak server-side presence check and no record.

### Proposal: smallest necessary addition

1. **New append-only table `policy_acceptances`:** `user_id`, `policy` (`terms_and_privacy`),
   `version` (from `Legal::Content`), `language`, `body_sha256`, `accepted_at`,
   `source` (`email_registration`, `social_gate`, `backfill`). **No IP address and no user agent**
   (data minimisation). This differs from `ConsentRecord`, which stores them. Owner decision.
2. **Email sign-up:** when the checkbox is present, write the acceptance row in the same
   transaction as account creation.
3. **Social sign-up:** after the account is created, a user without current acceptance is
   redirected to `GET /policy/accept`. It shows one checkbox with the existing terms and
   privacy wording. `POST /policy/accept` records the row. Then onboarding.
4. **Enforcement:** a `require_policy_acceptance` before_action in the `Authentication`
   concern. It runs after `authenticate_user` and before `require_onboarding_completed`.
   Allow-list: `/policy/accept`, `/terms`, `/privacy`, `/legal/*`, logout, the account
   deletion request, and `/up`. Enforcement is server-side only. Nothing is read from the
   session or the client to decide it.
5. **Returning users:** an acceptance matching the current version passes silently. A version
   bump asks once.
6. **OAuth consent is never treated as acceptance.** Provider scopes are not policy acceptance.
7. **Abandoned social sign-ups:** accounts with no acceptance and no onboarding progress after
   7 days could be deleted by `DataRetentionJob`. Owner decision.
8. **Backfill for existing accounts (legal decision):**
   - (a) Mark accounts created by email sign-up on or after 2026-05-06 as accepted
     (`source: backfill`). The presence check applied to them. Prompt everyone else once.
   - (b) Prompt every existing account once.
   Option (a) is the proposal, subject to legal review.

**Not included in this proposal:** the Art. 9 health-data consent (T-4). It needs a separate,
explicit checkbox with the existing `Consents::Recorder` wording. It must not be bundled with
the terms checkbox. Legal decision.

## 15. User experience: findings and required changes

| ID | Finding | Evidence | Required change |
|---|---|---|---|
| U-1 | **Every social failure returns to the login screen**, including failures started on the registration screen. | `omniauth_callbacks_controller.rb` (`redirect_to new_session_path` in all branches) | Carry a sanitised `origin` (`login` or `registration`) through `omniauth.params` and return to it. |
| U-2 | **Cancellation shows an error.** The failure action always sets "Authentication failed". | `omniauth_callbacks_controller.rb#failure` | Silent return for `access_denied` (Google, Facebook) and Apple's cancel code. Confirm the Apple code in a live test. |
| U-3 | **No loading state and no double-submit protection.** Buttons are full-page POSTs (`data-turbo=false`). Nothing disables them. | `sessions/new.html.erb`, `registrations/new.html.erb` | Disable on submit, with a visible pending state. |
| U-4 | Consent runs in the WebView, not the system browser. | ADR section 1 | Phase 3 (section 4 proposal). |
| U-5 | Error copy: "Unable to get email from Google. Please sign up with email." is shown on the **login** screen. | `config/locales/en.yml` `oauth.errors.email_required` | Review copy for sign-in context. Spanish (`es.yml`) has no `oauth` block (existing gap). |
| U-6 | Conflict messages exist (`email_in_use`, `unconfirmed`) but give no next step. | `config/locales/*.yml` | Link from Settings (section 13). |
| U-7 | Correct for new users (onboarding gate) and returning users (`after_sign_in_path`). | `authentication.rb` | None. |
| U-8 | Accessibility: native `<button>` elements, with `aria-label`. Icon-only buttons have no visible name. Tap target 59×52 px (above 44 px). Focus styling not reviewed. | both views | Visible labels with the brand changes in section 16. Review focus styles. |
| U-9 | Native parity: identical markup under the `Season Native` user agent. Only the launch layout's chrome differs. | `layouts/launch.html.erb:43` | None. |

## 16. Provider button branding: report (no design changes made)

Sources checked in this session (provider documentation, current as of late 2026):
- Apple: Human Interface Guidelines, Sign in with Apple.
- Google: Sign in with Google Branding Guidelines (updated 2026-07-07).
- Facebook: **not checked.** Meta's guidelines could not be retrieved in this session.

| ID | Provider | Current | Requirement | Assessment | Required change (for design approval) |
|---|---|---|---|---|---|
| B-1 | Apple | Black button, Apple logo only, no visible title | HIG: never use the Apple logo as a button; titles limited to "Sign in with Apple", "Sign up with Apple" or "Continue with Apple"; custom buttons must not use the logo alone. | **Likely non-compliant.** | Use Apple's button (web: Sign in with Apple JS button, or the Apple-supplied markup; iOS: `ASAuthorizationAppleIDButton`) with the approved title. Design approval needed, since the button will be wider. |
| B-2 | Google | White button, Google "G" only, border | Standard-colour "G" on white. Recommended text "Sign in with Google", "Sign up with Google" or "Continue with Google". Icon-only use is allowed "if needed". Do not create your own icon. Must be at least as prominent as other providers. | **Borderline.** The G is allowed alone, but the text is recommended. The asset must be the official standard-colour G (**asset not yet verified**). | Use Google's pre-approved button (SVG/PNG from the branding assets) with text. Confirm the existing `google.png` asset. |
| B-3 | Facebook | Blue button using `--color-google-blue` (`#448AFF`) | Meta's brand blue and approved button. **Not checked.** | **Probably non-compliant.** The token is a Google colour, so the wrong colour is used. | Use Meta's approved button and brand colour, after checking Meta's guidelines. |
| B-4 | All | Equal size (59×52) | Google: "at least as prominent" and similar weight. | Compliant on size. | Keep equal sizes after the changes. |

**No design or markup changes were made.** These need design approval first (per the request).

## 17. Privacy and data minimisation

| ID | Finding | Evidence | Assessment / required change |
|---|---|---|---|
| P-1 | Login scopes are minimal: Google `email,profile`; Facebook `public_profile,email` with `info_fields: email,name`; Apple `email name`. | `config/initializers/devise.rb` | Compliant. Calendar scope is **not** requested at login. |
| P-2 | **OAuth authorization codes and state are logged in plaintext.** Request logs record the full callback URL. `filter_parameters` does not include `code` or `state`. The development log contains the callback line with both values. | `config/initializers/filter_parameter_logging.rb`; `log/development.log` (values redacted here) | **Fix before Phase 2 ships:** add `:code` and `:state`. Also add `:ticket` and `:verifier` for the login ticket (section 4). Verify that no existing parameter relies on these names. |
| P-3 | `[OmniAuth Failure]` log lines include `origin` (the referrer or origin parameter). | `omniauth_callbacks_controller.rb:22` | Sanitise before logging (path only, no query). |
| P-4 | Only Sentry is configured. `before_send` clears request data, cookies, headers, query string and user email. Breadcrumbs include HTTP requests. | `config/initializers/sentry.rb` | Compliant. Review HTTP breadcrumbs so token-exchange URLs never carry codes. The current code does not put codes in URLs. |
| P-5 | No analytics SDK in the app. | grep for common SDKs: none found | Compliant. |
| P-6 | Sign-in stores no provider tokens. Calendar tokens are stored in plaintext. | `OauthSignInService` (no token handling); `db/schema.rb` | Calendar encryption is open item O-4. Separate workstream. |
| P-7 | Provider requests contain only client ID, scope, redirect URI, state and nonce. No cycle or health data is sent to providers. | OmniAuth strategy defaults | Compliant. |

## Decision requested (Phase 2 review)

1. **Accept option B** (section 4) as the baseline for Google and Facebook.
2. **Approve the terms gate** (section 14). Choose the backfill option (14.8a or 14.8b).
3. **Decide on the Art. 9 health-data consent** (T-4). Legal review.
4. **Approve link-from-Settings** (section 13) as the route for unlinked identities.
5. **Decide on Apple relay addresses** (section 13, proposal 2).
6. **Approve the branding changes** (section 16) before design work. Facebook needs a check against Meta's guidelines first.
7. **Approve the logging fix** (P-2) for deployment ahead of native work.
8. Approve the ticket design (section 4) before Phase 2 implementation.
9. Decide whether Apple native (Option C) is needed on iOS now, or after the Phase 3 device results (section 10).


## 18. Phase 2B: login ticket handover (final design and status)

Status: **implemented on the server, not yet used by any app build.** iOS and Android are
unchanged (owner instruction). The handover endpoints exist, and nothing in the apps calls them yet.

### 18.1 Flow

1. The app creates a PKCE verifier `V` and challenge `C = BASE64URL(SHA256(V))`.
2. The app opens the system browser (ASWebAuthenticationSession or Custom Tabs) at
   `GET /native/sign_in/<provider>?code_challenge=C`. The page renders a CSRF-protected form
   that POSTs to `/users/auth/<provider>` with `origin=native:C`. OmniAuth stores the origin
   server-side in the session.
3. The provider completes. The callback resolves the identity with `OauthSignInService`.
   Only `:signed_in` (confirmed and not refused) continues.
4. The server issues ticket `T` (256 random bits, 60 s TTL) bound to `C`. It stores only
   `SHA256(T)`. It does **not** sign the system browser in. It redirects to
   `https://<app-host>/native/callback?ticket=T`.
5. The system browser session intercepts the callback URL (HTTPS callback). The app receives `T`.
6. The app loads `GET /native/handoff?ticket=T&verifier=V` in the WebView.
7. The server claims `T` atomically (`UPDATE … WHERE used_at IS NULL AND expires_at > now`).
   It then checks `BASE64URL(SHA256(V)) == C` in constant time and confirms the account is still
   confirmed. On success it calls `login` (session rotation) and redirects to `after_sign_in_path`.
   The policy gate and onboarding apply on the destination.

### 18.2 Requirements check

| Requirement (approval) | Implementation | Test |
|---|---|---|
| Single-use | Atomic claim; a second redemption finds `used_at` set | `native_login_ticket_service_test` (replay) |
| Short-lived | 60 s TTL; expiry checked in the same atomic claim | service test (61 s) and handoff test (expired) |
| PKCE binding | S256 challenge stored with the ticket; verifier checked in constant time | service test (wrong verifier) |
| Atomic redemption | Conditional `update_all` returns the row count | service test (two attempts, one success) |
| Replay prevention | Single use plus digest storage | service and handoff tests |
| Transaction and account binding | Ticket row holds `user_id`; issued only for the confirmed account | handoff test (unconfirmed gets no ticket) |
| Session rotation | `login` calls `reset_session`; the test asserts a new session id | handoff test (rotation) |
| Secure browser-to-WebView handover | Ticket travels only by redirect to the HTTPS callback. Handoff responses are `no-store` and `Referrer-Policy: no-referrer`. The system browser is never signed in. | handoff tests |
| Policy and consent gate | Handover logs in; the gate then applies to the destination | handoff test (policy gate) |
| Cancellation and expiry | Cancel: no ticket issued. Expiry: refused. | handoff tests |
| Sensitive parameter logging | `ticket` and `verifier` filtered. Redirect log line shows `ticket=[FILTERED]` (verified). Handoff request line filtered. | `oauth_log_redaction_test` |

### 18.3 Verified logging behaviour

Rails logs `Redirected to <location>` at info level. With the parameter filter, the query value
is redacted (`ticket=[FILTERED]`). This was checked in `log/test.log`. The **cross-host** redirect
error (`ActionController::Redirecting::OpenRedirectError`) logs the full URL unfiltered. The
handover uses same-host redirects only. Keep it that way.

### 18.4 Apple native requirements (architecture assessment only)

- The handover is **provider-agnostic**. Apple web sign-in uses the form_post callback and the
  bridge cookie (ADR section 1, 2A.1). The native handover uses the system browser, so the
  bridge cookie is needed only for the web-based Apple flow.
- A **native** Sign in with Apple (`ASAuthorizationController`) is a different path. It would
  return an identity token whose audience is the **app's bundle ID**, not the Services ID.
  The server would then have to verify that token against the bundle ID. That is not implemented,
  and it is **not** needed for the handover. Decide in Phase 3.
- Apple's `sub` identifier is per team and per client. Whether the same person has the same
  `sub` across the Services ID (web) and the App ID (native) under one team must be verified in
  Apple's documentation before Phase 3. **Not verified here.**

### 18.5 Native implementation plan (for review, no native code yet)

1. **iOS:** start ASWebAuthenticationSession (`callback: .https(host:path:)`, path
   `/native/callback`) at `/native/sign_in/<provider>?code_challenge=C`. On completion, take the
   `ticket` and load `/native/handoff?ticket=T&verifier=V` in the Hotwire WebView. Add the path
   to `app_links_controller.rb` (AASA) and the entitlement. Cancel returns quietly.
2. **Android:** Custom Tab at the same start URL. An App Link intent filter for `/native/callback`
   (assetlinks already served). `MainActivity` loads the handoff URL with the verifier.
3. **Both:** the verifier is held only in memory for the attempt. Clear it after redemption.
4. **Release:** the server changes can ship first and stay inert (no app calls them). Enable per
   platform after device tests.

### 18.6 Known limits

- The verifier appears in the handoff URL, so it can reach the WebView's history. Responses are
  `no-store`, and the ticket is single-use and short-lived, so the exposure window is small.
  Use POST from the app in Phase 3 if a form-capable path is available.
- No cleanup job yet for expired ticket rows. Add a retention step to `DataRetentionJob`.
- Redemption consumes the ticket even when the verifier is wrong. A legitimate user with a bug
  in the app must restart sign-in. This is intended.

## 19. Phase 2A: implementation status (2026-11-27)

| Item | Status | Where |
|---|---|---|
| 2A.1 OAuth logging | **Done.** Filters added for `code`, `state`, `nonce`, `code_verifier`, `verifier`, `ticket`, `id_token`, `signed_request`, `assertion`, `client_assertion`, `jwt`. Failure log records the origin path only. | `config/initializers/filter_parameter_logging.rb`; `test/integration/oauth_log_redaction_test.rb` |
| 2A.2 Policy acceptance and gate | **Done.** `policy_acceptances` (append-only, no IP). Shared gate in `Authentication` before onboarding. Email sign-up writes the record in the same transaction. Dry-run beta import. | `app/models/policy_acceptance.rb`, `app/services/policy_acceptance_recorder.rb`, `app/services/policy_acceptance_beta_import.rb`, `app/models/legal/versions.rb`, `lib/tasks/policy.rake` |
| 2A.3 Authentication UX | **Done (server and markup).** Return to origin, silent cancellation, submit guard, localised copy. | `test/integration/auth_ux_test.rb` |
| 2A.4 Connect provider from Settings | **Done (server and Settings markup).** Recent authentication (15 min), policy accepted, no silent replacement, no email matching. Unlink is **not offered**, so the last-method guard is not needed yet. | `app/services/provider_link_service.rb`; `test/integration/provider_link_test.rb` |
| 2A.5 Health-data consent assessment | **Done (assessment only).** No enforcement. Legal review required. | `docs/social-auth/HEALTH-DATA-CONSENT-ASSESSMENT.md` |
| 2A.6 Branding verification | **Done (review only).** No design changes. Apple finding corrected (see below). | `docs/social-auth/BRANDING-REVIEW.md` |

### 19.1 Corrections made in Phase 2A

- **Apple:** the official HIG supports logo-only buttons. The defects are the 59×52 shape (the
  rule is 1:1) and unverified artwork. Section 16 is superseded by `BRANDING-REVIEW.md`.
- **Facebook:** non-compliant on label, logo use and colour, based on Meta's published guidance.
- **Google:** the standard G alone is permitted for an action button. The asset is unverified.
- **Spanish:** production has `i18n.fallbacks = true`, so Spanish users see English copy for
  untranslated keys (not "translation missing"). `es.yml` is a stub. This is a product decision.
- **Policy:** the approval changed the earlier proposal. There is no backfill. Existing users are
  prompted once. Genuine beta evidence is linked by a dry-run import, not by backfill.

### 19.2 Decisions taken from the approval (recorded)

- Acceptance and acknowledgement are stored separately (`terms`, `privacy`). Health-data consent
  is not part of them.
- Digests come from `Legal::Versions`, which guards the served text with a test. An edit without
  a new version fails the build.
- The gate applies to every sign-in method and platform. Its allow-list covers the acceptance
  page, legal pages, logout, account view, export, deletion and the public deletion request, `/up`
  and the app-link files. OAuth callbacks are exempt (the gate applies on the destination).
- Account deletion removes acceptance rows (`dependent: :delete_all`). Whether to retain evidence
  after deletion is a legal decision.

## 20. Phase 3-P1: login ticket handover amendment (supersedes section 18.1 and 18.6)

The GET handover in section 18 put the ticket and PKCE verifier in one URL. That is replaced.

### 20.1 What changed and why

| Concern | Section 18 (before) | Section 20 (now) |
|---|---|---|
| Redemption method | `GET /native/handoff?ticket&verifier` (state-changing GET) | `POST /native/handoff`, body: `ticket`, `verifier`. No GET route. |
| Ticket delivery | Query string on the callback URL (logged, referred) | URL fragment `…/native/callback#ticket=T`, set by a bridge page. Fragments are not sent to the server and are not logged. |
| Verifier location | Query string | Request body only. Held in the app's memory for the attempt. |
| Login CSRF | Not defended. A forged request with an attacker's own ticket and verifier would sign the victim into the attacker's account. | Defended by the WebView transaction (below). |
| CSRF exemption | None | Per-action only, for `create`, with the two checks below. No blanket exemption. |
| Session establishment | Redirect in the system browser context (not shared) | POST made by the WebView, so `Set-Cookie` lands in the WebView cookie store. |

### 20.2 Server flow

1. **WebView transaction.** The WebView calls `GET /native/transaction?code_challenge=C`. The server
   stores `{challenge: C, started_at}` in the **WebView's** session cookie and returns 204 with `no-store`.
   This is the only state the WebView creates, and it does not authenticate anyone.
2. **System browser.** `GET /native/sign_in/<provider>?code_challenge=C` renders a CSRF-protected form that
   POSTs to the provider with `origin=native:C`. OmniAuth holds the state in the system browser's session.
3. **Callback.** `OauthSignInService` resolves the identity. Only `:signed_in` (confirmed) continues. The server
   issues ticket T (60 s, single use, PKCE-bound, digest stored) and returns a **bridge page**. The bridge
   navigates to `/native/callback#ticket=T`. Response headers: `Referrer-Policy: no-referrer`,
   `Cache-Control: no-store`.
4. **Redemption.** The WebView sends `POST /native/handoff` with `ticket` and `verifier`. In order:
   a. Reject if `Sec-Fetch-Site` is present and not `none` or `same-origin`.
   b. Reject if the session has no transaction, or it is older than 5 minutes, or
      `BASE64URL(SHA256(verifier))` does not equal the transaction challenge (constant-time compare).
      **The ticket is not touched in these cases.**
   c. Claim the ticket atomically (single use, not expired, PKCE re-check, account still confirmed).
   d. Delete the transaction marker, then `login` (session rotation through `reset_session`).
   e. Redirect to `after_sign_in_path`. The policy gate and onboarding apply there.
5. **Failure.** Any failure redirects to sign-in with one generic message. No detail is revealed.

### 20.3 How the native apps must perform the handover

**No assumption is made that a system browser session or a native HTTP client shares cookies with the
WebView.** The design relies on this instead:

- The **WebView** makes the transaction request and the POST. Its response cookies are stored in its own
  store, which is the store the app's pages then use.
- **iOS (WKWebView):** load `GET /native/transaction` in the existing navigator web view, then start
  ASWebAuthenticationSession (HTTPS callback at `/native/callback`). On return, call `WKWebView.load(URLRequest)`
  with `httpMethod = "POST"`, `Content-Type: application/x-www-form-urlencoded`, body `ticket=…&verifier=…`.
  Do not use `URLSession` for this request, because its cookies would not reach the WebView.
- **Android (Android WebView):** load `GET /native/transaction` in the WebView. Start a Custom Tab
  (or App Link). On return, call `WebView.postUrl(url, "ticket=…&verifier=…".toByteArray())`.
- Both apps keep the verifier only in memory for the attempt. They **clear the verifier and the ticket** after
  the POST completes, fails, expires (60 s), or the user cancels.
- Both apps accept the callback only from the configured host and path `/native/callback`, and only with a
  fragment `ticket` that matches the 43-character format. Anything else is discarded.

### 20.4 Security requirements (status)

| Requirement | Status | Test |
|---|---|---|
| GET cannot redeem or sign in | Done (no GET route) | `GET cannot redeem a ticket` |
| POST-only redemption with the verifier in the body | Done | `the WebView redeems the ticket with a POST` |
| No blanket CSRF exemption | Done (per-action, with transaction and Sec-Fetch-Site) | `login CSRF`, `cross-site POST` |
| Login CSRF | Defended by the WebView transaction | `login CSRF: a valid ticket and verifier posted without…` |
| Forged POST does not burn a ticket | Done (transaction checked first) | `a refused forged POST does not consume the ticket` |
| Atomic single use | Done | `a replayed POST is refused` |
| Short expiry | 60 s ticket; 5 min transaction | `expired ticket`, `expired WebView transaction` |
| Session fixation and rotation | Done (`login` → `reset_session`) | `redeems the ticket … rotates the session` |
| Transaction consumed on success | Done | `the transaction marker is consumed` |
| Ticket not in URLs or Location headers | Done (fragment, bridge page) | `the ticket is delivered in a URL fragment, never in a Location header` |
| No-store and no-referrer | Done | `the bridge page sends no referrer and is not cached`, handover tests |
| Account confirmation re-checked at redemption | Done | service test (`account that is no longer confirmed`) |
| Policy gate | Done (applied at the destination) | `the handover does not bypass the policy gate` |
| Unexpected callbacks | Rejected: OmniAuth state, origin format, confirmed account, native transaction | handover and OmniAuth tests |
| Authentication material in logs | Filtered (`ticket`, `verifier`, `code`, `state`) | `oauth_log_redaction_test` (handover request line) |

### 20.5 Known limits (updated)

- The bridge page contains the ticket in its response body. That body is not logged. Its referrer and
  cache headers are set.
- The WebView POST body is not logged (form parameters are filtered).
- Expired transaction markers are removed on the next handover attempt. A cleanup job for
  `native_login_tickets` rows is still open (O-21).
- The app must not reuse a verifier. The server does not enforce this across attempts, because each attempt
  uses a fresh challenge and ticket.

## 21. Phase 3 native status (2026-11-27)

**No iOS or Android code was changed in this phase.** The approval makes the server handover amendment a prerequisite, and that is done (section 20). The reasons native work did not start in this turn:

- **Android cannot be built here.** Java 17 and the Gradle wrapper are present, but no Android SDK is installed (`ANDROID_HOME` is unset and no SDK directory exists). Installing the SDK needs the owner's approval for licence acceptance.
- **iOS can be built here** (Xcode 26.3 and iOS 26.3 simulators are present), but the native change needs a device or simulator run against the amended handover, and the Associated Domains and AASA path must be deployed first. That is an external dependency, and the hotfix deployment is pending.
- **Apple artwork** and **Meta's "f" logo** need owner downloads (`BRANDING-REVIEW.md`).

### 21.1 Native work to do once approved (in order)

1. **iOS (Hotwire Native):**
   - Confirm the minimum supported iOS version (currently 17.4 in `project.pbxproj`). Do not raise it. Check whether HTTPS callbacks for ASWebAuthenticationSession are available on the supported versions. If they are not, use a custom-scheme callback on older versions, with the same fragment ticket.
   - Start `ASWebAuthenticationSession` at `/native/sign_in/<provider>?code_challenge=C` with the HTTPS callback at `/native/callback`.
   - After `GET /native/transaction` in the navigator's WebView, return the ticket from the fragment and POST `ticket` and `verifier` with `WKWebView.load(URLRequest)`.
   - Clear the verifier and ticket after the attempt. Handle cancellation without an alert.
2. **Android (Hotwire Native):**
   - Custom Tab at the same start URL, with a verified App Link intent filter for `/native/callback` (`assetlinks.json` is already served).
   - Start the transaction in the WebView, return the ticket, and POST the handover with `WebView.postUrl`.
   - Handle process recreation (the verifier must survive it only if the attempt is still valid, otherwise discard it) and cold and warm starts.
3. **Both:** keep Hotwire Native navigation unchanged. Do not duplicate account, identity or policy logic in the apps. The server stays the single authority.

### 21.2 Verification required per platform

Build result, simulator or emulator run, physical device run, Login and Sign Up entry points, Settings linking, cancellation, session persistence, logout and re-authentication. None of these has been run for native in this phase.
