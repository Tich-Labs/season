# Incident Assessment: OAuth Parameters in Production Logs

Status: **open. Evidence gathering incomplete.** Owner actions are listed in section 9.
Prepared 2026-11-27 from repository history. No production system, log store, Render
dashboard or provider console was accessed. Sensitive values are not reproduced here.

## 1. Summary

Production request and error logging can contain OAuth values that should never be logged:
the authorisation `code` and `state` from callback URLs, and, in one error path, the full
`origin` (which can include a query string). The Apple callback body also carries the
person's name and email on first authorisation. These fields were not filtered.

The exposure is **longer than first assumed**. The request log level was raised to `info` at
the first OAuth commit, then lowered, then raised again. The 2026-11-25 change is only the most
recent of these. Repository evidence cannot show what production actually ran, because the
effective level may come from a Render environment variable that is not in the repository.

No evidence of unauthorised access was found in the repository. Log access and log export
have not been reviewed (section 6). This assessment does **not** conclude that any account was
compromised.

## 2. Timeline (from git history)

| Date (+0300) | Commit | Change | Effect on request logs |
|---|---|---|---|
| 2025-02-03 | `5e9cdd0` | Initial commit sets `RAILS_LOG_LEVEL` default for production | Default level set |
| 2026-04-06 | `3243ee3` | First OAuth (social login) commit. Production default at this commit: **`info`** | Request lines (with callback query strings) emitted at info |
| 2026-05-27 | `eef92aa` | OmniAuth failure line added: logs `error`, `error_type` and **full `origin`** at **error** level | Emitted at every level, including `warn` |
| 2026-08-15 | `1de69a7` | Production default changed `info` → **`warn`** | Request lines suppressed. Failure line still emitted. |
| 2026-11-25 23:40 | `d2da2e3` | "Enable request logs in production": default `warn` → **`info`**, and `render.yaml` sets `RAILS_LOG_LEVEL=info` | Request lines emitted again |
| 2026-11-27 | (this work) | Hotfix prepared, not deployed | Stops the exposure once deployed |

Notes:
- The `ba11351` commit (2026-04-25) also shows a level change (`debug` → `info`). Its ordering
  relative to `3243ee3` on merged branches is inconsistent in git's history view. Treat the level
  as **`info` or higher-verbosity from at least 2026-04-06**, and confirm with Render's deploy history.
- Before `render.yaml` pinned `RAILS_LOG_LEVEL`, the dashboard value (not in the repository) could
  have overridden the code default. **Unverified.**

## 3. Exposure windows (conditional on the code defaults applying)

| Window | Level | Parameters that could be logged |
|---|---|---|
| A: 2026-04-06 → 2026-08-15 | info | Callback `code` and `state` (request lines); Apple POST body `code`, `state`, `user` (name and email on first sign-in). `id_token` was already filtered by the `token` rule. |
| B: 2026-08-15 → 2026-11-25 | warn | No request lines. **Error-level failure lines** (from 2026-05-27) could contain `origin` with a query string, and provider error text. |
| C: 2026-11-25 → hotfix deployed | info (pinned) | As window A. |

Window B is included because error-level lines are written at `warn` level.

## 4. Parameters affected

| Parameter | Where | Sensitivity | Filtered before the hotfix? |
|---|---|---|---|
| `code` (authorisation code) | Callback query string and Apple POST body | High (short-lived credential) | **No** |
| `state` | Callback query string and Apple POST body | Medium (binds one sign-in attempt to a session) | **No** |
| `user` (Apple first sign-in JSON: name and email) | Apple POST body, first authorisation only | **Personal data** | **No** |
| `id_token` | Apple POST body | High | Yes (`token` rule) |
| Access and refresh tokens | Calendar code | High | Yes (`token` rule) |
| Client secrets | Configuration only | High | Yes (`secret` rule); not present in requests |
| `origin` (full referrer or origin) | Failure log line | Low to medium | **No** |
| Provider error text | Failure log line | Low | Not filtered; contains no credentials in the observed providers |

## 5. Environments, systems and third parties

- **Environments:** `render.yaml` defines one web service (`season`) and one database (`season-db`).
  Staging is not defined in the repository. Local development logs contain one historical
  callback line from 2026-06-30 (`log/development.log`). Local logs are git-ignored and stay on the developer's machine.
- **Logging systems:** Rails writes to stdout (`config.logger = …$stdout`), so Render's log stream
  is the primary store. Retention and log export are **configured in Render, not the repository**.
- **Sentry:** `before_send` clears request data, cookies, headers, query string and user email.
  Breadcrumbs (`active_support_logger`, `http_logger`) are **not** scrubbed by that hook. Whether breadcrumbs
  captured log lines needs checking in the Sentry project.
