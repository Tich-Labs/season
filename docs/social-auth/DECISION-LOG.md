# Social Auth Decision and Progress Log

Newest entries at the bottom. Each entry records the decision, the evidence and what changed.

## 2026-11-27: Phase 1 start

**Baseline.** `bin/rails test`: 607 runs, 0 failures, 0 errors. Working tree had one
unrelated untracked file (`Season.code-workspace`), which was left untouched.

**Environment note.** The dev database is ahead of this checkout's `db/schema.rb`. It contains
`reminders.messages`, `reminders.lead_days` and four `users.contraception_*` columns that
no migration in this checkout creates. Those columns were **not** committed. The schema
dump was restored from a backup and only the three new indexes were added by hand.

## D1: Apple key handling (confirmed defect, fixed)

**Finding.** `OpenSSL::PKey::EC.new` fails with `invalid curve name` for two shapes of
`APPLE_PRIVATE_KEY`: wrapped in double quotes (as in `.env.template`), and newlines flattened
to spaces. Both reproduced in `/tmp` before any code change. These match the 9 logged
`POST /users/auth/apple` failures in `log/development.log`.

**Decision.** Normalise in `ApplePrivateKey` (quotes, escaped and CRLF newlines, flattened
lines). Validate at boot and log a key-free message. Do not raise at boot.

**Not established.** The production value's shape. The local `.env` value parses under
both the old and new code, so local config did not cause the logged failures.

**Note.** Early shape checks gave misleading counts because of shell escaping. The
conclusion above was re-checked in a Ruby file.

## D2: CSRF bypass (removed)

**Finding.** `config/initializers/omniauth.rb` overrode `OmniAuth::Strategy#verified_request?`.
The gem sets `OmniAuth.config.request_validation_phase` to `TokenVerifier`, so the override
was never called. The user-agent bypass was inert.

**Decision.** Delete the override. Keep the gem's token validation (forgery protection on).
Replace the test that claimed to test the bypass. It passed only because forgery protection
is off in the test environment.

**Test facts learned.**
- Per-form tokens are bound to the form action. The test reads the Google form's token.
- OmniAuth turns a CSRF failure into its failure redirect, not a 422. The test asserts a
  redirect to sign-in with no provider redirect.

## D3: Account linking policy

**Finding (confirmed defects in `User.find_or_create_from_oauth`).**
1. Email matched an existing account and signed in without verification (any provider).
2. Unconfirmed accounts could sign in through OAuth.
3. The uid assigned to a linked account was never saved (dead `blank?` branch).
4. A different stored Google uid could be silently overwritten.
5. Disconnecting Calendar nulled `google_uid`, breaking Google sign-in.

**Decision.** `OauthSignInService` with this policy:
- A stored provider uid is authoritative.
- Link by email only if the provider verifies the email (Google `info.email_verified`,
  Apple `email_verified` cast from string), the account is confirmed, and no different
  identity is stored.
- Facebook email is never treated as verified.
- New accounts are confirmed only when the provider verified the email.
- Unconfirmed accounts never receive a session.
- No merges, deletes or password changes.

**Evidence.** 22 service tests. Run against the old logic: 11 fail. The adapter was
temporary and deleted afterwards.

**Also.** Legacy `find_or_create_from_oauth` and `resolve_oauth_uid_column` removed from
`User`. Callers now use the service.

## D4: Identity uniqueness (guarded, not deployed)

**Decision.** Validation `uniqueness` on the three uid columns, plus a migration with
partial unique indexes built `CONCURRENTLY`. The migration aborts on any duplicate and
never resolves one.

**Evidence.** Detection tested by inserting a duplicate in a rolled-back transaction.
Migration run on the local dev database only.

**Open.** Production has not been audited. See `MIGRATION-SAFETY.md`.

## D5: Apple callback cookie (confirmed cause, fixed)

**Finding.** Apple's `form_post` callback is a cross-site POST. The Rails session cookie is
`SameSite=Lax`.

**Experiment (Playwright and Chromium, local dev server, throwaway script in `/tmp`).**
- Cross-site POST to the Apple callback, with a valid state from the same browser:
  rejected with `NoMethodError: bytesize for nil`. The state was missing from the session.
- Same-site POST (control), same state: state matched. The callback reached Apple's token
  endpoint and returned `invalid_grant` for a fake code.

