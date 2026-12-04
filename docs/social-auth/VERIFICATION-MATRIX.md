# Social Auth Verification Matrix

Last updated: 2026-11-27 (end of Phase 2B). Live verification is pending for every row.

Rules for this matrix:
- A cell is **VERIFIED** only with evidence listed in the "Evidence" column.
- Mocked OmniAuth responses are **not** live verification.
- Token-endpoint checks with a fake authorization code confirm the request reached the
  provider. They do not prove a sign-in completed.

## Status legend

| Status | Meaning |
|---|---|
| VERIFIED WORKING | Live end-to-end evidence with a real account |
| IMPLEMENTED BUT UNVERIFIED | Code and config in place, no live evidence |
| PARTIALLY IMPLEMENTED | Some steps missing or known broken |
| IMPLEMENTED BUT FAILING | Known failure with evidence |
| NOT IMPLEMENTED | No code |
| BLOCKED | Cannot proceed. Named blocker |
| NOT APPLICABLE | Not a supported combination |

## Matrix

| Provider | Web | iOS | Android |
|---|---|---|---|
| **Google** | IMPLEMENTED BUT UNVERIFIED (Phase 1 tests and a live token-exchange check) | PARTIALLY IMPLEMENTED (web flow in WKWebView; embedded-WebView risk, not yet verified on device) | PARTIALLY IMPLEMENTED (web flow in WebView; same risk) |
| **Facebook** | IMPLEMENTED BUT UNVERIFIED (Phase 1 tests; live check inconclusive) | PARTIALLY IMPLEMENTED (web flow in WKWebView, no native SDK) | PARTIALLY IMPLEMENTED (web flow in WebView, no native SDK) |
| **Apple** | IMPLEMENTED BUT UNVERIFIED (key defect fixed, cookie fixed, live token-exchange reached Apple) | PARTIALLY IMPLEMENTED (web flow in WKWebView; cookie fix applies; Safari/WKWebView behaviour not verified) | PARTIALLY IMPLEMENTED (web flow in WebView; corrected in Phase 2 from NOT APPLICABLE, because the Apple button renders in the Android WebView) |

## Per-combination detail

### Google

| Stage | Web | iOS | Android |
|---|---|---|---|
| Code implementation | Yes (`devise.rb`, callback controller, `OauthSignInService`) | Web only | Web only |
| Automated tests | Yes: `omniauth_csrf_test`, `oauth_sign_in_service_test`, `omniauth_callbacks_controller_test`, `omniauth_state_session_test` (mocked) | None (no XCTest) | None (no instrumentation test) |
| External config | Not verified (console not accessible) | Web client redirect only | Web client redirect only |
| First-time registration | Not verified live | Not verified | Not verified |
| Returning-user sign-in | Mock only | Not verified | Not verified |
| Existing account linking (verified email) | Mock only | Not verified | Not verified |
| Session established | Mock only | Not verified | Not verified |
| Session persists | Not verified | Not verified | Not verified |
| Cancel / error handling | Mock only (`access_denied`) | Not verified | Not verified |
| Logout and re-login | Not verified | Not verified | Not verified |
| Live E2E | **No** (live token-exchange with fake code: request reached Google, code rejected as malformed) | No | No |

### Facebook

| Stage | Web | iOS | Android |
|---|---|---|---|
| Code implementation | Yes | Web only | Web only |
| Automated tests | Mock only (no Facebook-specific test) | None | None |
| External config | Not verified | Not verified | Not verified |
| First-time registration | Not verified | Not verified | Not verified |
| Returning-user sign-in | Not verified | Not verified | Not verified |
| Account linking | Blocked by policy: unverified email never links (`oauth_sign_in_service_test`) | Same | Same |
| Session established | Not verified | Not verified | Not verified |
| Session persists | Not verified | Not verified | Not verified |
| Cancel / error handling | Not verified | Not verified | Not verified |
| Logout and re-login | Not verified | Not verified | Not verified |
| Live E2E | **No** (live token-exchange: `code=100 Invalid verification code format`, inconclusive for app secret and redirect URI) | No | No |

Note: Docs disagree on whether Facebook credentials exist on Render (see
`docs/M2-OAUTH-SETUP.md`, `docs/PROGRESS.md`, `docs/BACKLOG.md`). Confirm in the Meta console.

### Apple