- **Log drains:** none configured in the repository. Check the Render dashboard.
- **Third-party export:** **no evidence in the repository.** Owner to confirm in Render and Sentry.

## 6. Log access (to be reviewed)

Not verifiable from the repository. Owner to check, and restrict to the minimum needed:
- Render team members with log access (dashboard and API keys).
- Sentry project members and integrations.
- Any log drain or archive destinations.
- Developer machines with copies of production logs (none are known).

## 7. Evidence of unauthorised access

**None found in the repository.** Not yet checked: Render access history, Sentry access history,
and any log-export history. Request logs also cannot show whether a logged `code` was redeemed by
anyone other than the legitimate user.

## 8. Credential expiry and replay protections

- **Authorisation codes** are single-use and short-lived. Their exact lifetime is set by each provider
  (Google, Facebook, Apple) and should be confirmed against current provider documentation.
  A code already redeemed by the application can no longer be used. Codes from the exposure window
  have almost certainly expired.
- **Code exchange** needs the client credentials. Google and Facebook need the client secret.
  Apple needs a signed client-secret JWT built from the private key. A logged code alone should not
  be redeemable by a third party, provided those secrets were not exposed. **No evidence that they were.**
- **`state`** binds one sign-in attempt to one session cookie. It is not a credential on its own.
- **Apple `user` data** is personal data, not a credential. It is the main privacy concern.
- **Not verified:** whether the provider consoles enforce any additional restrictions on the redirect URI.

Conclusion: the realistic risk from logged codes and state is low, because of single use, short life,
and the need for client credentials. The privacy risk from Apple first-sign-in name and email is
more significant, and it is the main concern for the privacy assessment.

## 9. Containment and remediation

| # | Action | Status | Owner |
|---|---|---|---|
| C-1 | Hotfix: filter `code`, `state`, `nonce`, `id_token`, `signed_request`, `assertion`, `client_assertion`, `jwt`, `code_verifier`, `verifier`, `ticket`, Apple `user` (string); sanitise the failure `origin`; sanitise unsafe-redirect logs. | **Prepared, not deployed** (`docs/social-auth/hotfix/`) | Approval to deploy |
| C-2 | Confirm the deployed commit in Render (`season`) against `origin/main` (`2e414fc`). The hotfix applies to `2e414fc`. Apply to the deployed commit if different. | Open | Owner |
| C-3 | Check `RAILS_LOG_LEVEL` in the Render dashboard, and its history. | Open | Owner |
| C-4 | Decide whether to set `RAILS_LOG_LEVEL=warn` (reduces request logging broadly). This is a Render environment change and needs approval. | Open | Owner |
| C-5 | Restrict log access (section 6) to the minimum. | Open | Owner |
| C-6 | Check Sentry breadcrumbs for log lines containing callback query strings. | Open | Owner |
| C-7 | Review Render log retention. Do **not** delete historical logs without approval. Consider a retention policy with approval. | Open | Owner and legal |
| C-8 | Rotate provider client secrets **only if** the evidence in sections 6 and 7 shows broad access. Not recommended on current evidence. | Deferred | Owner |

## 10. Privacy incident assessment

This is for legal review. It is not a legal conclusion.

- **Personal data involved:** Apple first-sign-in name and email (for affected users only, and only if
  the request path was in an exposed window). Authorisation codes and state are not personal data by themselves, but they
  are security-relevant.
- **Recipients:** logs are accessible to people with Render and Sentry access. Third-party export is unknown.
- **Awareness date:** 2026-11-27 (this assessment). Under GDPR Art. 33, the 72-hour period runs from when the controller became
  aware of a breach likely to result in a risk to individuals. **Legal should decide urgently whether this is a
  notifiable personal data breach.** Record the decision in the internal breach register (Art. 33(5)) whatever it is.
- **Affected people:** Apple users with a first authorisation during the exposure windows. The count is unknown
  and needs a Render log query (owner action, counts only, no values).
- **Mitigation already in place once the hotfix is deployed:** stops further logging.

## 11. Information needed to close this assessment

1. Render deploy history for `season` since 2026-04-01 (commit SHAs and times).
2. The `RAILS_LOG_LEVEL` value recorded in the Render dashboard and its change history.
3. Render log retention period and access list.
4. Sentry breadcrumb settings and any log export.
5. Count of Apple first-authorisation callbacks in the window (counts only).
6. Legal decision on notifiability (section 10).

## 12. Not done

- No production logs were read, copied or deleted.
- No provider console was accessed.
- No credential was rotated.
- The hotfix is not deployed.