**Correction to the experiment.** Two early runs were invalid: the state was never captured,
and then the first POST overwrote the session cookie before the control ran. Both were
fixed. A later run used an old Puma process that still held port 3000 and had no bridge
loaded. It was stopped and the server was restarted.

**Decision.** Do not change `SameSite` on the session cookie (that would weaken it globally).
Add a dedicated cookie, `season_apple_oauth`, with `SameSite=None; Secure; HttpOnly`, path
`/users/auth/apple`, 10-minute TTL. It carries only the attempt's state and nonce, signed
with a JSON-serialised `MessageVerifier`. It is cleared on callback. The middleware sits
after the session store and before the Apple strategy.

**Evidence.** 10 middleware tests. Session cookie policy asserted unchanged (`Lax`).
Real stack: cookie set with the expected attributes. Cross-site POST now passes the state
check and reaches Apple's token endpoint, the same as the same-site control.

**Not verified.** Safari and WKWebView. Chromium only.

## D6: Live token-exchange checks (fake code, no user data)

Run through the app's own callbacks. Only the provider error class was read from the log.

| Provider | Result | Reading |
|---|---|---|
| Apple | `invalid_grant` after state matched | Consistent with client secret accepted. Not proof. |
| Google | `invalid_grant: Malformed auth code` after state matched | Consistent with client credentials accepted. Not proof. |
| Facebook | `code=100 Invalid verification code format` | Inconclusive for app secret and redirect URI. |

No real account was used. No sign-in completed.

## D7: Calendar separation

Disconnecting Calendar no longer clears `google_uid`. Sign-in does not read or write
Calendar tokens (tested). Calendar token encryption and state binding are **not** changed
here. They are recorded as open items O-4 and O-5 in `REMEDIATION-PLAN.md`.

## D8: Native architecture (proposed only)

See `ADR-001-native-authentication.md`. Recommended: system browser consent with a
single-use PKCE-bound login ticket, then session handoff into the WebView. Awaiting review.

## Test results

| Point in time | Result |
|---|---|
| Baseline | 607 runs, 0 failures |
| After D1 to D3 | 662 runs, 0 failures |
| After D4 and D5 | 674 runs, 0 failures |
| After lint fixes (RuboCop, 17 files) | No offenses. Targeted rerun: 147 runs, 0 failures. |

## Blockers

See the "Blockers" section of `VERIFICATION-MATRIX.md`.

## Not done (out of scope for this phase)

- Deploying anything. Changing production environment variables. Running the migration in production.
- Native iOS and Android changes. Waiting on the ADR review.
- Calendar token encryption, Calendar state binding and Calendar refactor.

## 2026-11-27: Phase 2 review (entry points, lifecycle, terms, UX, branding, privacy)

Scope set by the owner: review and document only. No native implementation. No design changes.

**Findings, with evidence (details in ADR-001 sections 13 to 17):**

- **T-1 (critical, confirmed):** social sign-up creates accounts with no terms acceptance. Terms
  enforcement on email sign-up was added on 2026-05-06 (`54d6276`); social sign-in dates from
  2026-04-06 (`3243ee3`).
- **T-2 (confirmed):** email sign-up checks that `terms_accepted=1` is present. It records no version,
  timestamp or digest.
- **T-3 (confirmed):** no acceptance gate. Onboarding has no terms step.
- **T-4 (confirmed, legal question):** `ConsentCheck` (health-data consent gate) is included in no
  controller. Signed-in users are not gated on Art. 9 consent.
- **P-2 (confirmed, security):** request logs contain OAuth `code` and `state` in plaintext. The
  filter list lacks both. Values were seen in `log/development.log` and are not reproduced here.
- **F-L1 (confirmed by code):** a different or Apple-relay email creates a second account.
- **F-L2 (confirmed by code):** no authenticated link flow exists, so unlinkable identities have no route.
- **U-1, U-2, U-3 (confirmed):** failures return to login; cancellation shows an error; no double-submit protection.
- **B-1 (likely non-compliant), B-2 (borderline), B-3 (probably non-compliant):** provider button branding.
  Apple guidance checked. Google guidance checked. Meta guidance not checked.

**Corrections to earlier documents:**
- The earlier verification matrix marked Apple on Android as NOT APPLICABLE. The Apple button renders
  in the Android WebView, so the entry point exists. Corrected to PARTIALLY IMPLEMENTED.
