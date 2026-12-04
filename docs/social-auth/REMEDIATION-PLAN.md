# Social Authentication Remediation Plan

Owner: engineering. Status as of 2026-11-27.
Phase 1 is complete. Phase 2 (architecture) is proposed in `ADR-001`. Phase 3 (native
implementation) waits for architectural review.

Related: `ADR-001-native-authentication.md`, `VERIFICATION-MATRIX.md`,
`EXTERNAL-CONFIG-CHECKLIST.md`, `E2E-TEST-CHECKLIST.md`, `MIGRATION-SAFETY.md`,
`DECISION-LOG.md`.

## Principles (agreed)

- Shared Rails backend. One identity policy (`OauthSignInService`).
- No weakening of CSRF or cookie protections.
- Preserve existing accounts, passwords and data. No automatic merges or deletes.
- Social sign-in stays separate from Google Calendar authorisation.
- TDD: failing test first, then the smallest change.

## Phase 1: Security and web authentication

| ID | Item | Priority | Status | Files | Evidence |
|---|---|---|---|---|---|
| P1-1 | Establish test baseline | High | Done | n/a | 607 runs, 0 failures (before changes) |
| P1-2 | Apple private key normalisation and boot validation | High | Done | `app/services/apple_private_key.rb`, `config/initializers/devise.rb`, `test/services/apple_private_key_test.rb` | 15 tests. Reproduced logged `invalid curve name` for quoted and flattened values. |
| P1-3 | Remove ineffective CSRF bypass | High | Done | `config/initializers/omniauth.rb`, `test/integration/omniauth_csrf_test.rb`, `test/controllers/sessions_controller_test.rb` | Confirmed from gem source the override was never called. 7 tests with forgery protection on. |
| P1-4 | Secure account linking | High | Done | `app/services/oauth_sign_in_service.rb`, `app/controllers/users/omniauth_callbacks_controller.rb`, locales | 22 service tests. Against old logic 11 fail (defects reproduced). |
| P1-5 | Persist provider uid on link; Calendar disconnect keeps `google_uid` | High | Done | `oauth_sign_in_service.rb`, `app/models/user.rb`, `test/models/user_test.rb` | Old dead branch at `user.rb` removed. |
| P1-6 | Identity uniqueness: audit, guarded migration, validation | Medium | Done (dev only) | `db/migrate/20261127120000_...rb`, `db/schema.rb`, `user.rb` validation | Migration aborts on duplicates. Not deployed. |
| P1-7 | Apple callback cookie (SameSite) | High | Done | `lib/apple_oauth_state_bridge.rb`, `config/initializers/apple_oauth_state_bridge.rb`, `test/middleware/apple_oauth_state_bridge_test.rb`, `test/integration/omniauth_state_session_test.rb` | Browser: cross-site POST rejected before; now reaches provider. Session cookie unchanged. |
| P1-8 | Live web verification where possible | Medium | Done (partial) | n/a | Fake-code token-exchange checks. No real account sign-in. |
| P1-9 | Remove dead or misleading tests | Low | Done | `test/controllers/sessions_controller_test.rb` | Removed a test that passed only because forgery protection is off in test. |
| P1-10 | Docs | Medium | Done | `docs/social-auth/*` | This folder. |

### Phase 1 open items (not blocking Phase 2 review)

| ID | Item | Owner | Notes |
|---|---|---|---|
| O-1 | Confirm production `APPLE_PRIVATE_KEY` format | Owner | Check Render value shape. Check logs for the boot warning after deploy. |
| O-2 | Run migration audit on production | Owner | See `MIGRATION-SAFETY.md`. |
| O-3 | Deploy Phase 1 changes | Owner | Not deployed. Requires approval. |
| O-4 | Calendar tokens stored in plaintext | Calendar workstream | Separate. Encryption needs a key rotation plan. |
| O-5 | Calendar `state` not bound to browser session | Calendar workstream | Separate. Lower risk. |
| O-6 | Spanish locale stub has no `oauth` keys | i18n | 23 locales are declared, only `en`/`de` are complete. Existing gap. |
| O-7 | Google id_token decoded without signature check | Provider | Mitigated by TLS back-channel and userinfo. Consider verification later. |
| O-8 | `Season Native` vs `Turbo Native|Hotwire Native` UA mismatch | Low | Removed CSRF bypass made it inert. Check other uses before changing. |
| O-9 | `docs/ios.md`, `CLAUDE.md` describe a token bridge that does not exist | Docs | Update during Phase 3. |
| O-10 | Safari and WKWebView behaviour of the Apple bridge cookie | Phase 3 device test | Not verified on Safari or WKWebView. |
| O-11 | Logs contain `[OmniAuth Failure]` with provider error text | Security | Review for leaked tokens before log retention changes. |

## Phase 2: Mobile architecture