| Stage | Web | iOS | Android |
|---|---|---|---|
| Code implementation | Yes, including private key normalisation and SameSite bridge cookie | Web only | NOT APPLICABLE |
| Automated tests | Yes: `apple_private_key_test` (15), `apple_oauth_state_bridge_test` (10), `oauth_sign_in_service_test` | None | NOT APPLICABLE |
| External config | Not verified (key format and Services ID / return URL need checking) | Same as web | NOT APPLICABLE |
| Key formatting | **Confirmed defect** fixed: quoted and flattened keys produced the logged `invalid curve name`. Local `.env` value parses under both old and new code. Production value unverified. | Same | NOT APPLICABLE |
| Cross-site callback cookie | **Confirmed defect** fixed: browser experiment showed the Lax session cookie is not sent on cross-site POST. Bridge cookie (SameSite=None) restores state. | Safari/WKWebView behaviour not verified | NOT APPLICABLE |
| First-time registration | Not verified live | Not verified | NOT APPLICABLE |
| Returning-user sign-in (uid lookup) | Mock only (`apple` repeat without email) | Not verified | NOT APPLICABLE |
| Existing account linking (verified email) | Mock only. Unverified Apple email never links. | Not verified | NOT APPLICABLE |
| Session established | Mock only | Not verified | NOT APPLICABLE |
| Session persists | Not verified | Not verified | NOT APPLICABLE |
| Cancel / error handling | Not verified | Not verified | NOT APPLICABLE |
| Logout and re-login | Not verified | Not verified | NOT APPLICABLE |
| Live E2E | **Partial**: live callback reached Apple's token endpoint (`invalid_grant` for fake code, after state matched). Consistent with the client secret being accepted. Not a sign-in. | No | NOT APPLICABLE |

## Blockers

| Blocker | Affects | Owner action |
|---|---|---|
| No access to Google, Meta or Apple developer consoles | All console checks | Provide access or verify with the checklist |
| No `config/master.key` in the repo | Credentials-based values | Confirm which values live in Render env |
| No physical iOS or Android device run | All mobile cells | Device test plan in Phase 3 |
| No real provider account used in tests | All "live" cells | Test accounts per provider (see E2E checklist) |
| Production database not audited | Migration step | Run `MIGRATION-SAFETY.md` queries |

## Entry-point matrix: 18 provider-platform-screen combinations

Live verification is **pending for all 18 rows** (owner instruction). Automated results
below are tests, not live evidence. Mocked provider responses are not live verification.

Columns:

- **Renders:** the button appears on the screen. Web: `social_entry_points_test`, `auth_ux_test`.
  iOS and Android: the same markup in the Hotwire WebView (not yet on a device).
- **Start and return:** the POST to the provider is accepted and the callback returns to the app.
  Web: partly covered by OmniAuth tests and the live token-exchange checks. Native: the server
  handover is tested (`native_handoff_test`). App-side return is **not implemented** (Phase 3).
- **Terms gate:** **ENFORCED** for every sign-in method (`policy_gate_test`).
- **UX:** origin return, silent cancellation, submit guard (`auth_ux_test`).
- **Live:** **Pending.**

| # | ID | Provider | Platform | Screen | Renders | Start and return | Terms gate | UX | Status |
|---|---|---|---|---|---|---|---|---|---|
| 1 | G-W-LOG | Google | Web | Login | Automated | Partly (mock); live pending | Enforced (automated) | Automated | IMPLEMENTED BUT UNVERIFIED |
| 2 | G-W-REG | Google | Web | Registration | Automated | Partly (mock); live pending | Enforced (automated) | Automated | IMPLEMENTED BUT UNVERIFIED |
| 3 | G-I-LOG | Google | iOS | Login | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED |
| 4 | G-I-REG | Google | iOS | Registration | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED |
| 5 | G-A-LOG | Google | Android | Login | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED |
| 6 | G-A-REG | Google | Android | Registration | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED |
| 7 | F-W-LOG | Facebook | Web | Login | Automated | Partly (mock); live pending | Enforced (automated) | Automated | IMPLEMENTED BUT UNVERIFIED |
| 8 | F-W-REG | Facebook | Web | Registration | Automated | Partly (mock); live pending | Enforced (automated) | Automated | IMPLEMENTED BUT UNVERIFIED |
| 9 | F-I-LOG | Facebook | iOS | Login | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED (brand non-compliant, B-3) |
| 10 | F-I-REG | Facebook | iOS | Registration | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED (brand non-compliant, B-3) |
| 11 | F-A-LOG | Facebook | Android | Login | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED (brand non-compliant, B-3) |
| 12 | F-A-REG | Facebook | Android | Registration | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED (brand non-compliant, B-3) |
| 13 | A-W-LOG | Apple | Web | Login | Automated | Partly (form_post bridge cookie fixed; live partial) | Enforced (automated) | Automated | IMPLEMENTED BUT UNVERIFIED |
| 14 | A-W-REG | Apple | Web | Registration | Automated | Partly (as 13) | Enforced (automated) | Automated | IMPLEMENTED BUT UNVERIFIED |
| 15 | A-I-LOG | Apple | iOS | Login | Shared markup, not on device | Server handover automated; app not built. Safari and WKWebView unverified. | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED (artwork and 1:1 shape, B-1) |
| 16 | A-I-REG | Apple | iOS | Registration | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED (B-1) |
| 17 | A-A-LOG | Apple | Android | Login | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED |
| 18 | A-A-REG | Apple | Android | Registration | Shared markup, not on device | Server handover automated; app not built | Enforced (automated) | Automated (server) | PARTIALLY IMPLEMENTED |