- ADR-001 section 10 remains the Option C discussion. Section 13 onwards is new.

**Tests added:**
- `test/integration/social_entry_points_test.rb`: 6 tests covering the six web entry points (3 providers
  × 2 screens), POST and Turbo-bypass attributes, the email form and terms checkbox. One test is
  **skipped on purpose** (social sign-up terms gate) and tracks finding T-1.

**Test results:** `bin/rails test`: 680 runs, 0 failures, 0 errors, 1 skip (the intentional pending test).

**Not done (by instruction):** no implementation of the terms gate, logging filter, UX changes or
branding changes. These are proposals awaiting approval (REMEDIATION-PLAN.md, Phase 2 review items).

**Open decisions:** backfill option for existing accounts (ADR 14.8); Art. 9 health consent (T-4);
link-from-Settings (13); Apple relay handling (13); branding approval (16); logging fix approval (P-2).

## 2026-11-27: Phase 2A and 2B (approved scope)

Approval received for Phase 2A (in order: logging, policy, UX, Settings linking, health assessment,
branding) and Phase 2B (ticket design, server handover, activation integration, regression tests,
native plan). Apps not changed. No deployment. No production migration. No production data touched.

### D10: OAuth logging (2A.1)
- Filter list extended (`code`, `state`, `nonce`, `code_verifier`, `verifier`, `ticket`, `id_token`,
  `signed_request`, `assertion`, `client_assertion`, `jwt`). Tested with synthetic values.
- Failure log writes the origin path only.
- **Verified:** redirect log lines are filtered (`ticket=[FILTERED]`). Cross-host redirect errors are
  not (O-23).
- **Exposure:** production log level changed from `warn` to `info` in `d2da2e3` (2026-11-25). Request
  lines (with callback `code` and `state`) are emitted at info. Window: from that deploy until this
  fix is deployed. Local development log holds one historical callback line (2026-06-30). Not deleted.
  Retention and remediation: owner decision (O-12).
- Codes are single-use and short-lived; `state` is useless without the session. Residual risk is low
  but the logs are sensitive. Restrict access and set retention.

### D11: Policy acceptance (2A.2)
- Approved: no backfill; prompt existing users once; preserve genuine evidence; no IP; same rules for
  email and social sign-up; `Legal::Content` digests reused.
- Implemented: `policy_acceptances` (append-only, unique per user, policy and version, source checks).
- Email checkbox: now a valid acceptance moment. Recorded in the same transaction as account creation,
  so no second step. A stale form (version changed while open) is rejected.
- Gate: after authentication, before onboarding. Allow-list as in ADR section 19.2.
- Beta evidence: dry-run import linking the latest granted terms consent to the account. Not applied.
  Legal to confirm the wording equals version 1.0 (O-17).
- **Correction to a claim made during the work:** the beta consent wording is not the legal body text.
  Its digest is recorded as-is in the import and is not presented as the legal body digest.

### D12: Authentication UX (2A.3)
- Origin return: only `login` and `registration` (and `settings_link`) are honoured, so no open redirect.
- Cancellation (`access_denied`, `user_cancelled_authorize`) is silent. The Apple cancel code is unverified
  live.
- Submit guard on social and email forms.
- Phase 1 test updated: it had encoded the old behaviour (an error alert for cancellation).
- Spanish: production falls back to English (`i18n.fallbacks = true`). `es.yml` is a stub (O-22).

### D13: Connect provider from Settings (2A.4)
- Requires: signed in, authentication within 15 minutes, policy accepted, origin `settings_link`
  (held server-side).
- Matches on the provider identifier only. Email is never read. Apple private relay works. No merge.
- Never replaces a different identity silently. Refuses an identity held by another account.
- Unlink is **not offered**. The last-usable-method guard is therefore not implemented. If unlink is
  added later, it must refuse to remove the last usable method.
- Calendar tokens are untouched (tested).

### D14: Health-data consent (2A.5)
- Assessment only. The main findings:
  - H-1: withdrawal has no effect (critical). `ConsentCheck` is dead code.
  - H-3 and H-4: health-adjacent data leaves by email.
  - H-6: no age check for signed-in users.
- Legal review is required before enforcement. No historical consent is created.

### D15: Branding (2A.6)
- Apple: **my earlier finding was overstated.** Logo-only buttons are supported. The real defects
  are the 59×52 shape (rule: 1:1) and unverified artwork.