| ID | Item | Status |
|---|---|---|
| P2-1 | Architecture decision record | Proposed (`ADR-001-native-authentication.md`) |
| P2-2 | Review and approval | Pending owner |
| P2-3 | Login ticket design (PKCE-bound, single-use) | Design in ADR section 4, not implemented |

## Phase 2 review items (added 2026-11-27; reviewed before native work)

Source: ADR-001 sections 13 to 17. Nothing here has been implemented, except the new
regression tests noted below.

| ID | Item | Priority | Dependency | Status |
|---|---|---|---|---|
| R-1 | **Terms and privacy gate** (T-1 to T-3): `policy_acceptances` table, `/policy/accept`, server-side gate. Email sign-up writes a row. | **Critical** (legal) | Owner approval; backfill decision (14.8) | Proposed |
| R-2 | **Logging fix** (P-2, P-3): filter `code`, `state`; add `ticket`, `verifier` before Phase 2 ships; sanitise `origin` in the failure log. | **High** (security) | None | Proposed. Quick, low risk. |
| R-3 | Health-data consent gate (T-4): explicit Art. 9 checkbox, `ConsentCheck` wired deliberately | **High** (legal) | Legal review | Proposed. Decision needed. |
| R-4 | Return to originating screen (U-1) | Medium | None | Proposed |
| R-5 | Silent cancellation (U-2). Confirm the Apple cancel code first. | Medium | Live Apple test | Proposed |
| R-6 | Loading state and double-submit protection (U-3) | Medium | None | Proposed |
| R-7 | Link from Settings for unlinked identities (L-3b, L-5, F-L2) | High | Design decision | Proposed |
| R-8 | Apple relay duplicate-account handling (F-L1) | High | Owner decision | Proposed |
| R-9 | Brand compliance: Apple button (B-1), Facebook colour and button (B-3), Google asset and label (B-2) | High (review risk) | Design approval; Meta guideline check | Proposed. **No changes made.** |
| R-10 | Abandoned social sign-up cleanup (ADR 14.7) | Medium | R-1 | Proposed |
| R-11 | Entry-point regression coverage (web) | Done | None | **Done**: `test/integration/social_entry_points_test.rb` (6 tests). The ToS test is skipped until R-1. |
| R-12 | Update `docs/M2-OAUTH-SETUP.md` status (gitignored file) | Low | None | Done locally (not committed; file is gitignored) |

## Phase 3: Mobile implementation (after Phase 2 approval)

| ID | Item | Status |
|---|---|---|
| P3-1 | iOS `ASWebAuthenticationSession` flow and handoff | Not started |
| P3-2 | Android Custom Tabs flow and handoff | Not started |
| P3-3 | AASA and assetlinks path updates | Not started |
| P3-4 | Device verification (cancel, return, persistence, logout) | Blocked on devices and test accounts |

## Phase 4: End-to-end verification

See `VERIFICATION-MATRIX.md` and `E2E-TEST-CHECKLIST.md`. All cells are pending live evidence.

## Dependencies

- P1-7 (Apple cookie) before any Phase 3 Apple work.
- P1-6 (migration) requires the audit in `MIGRATION-SAFETY.md` before deploy.
- P3 depends on the ADR decision and on device test accounts.

## Phase 2A and 2B status (2026-11-27)

Full detail: ADR-001 sections 18 and 19. Approval items mapped to status:

| ID | Item | Status | Evidence |
|---|---|---|---|
| 2A.1 | OAuth logging remediation | **Done** (not deployed) | `oauth_log_redaction_test` (8 tests); `filter_parameter_logging.rb`; `safe_origin` |
| 2A.2 | Policy acceptance and shared gate | **Done** (not deployed; migration not applied to production) | `policy_gate_test` (24), `policy_acceptance*_test`, `legal_versions_test`; skipped test replaced |
| 2A.2b | Beta evidence preservation | **Dry run implemented.** Not applied. Legal decision needed. | `policy_acceptance_beta_import_test` (8); `rake policy:import_beta_acceptances` |
| 2A.3 | Authentication UX | **Done** (server and markup) | `auth_ux_test` (11). Browser behaviour of the submit guard pending. |
| 2A.4 | Connect provider from Settings | **Done** (server and Settings markup) | `provider_link_test`, `provider_link_service_test` (18). Unlink not offered. |
| 2A.5 | Health-data consent assessment | **Done** (assessment only) | `HEALTH-DATA-CONSENT-ASSESSMENT.md` |
| 2A.6 | Branding compliance review | **Done** (review only). No design changes. | `BRANDING-REVIEW.md` |
| 2B.1 | Login ticket design | **Done** | ADR-001 section 18 |
| 2B.2 | Server-side handover (TDD) | **Done** (server). Apps unchanged. | `native_login_ticket_service_test` (9), `native_login_ticket_test` (4), `native_handoff_test` (12) |
| 2B.3 | Activation and policy integration | **Done** (confirmed-only, gate on destination) | `native_handoff_test` |
| 2B.4 | Automated and security regression tests | **Done** | Full suite green (see DECISION-LOG) |
| 2B.5 | Native implementation plan | **Done** (plan only) | ADR-001 section 18.5 |

