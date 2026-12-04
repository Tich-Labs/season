# Hotfix: OAuth Log Redaction (Priority 0)

Status: **prepared, awaiting deployment approval.** Not committed, pushed or deployed.
Incident context: `INCIDENT-ASSESSMENT-OAUTH-LOGGING.md`.

## 1. Scope (isolated; excludes all unfinished work)

Patch: `docs/social-auth/hotfix/0001-oauth-logging-hotfix.patch` (183 lines, sha256 prefix `0f3031e8abd31079`).

| File | Change |
|---|---|
| `config/initializers/filter_parameter_logging.rb` | Filters `code`, `state`, `nonce`, `code_verifier`, `verifier`, `ticket`, `id_token`, `signed_request`, `assertion`, `client_assertion`, `jwt`. Masks the top-level Apple `user` string only (nested `user[...]` form params keep their existing filtering). |
| `app/controllers/users/omniauth_callbacks_controller.rb` | Failure log writes the `origin` **path only** (`safe_origin`). |
| `app/controllers/application_controller.rb` | `rescue_from ActionController::Redirecting::OpenRedirectError`. Logs the target **host only**, answers `500` with no body. Closes the O-23 gap. |
| `test/integration/oauth_log_hotfix_test.rb` | 8 regression tests (synthetic values). |

Excluded on purpose: all Phase 2 and Phase 3 work, every migration, every view, the policy gate,
the handover, the Settings linking, the Calendar code, and the log level (see section 6).

**No database migrations. No environment variables. No provider configuration.**

## 2. Base and verification before deployment

- Base: `origin/main` at `2e414fc`. The patch applies cleanly (`git apply --check`, verified on a fresh worktree).
- **Before deploying, confirm the deployed commit** in Render. If production is not `2e414fc`:
  ```bash
  git fetch origin
  git worktree add --detach /tmp/hotfix-check <DEPLOYED_SHA>
  cd /tmp/hotfix-check && git apply --check <path-to>/0001-oauth-logging-hotfix.patch
  ```
  If it does not apply cleanly, do not force it. Rebase the three hunks onto the deployed code and re-run the tests.
- Test results on `2e414fc`: **615 runs, 0 failures, 0 errors, 0 skips** with the local `.env` present.
  Without `.env`, 4 failures and 6 errors appear, all in Google Calendar `SettingsControllerTest`. This is
  environmental (the tests read Google credentials from the environment). It does not affect the hotfix.
  **Release process note:** CI must provide the Google test credentials, or these tests must be made hermetic.

## 3. Deployment steps (after approval)

1. Create the hotfix commit from a clean branch **based on the deployed SHA** (not on the remediation branch).
   Use only the patch above. Review the diff again before committing.
2. Run the suite on that branch: `bin/rails test` (with the environment that provides Google test values)
   and `bundle exec rubocop` on the three changed files.
3. Obtain approval, then push and deploy through the normal Render path. **Do not deploy the working tree.**
4. Watch the deploy. Confirm the service is healthy (`GET /up`).

## 4. Post-deploy verification

Run a sign-in attempt with an internal test account (no real user data) and inspect Render logs:

- New `Started GET "/users/auth/…/callback?code=[FILTERED]&state=[FILTERED]"` lines: values must read `[FILTERED]`.
- Failure lines: `origin=` shows a path only (no `?`).
- Apple test (if available): the `Parameters` line shows `"user"=>"[FILTERED]"`.
- Confirm the count of log lines matching a literal `code=` in callback URLs is zero for requests after the deploy time.
  (Run this search as a count only. Do not print matching lines.)

Record the deploy time. Anything logged before that time remains in the historical logs (see incident assessment).

## 5. Rollback

The hotfix only changes logging and error handling. Rolling back **re-exposes** the parameters.

- **Preferred:** roll back Render to the previous deploy only if the hotfix itself causes a failure. Then
  redeploy the hotfix once the cause is fixed.
- **If the failure is in the `rescue_from`:** revert `application_controller.rb` only. The filter changes can stay.
- **If the failure is in the failure-log change:** revert `omniauth_callbacks_controller.rb` only.
- Do not roll back the filter changes unless they break a feature. Each rollback must be approved and recorded in
  the decision log.

## 6. Log level (decision needed; not in this hotfix)

`RAILS_LOG_LEVEL` is pinned to `info` in `render.yaml`. Setting it to `warn` in the Render dashboard reduces request
logging across the whole application. That is a production environment change and needs approval (incident C-4).
It is not part of this patch.

## 7. Known limits of this hotfix

- It does not delete historical logs. Those need a retention decision (incident C-7).
- Other logging sinks (Sentry breadcrumbs, any log drains) need the checks in the incident assessment (C-6).
- It does not change how the Calendar flow logs. Review separately.