- Google: the standard G alone is permitted for an action button. Asset unverified.
- Facebook: non-compliant. No label, icon-only, and `#448AFF` (Google blue) instead of Facebook blue
  (`#1877F2`). The Meta page gives `5890FF` once and `#1877F2` in its value list. Verify before use.
- No design changes made (per approval).

### D16: Login ticket handover (2B)
- Design and tests in ADR-001 section 18. TTL 60 s. Single use (atomic). PKCE S256. Digest only.
  Confirmed accounts only. Session rotation. Policy gate on destination.
- Verified the redirect log filter before relying on it (the ticket is redacted in the redirect log).
- A probe with a cross-host redirect exposed the unfiltered URL in `OpenRedirectError`. This is a
  real logging path. Handover redirects are same-host. Documented as O-23.
- One test bug found and fixed: a bare request environment has no parameter filter. Tests now use
  `Rails.application.env_config`, as Rails does.

### D17: Schema investigation (separate, as requested)
- The dev database has columns that no migration in the repository creates:
  `reminders.messages`, `reminders.lead_days`, and `users.contraception_started_on`,
  `contraception_variant`, `contraception_duration_days`, `contraception_skip_break`.
- Searched git history: the columns appear only in commits `ed816d0` ("untracked files on main",
  2026-11-01) and `e677a1b` ("Localise app copy and mailers", 2026-11-01). Neither commit includes a
  migration. The HEAD code does not use the columns (only commented-out locale keys reference them).
- Conclusion: the dev DB was migrated from work that was never committed. Repository and running app are
  consistent. Risk: if that feature is merged later, its migration is missing. Owner to identify the source
  (O-18). No change made to the dev DB or the repository.

### Corrections made during Phase 2 work
- Earlier Apple finding overstated (D15).
- Earlier verification matrix marked Apple on Android as not applicable. Corrected in Phase 2 (kept).
- A Phase 1 test encoded cancellation as an error. Corrected (D12).
- Two early helper scripts wrote a temp file to the filesystem root, and an early schema merge kept
  stray dev columns. Both were caught and reverted before any commit.
- One migration merge dropped foreign keys; caught by reading the diff, then restored.

### Test results (final for this phase)
- `bin/rails test`: **793 runs, 0 failures, 0 errors, 0 skips.** (Baseline 680 runs, 1 intentional skip,
  now 0 skips.)
- RuboCop on all changed Ruby files: no offenses.
- `bin/rails policy:import_beta_acceptances` (dry run): 0 eligible on the local database.

### Not done (by instruction)
- No iOS or Android changes. No deployment. No production migration. No production logs deleted. No
  Calendar refactor. No health-consent enforcement (legal first). No design changes.

## 2026-11-27: Phase 2A/2B conditional acceptance and Phase 3 (approved scope)

Owner: Phase 2A/2B conditionally accepted; baseline 793 runs, 0 failures, 0 skips. Option B approved. Hotfix first.

### D18: Logging hotfix (isolated)
- Built in a **detached worktree** at `season-app.worktrees/hotfix-oauth-logging`, on `origin/main`
  (`2e414fc`). No branch, no commit, no push. Patch: `docs/social-auth/hotfix/0001-oauth-logging-hotfix.patch`.
- Scope: filters, failure-log origin sanitisation, unsafe-redirect logging (O-23), and the Apple `user` string.
  No migrations, no env changes, no unrelated code.
- Found while testing: the filter `/\Auser\z/` masked nested `user[...]` form params and broke an existing
  test. Replaced with a lambda that masks only a top-level **string** value.
- Found while testing: a bare `Rack::MockRequest` env has no parameter filter. Tests use `Rails.application.env_config`.
- Tests: 615 runs, 0 failures on the worktree (with the local `.env`). Without `.env`: 10 Google Calendar tests fail
  (environmental). Patch verified with `git apply --check` on a fresh `origin/main` checkout.

### D19: Incident scope (corrects earlier scope)
- Earlier assumption: exposure starts 2026-11-25. **Corrected:** the first OAuth commit (2026-04-06) ran with
  production log level `info`. The failure line with the full `origin` dates from 2026-05-27 at error level.
  See `INCIDENT-ASSESSMENT-OAUTH-LOGGING.md` section 2.
- No compromise is concluded. Log access, Render history and retention are open.