### Open items after Phase 2

| ID | Item | Owner | Blocks |
|---|---|---|---|
| O-12 | Production logs: `code` and `state` are logged at info level in production since `d2da2e3` (2026-11-25). Fix shipped locally only. | Owner | Deployment and log-retention decision (do not delete logs without approval) |
| O-13 | Health consent: lawful basis, wording, withdrawal semantics, minors | Legal | Any enforcement (H-1, H-2) |
| O-14 | Withdrawal has no effect today | Engineering after legal | Health consent |
| O-15 | Weekly-feedback email carries email, name and free text to an external mailbox | Product and legal | Health consent (H-3) |
| O-16 | Period reminder email contains predicted dates via a processor | Product and legal | Health consent (H-4) |
| O-17 | Beta evidence import: confirm the beta wording equals Terms and Privacy version 1.0 | Legal | `policy:import_beta_acceptances APPLY=1` |
| O-18 | Dev database has columns and rows with no migration in the repository | Owner | Schema consistency (DECISION-LOG) |
| O-19 | Apple `sub` compatibility between Services ID (web) and App ID (native) | Engineering | Phase 3 Apple native |
| O-20 | Apple artwork, Google asset and Meta brand values | Design | V-1 to V-3 (BRANDING-REVIEW.md) |
| O-21 | Expired login ticket cleanup | Engineering | Retention |
| O-22 | Spanish: `es.yml` is a stub. Production falls back to English. | Product | Localisation decision |
| O-23 | Cross-host redirects log the full URL (`OpenRedirectError`). Current redirects are same-host. | Engineering | None now |

## Phase 3 status (2026-11-27)

| ID | Item | Status | Evidence / blocker |
|---|---|---|---|
| P0 | Logging hotfix (isolated, based on `origin/main`) | **Prepared, awaiting deployment approval.** No commit, no push. | `hotfix/` patch; 615 runs, 0 failures on the hotfix worktree (with `.env`). `HOTFIX-OAUTH-LOGGING.md`. Deployed SHA to confirm. |
| P0 | Incident assessment | **Open.** Window starts earlier than 2026-11-25 (2026-04-06 at info). | `INCIDENT-ASSESSMENT-OAUTH-LOGGING.md`. Needs Render history and retention data. |
| P1 | Handover amendment: POST, transaction binding, fragment, no-store, login CSRF defence | **Done** (server). 8 new tests. ADR-001 section 20. | 806 runs, 0 failures |
| P2 | Option B: shared component on Login and Sign Up | **Done** (web). | `social_auth_component_test`; screenshots in `docs/social-auth/screenshots/` |
| P2 | Official artwork | **Partly.** Google G official. Apple and Facebook logos are **not** official yet. | `BRANDING-REVIEW.md`; blockers O-20 |
| P3 | iOS and Android native | **Not started.** iOS toolchain present. Android SDK missing. | ADR-001 section 21 |
| P3 | Apple architecture | **Recommendation written.** Two facts open. | `APPLE-ARCHITECTURE-DECISION.md`; App Store 4.8 verified |
| P4 | Privacy mitigations | **Done** (flagged, reversible): weekly email suspended by default, predicted dates removed from reminders. | `privacy_mitigations_test` (5) |
| P4 | Spanish authentication copy | **Drafts done**, with a test that blocks silent fallback. Native-speaker review pending. | `i18n_test` (3) |
| P4 | Database drift | **Documented.** No change made. | `DATABASE-DRIFT.md` |
| P4 | Migration safety | **Verified** from committed schema. Full replay fails (pre-existing). Deploy runs migrations automatically. | `MIGRATION-SAFETY.md` |
| P4 | Live verification of the 18 entry points | **Pending** (all). | `VERIFICATION-MATRIX.md` |

### Release blockers (must clear before production)

| Blocker | Type |
|---|---|
| Production logs since 2026-04 (incident) and the legal decision on notifiability | Release and privacy |
| Deploy the logging hotfix first (approval) | Release |
| Render deploy runs migrations automatically: approve the window and run the uid duplicate audit | Release (data) |
| Apple and Meta official artwork | Release (provider compliance) |
| Health-data consent (legal), and the withdrawal defect (H-1) | Release (legal). Withdrawal has no effect today. |
| Native iOS and Android implementation, device verification | Release |
| Live verification of all 18 entry points | Release |
| Spanish native-speaker review | Release (localisation) |
| Google test credentials in CI | Process (not a user-facing blocker) |