### Account linking from Settings (applies to rows 1 to 18, Settings page)

| Check | Result |
|---|---|
| Connect Google, Facebook or Apple from Settings (signed in, recent, accepted) | Automated (`provider_link_test`) |
| Apple private relay address connects without merging | Automated |
| Identity belonging to another account is refused | Automated |
| Existing different identity is not replaced silently | Automated |
| Signed-out, stale (over 15 min) or not-accepted users cannot link | Automated |
| Cancellation returns to Settings silently | Automated |
| Live: each provider, each platform | **Pending** |

### Per-row checks still to record for live verification

| Check | Result |
|---|---|
| Button renders with the correct accessible name | Web: automated. Native: pending. |
| Start request reaches the provider | Pending live for all rows. |
| Callback returns to the app (not an external browser) | Pending. Phase 3 for native. |
| Cancel returns to the originating screen silently | Automated (server). Live pending. |
| Error copy is localised (en, de) | Keys present in en and de. Spanish falls back to English (`i18n.fallbacks`). |
| Loading and double-submit protection | Automated (markup). Stimulus behaviour in a browser pending. |
| Brand compliance of the button | Apple: shape and artwork (B-1). Facebook: label, logo and colour (B-3). Google: asset check (B-2). See BRANDING-REVIEW.md. |
| Terms gate enforced | Automated for all rows. |
| Onboarding after first sign-in | Automated (mock). Live pending. |
| Returning user lands on the correct page | Automated (mock). Live pending. |

## Blockers

| Blocker | Affects | Owner action |
|---|---|---|
| No access to Google, Meta or Apple developer consoles | All console checks | Provide access or verify with the checklist |
| No `config/master.key` in the repo | Credentials-based values | Confirm which values live in Render env |
| No physical iOS or Android device run | All mobile cells | Device test plan in Phase 3 |
| No real provider account used in tests | All "live" cells | Test accounts per provider (see E2E checklist) |
| Production database not audited | Migrations (uid indexes, policy, handover) | Run `MIGRATION-SAFETY.md` queries |
| Apps not changed | Native start and return | Phase 3 approval after the ADR review |
| Dev DB schema drift (unrepresented migration) | Schema consistency | Owner identifies the source (ADR section 19 and DECISION-LOG) |

## Phase 3 update (2026-11-27): screens, handover and statuses

Status legend for the release controls (kept separate, per owner instruction):

| Stage | Login (Web) | Sign Up (Web) | Login (iOS) | Sign Up (iOS) | Login (Android) | Sign Up (Android) |
|---|---|---|---|---|---|---|
| 1. Implementation complete | Yes (Option B) | Yes (Option B) | No (not started) | No | No | No |
| 2. Automated tests passing | Yes (`social_auth_component_test`, `social_entry_points_test`, `auth_ux_test`) | Yes | n/a | n/a | n/a | n/a |
| 3. Build verified | Web app builds and renders | Web app builds and renders | Not built for the new handover | Not built | Android SDK missing | Android SDK missing |
| 4. External configuration verified | No (console access needed) | No | No | No | No | No |
| 5. Live end-to-end verified | **No** | **No** | **No** | **No** | **No** | **No** |
| 6. Production release approved | No | No | No | No | No | No |

Each provider has the same status for each screen:

| Provider | Web Login | Web Sign Up | iOS Login | iOS Sign Up | Android Login | Android Sign Up |
|---|---|---|---|---|---|---|
| Apple | Pending (1-5) | Pending (1-5) | Pending (native not started) | Pending | Pending | Pending |
| Facebook | Pending (1-5) | Pending (1-5) | Pending (native not started) | Pending | Pending | Pending |
| Google | Pending (1-5) | Pending (1-5) | Pending (native not started) | Pending | Pending | Pending |

Evidence used for the web column (not live authentication evidence):
- Automated: 806 runs, 0 failures (see DECISION-LOG for the run).
- Screenshots (desktop 1280 and mobile 390, web): `docs/social-auth/screenshots/` (login, sign-up, policy acceptance, error state).
- Measured geometry: three buttons, 322 by 52 px, no horizontal overflow at 390 and 1280 px.
- Headless browser: the gated session reached `/policy/accept`. The wrong-password error displayed.

Not evidence: mocked OmniAuth responses, fake authorisation codes, screenshots of an unsigned page, and headless browser runs against a local server.

### Handover security matrix (native, server side)

See ADR-001 section 20.4. All requirements have an automated test. Live device verification is pending.

### Remaining blockers for the verification matrix

- No provider console access (external configuration cannot be verified).
- No device or simulator run of the native apps.
- Android SDK not installed.
- Apple and Meta official logo artwork not in the repository (`BRANDING-REVIEW.md`).