### D20: Handover amendment (P1)
- POST-only redemption. Transaction bound to the WebView. Ticket in a URL fragment via a bridge page. Per-action
  CSRF exemption replaced by the transaction marker and `Sec-Fetch-Site`. Forged POSTs do not burn tickets.
- Found while testing: a first draft put the verifier in the callback URL. Removed.
- Tests: `native_handoff_test` (20 runs, including 8 new security cases). ADR-001 section 20.

### D21: Option B screens (P2)
- One component (`app/views/shared/_social_auth_buttons.html.erb`) on Login and Sign Up. Stacked, 322×52, labels
  "Continue with Apple / Facebook / Google". Google G from Google's official bundle. Apple and Facebook logo files
  are **still the unverified icons** (blocker, not hidden).
- Two Phase 1 entry-point tests asserted the old `aria-label`s. Updated to the visible label (accessible name).
- Screenshots: desktop and mobile (login and sign up), policy page, wrong-password error. iOS and Android
  screenshots not produced (native not changed).
- Measurement: 322×52 buttons, no horizontal overflow at 390 and 1280 px.

### D22: Privacy mitigations (P4)
- Weekly feedback email suspended by default (`WEEKLY_FEEDBACK_EMAIL_ENABLED` must equal `true` to send). Responses are still saved.
- Predicted period dates removed from reminder email HTML and text. The mailer still assigns the variable (unused).
  Reversible by revert.

### D23: Spanish (P4)
- 55 critical authentication and policy keys translated in `es.yml` as **drafts**. Native-speaker review pending.
- Test added: every key exists in Spanish, with matching placeholders. This prevents a silent English fallback.
- Note: `es.yml` previously held only the Rails placeholder. Production has `i18n.fallbacks = true`.

### D24: Migrations (P4)
- Replaying the migration history from empty **fails** at `20260406073657` (pre-existing). Not fixed here.
- Authentication migrations verified from the committed schema: apply cleanly. Scratch DB dropped.
- `render-build.sh` runs `db:prepare` on every deploy, so pending migrations apply automatically at deploy. Recorded
  as a release control.

### D25: Apple (P3 recommendation)
- Verified: HIG logo-only rules; App Store Guideline 4.8 (social login requires an equivalent option).
- Not verified: `sub` compatibility across Services ID and App ID; native token audience. Open.
- Recommendation: Option B path, no separate Apple account creation. Native SIWA deferred.

### D26: Native (P3) not started
- iOS toolchain present (Xcode 26.3, iOS 26.3 simulators). Android: no SDK, cannot build here.
- The handover prerequisite is done. The native work is scoped in ADR-001 section 21.

### Test results (final, this phase)
- `bin/rails test` (main working tree, with `.env`): **813 runs, 2655 assertions, 0 failures, 0 errors, 0 skips.**
- RuboCop on all changed Ruby files: no offenses.
- Hotfix worktree: 615 runs, 0 failures (with `.env`).

### Not done (by instruction or by blocker)
- No deployment. No production migration. No production logs read, copied or deleted. No credential rotated.
- No commit or push. No iOS or Android code change. No health-consent enforcement. No Calendar refactor.

## 2026-11-28: Playwright authentication journeys

- Added `tests/social-auth/` (5 spec files, 37 scenarios) and `tests/support/test-user.js` (refuses any database except `season_e2e`).
- Five browser projects: Chromium desktop and mobile, WebKit desktop and mobile, Firefox desktop.
- Result: 175 passed, 10 skipped (WebKit-only known issues), 0 failed. Rails: 823 runs, 0 failures, 0 skips.
- Bugs the browser run found and fixed (each with a Rails regression test):
  1. Sign Up screen did not display failed social sign-in messages (`registrations/new.html.erb`).
  2. Terms and Privacy pages redirected a signed-in user to onboarding (`LegalController` now skips the onboarding gate).
- Known issue, WebKit only: Playwright WebKit never completes the Apple POST with the full response headers. Shortening the CSP or the bridge cookie makes it complete. Not verified in Safari or iOS. Open risk until a device run. Marked `test.fixme` (WebKit only); see PLAYWRIGHT-REPORT.md.
- Keyboard Tab order skipped on WebKit (Safari default). Manual check.
- Test fix: the submit-state test needed a readiness wait (Stimulus connects after `load`).
- Not verified: provider success responses, native devices, live provider consoles.
