# External Configuration Checklist (Social Auth)

Nothing in this list has been changed by the remediation work. Each item needs a human check
in the provider console or in Render. Values are never recorded in this repository.

Legend: **Repo** = verifiable from code. **Console** = must be checked by the owner.

## Google Cloud Console (OAuth client used by sign-in and Calendar)

| Check | Expected | Why it matters |
|---|---|---|
| OAuth client type | Web application | The server-side OmniAuth flow uses the web client. |
| Authorised redirect URI (sign-in) | `https://seasonv2.onrender.com/users/auth/google_oauth2/callback` | A mismatch fails with `redirect_uri_mismatch`. |
| Authorised redirect URI (Calendar) | `https://app.season.vision/settings/google_calendar_callback` | Calendar connect. Verify this URI on the OAuth client used by the deployed Rails service. |
| Localhost redirect (dev only) | `http://localhost:3000/users/auth/google_oauth2/callback` | Local testing. Remove from production client if not needed. |
| OAuth consent screen | Published or test users added. Scopes: `email`, `profile` (sign-in). Calendar scope separate. | Unpublished apps only allow listed test users. |
| Client ID / secret in Render | `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` set | Missing values fail at request time (not at boot). |

## Meta Developer Console (Facebook Login)

| Check | Expected | Why it matters |
|---|---|---|
| App mode | Live | Development mode only allows listed roles. |
| Valid OAuth redirect URI | `https://seasonv2.onrender.com/users/auth/facebook/callback` | Mismatch fails at the redirect. |
| Permissions | `public_profile`, `email` (email requires app review or role access) | Without `email` the account cannot be created. |
| App ID / secret in Render | `FACEBOOK_APP_ID`, `FACEBOOK_APP_SECRET` set | Confirm the app is the one intended. |
| Platforms (iOS / Android) | Only needed if the native SDK is adopted (ADR option C) | Not needed for the browser flow. |

Note: the code does **not** read a verified-email flag from Facebook. Facebook emails are
never used to link to an existing account (see `OauthSignInService`).

## Apple Developer Portal

| Check | Expected | Why it matters |
|---|---|---|
| Services ID | Identifier equal to `APPLE_CLIENT_ID` (current value is in `.env`, not recorded here) | The web flow uses the Services ID, not the App ID. |
| Services ID return URL | `https://seasonv2.onrender.com/users/auth/apple/callback` | Apple POSTs the callback here (`form_post`). |
| Domain verification | `seasonv2.onrender.com` verified for Sign in with Apple | Apple rejects unverified domains. |
| Key | Sign in with Apple key enabled. `APPLE_KEY_ID` matches the key. | Mismatch yields `invalid_client`. |
| Private key format in Render | `APPLE_PRIVATE_KEY` contains the full PEM with `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----`. Newlines may be real or escaped as `\n`. **No surrounding quotes.** | Quotes or flattened lines produce the logged `invalid curve name`. The app now normalises both, but keep the value clean. |
| Team ID | `APPLE_TEAM_ID` equals the Apple team | Used as JWT `iss`. |
| App ID (native only) | Bundle ID `com.onrender.seasonv2.rubynative` with Sign in with Apple capability | Needed only if the native flow (ADR option C) is adopted. |
| Email relay | Private relay addresses are accepted | Apple may send `@privaterelay.appleid.com`. |

Apple returns email and name only on the first authorisation. Repeat sign-ins must match
by `apple_uid` (implemented).

## Render (hosting and environment)

| Variable | Expected | Notes |
|---|---|---|
| `APP_HOST` | `seasonv2.onrender.com` | Host authorisation and callback URLs. |
| `OMNIAUTH_ALLOWED_HOSTS` | Comma-separated extra hosts only if needed | Default allows `seasonv2.onrender.com`, `localhost`, `127.0.0.1`. |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Set | See Google section. |
| `FACEBOOK_APP_ID`, `FACEBOOK_APP_SECRET` | Set | See Meta section. |
| `APPLE_CLIENT_ID`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` | Set | See Apple section. Check the production logs for `[OmniAuth Apple] APPLE_PRIVATE_KEY is set but could not be parsed` after deploy. |
| `ANDROID_APP_LINKS_SHA256` | Matches Play App Signing SHA-256 | Served by `/.well-known/assetlinks.json`. |
| `GOOGLE_PLAY_PACKAGE_NAME` | `com.onrender.seasonv2.rubynative` | Package in assetlinks. |
| Secret key base | Present in credentials or `SECRET_KEY_BASE` | Used by the Apple state bridge and sessions. Rotating it invalidates in-flight Apple sign-ins (10-minute window). |

Cookie settings in production: `Secure` is set (`session_store.rb`), HTTPS is enforced
(`production.rb`). The Apple bridge cookie is `Secure; SameSite=None` and scoped to
`/users/auth/apple`.

## Repo-level checks (no console access needed)

- `config/master.key` is not in the repo. Credentials cannot be decrypted locally.
- `.env` contains live values for the local environment. Do not copy them into docs or tickets.
- Migration `20261127120000` must not be deployed until `MIGRATION-SAFETY.md` is complete.

## Owner actions required

1. Confirm the Google redirect URIs and consent screen state.
2. Confirm the Meta app is Live and `email` is available.
3. Confirm the Apple Services ID return URL, domain verification and key.
4. Confirm the Render env values, especially `APPLE_PRIVATE_KEY` format (no quotes).
5. Run the read-only audit in `MIGRATION-SAFETY.md` against production before the migration.

## Phase 3 additions (2026-11-27)

| Owner action | Expected | Why |
|---|---|---|
| Deployed commit in Render | Confirm it is `origin/main` (`2e414fc`) or the commit the hotfix was built from | The hotfix applies cleanly to `2e414fc`. Confirm before deploying (`HOTFIX-OAUTH-LOGGING.md`). |
| `RAILS_LOG_LEVEL` in Render | Decide `info` (current pin) or `warn` | Controls request logging (incident C-3 and C-4). |
| `WEEKLY_FEEDBACK_EMAIL_ENABLED` | Leave unset (suspended) until legal approves | Privacy mitigation H-3. Set exactly `true` only after approval. |
| Apple Design Resources | Download the Sign in with Apple logo artwork and accept Apple's terms (you) | Official artwork for V-1. Not accepted on your behalf. |
| Google assets | Confirm `google-g-official.svg` provenance (taken from Google's official bundle) | Official G, Light theme, icon only. |
| Meta brand resource centre | Download the official "f" logo and confirm `#1877F2` | Facebook button (V-2). The page at `about.meta.com/brand/resources/facebook/` returned 404 from here. |
| Associated Domains (iOS) | `applinks:seasonv2.onrender.com` includes the path `/native/callback` in AASA | ASWebAuthenticationSession HTTPS callback. `app_links_controller.rb` must list the path. |
| Android App Links | Intent filter for `/native/callback` with `autoVerify`; `assetlinks.json` already served | Custom Tab return. |
| Apple Services ID | Return URL `…/users/auth/apple/callback`; key and team unchanged | Web Apple sign-in (Option B). |
| Google and Facebook consoles | Redirect URIs unchanged (no new callback is added on the provider side) | The handover is server-side and does not add provider redirects. |
| Render deploy migrations | Approve the migration window before deploy (`MIGRATION-SAFETY.md`) | `render-build.sh` runs `db:prepare` on every deploy. |
| Google test credentials in CI | Provide them, or make the Calendar tests hermetic | Without them, 10 Calendar tests fail (`HOTFIX-OAUTH-LOGGING.md` section 2). |
