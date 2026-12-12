# Season

Women's health tracking app — Rails 8 + Hotwire + Hotwire Native (iOS and Android).

**Live**: [app.season.vision](https://app.season.vision) (`seasonv2.onrender.com` redirects)

## Stack

- **Backend**: Ruby 3.4, Rails 8, PostgreSQL
- **Frontend**: Tailwind CSS, Stimulus, Turbo
- **Mobile**: Hotwire Native iOS + Android
- **Hosting**: Render
- **Queue**: SolidQueue (in-process with Puma)

## Setup

```bash
bin/setup
bin/dev
```

Requires Ruby 3.4+, PostgreSQL, and the master key (`config/master.key`).

## Branching Workflow

| Branch | Purpose |
|--------|---------|
| `main` | Production; beta hotfixes have been pushed here directly |
| `dev` | Development branch for integrated feature work |

Preferred contribution flow:

```bash
git checkout dev
git checkout -b feature/your-feature
# ... make changes ...
git push -u origin feature/your-feature
# Open a PR from feature/your-feature → dev
# Then open a PR from dev → main
```

## Commands

```bash
bin/dev                                      # Start dev server
bin/rails test                               # Run full test suite
bundle exec rubocop --format simple           # Ruby lint
bundle exec erb_lint --lint-all --format compact  # ERB lint
npx standard app/javascript/controllers/     # JS lint
```

Run all checks before pushing. The pre-push hook currently runs Ruby lint.

## Native apps

Both apps are Hotwire Native wrappers around `https://app.season.vision`. Server-rendered Rails views are displayed inside native navigation stacks.

### Password reset deep links

Rails serves the association files used by iOS Universal Links and Android App Links:

- `/.well-known/apple-app-site-association`
- `/.well-known/assetlinks.json`

iOS declares `applinks:seasonv2.onrender.com` (legacy host) and Android declares a verified `VIEW` intent filter for `seasonv2.onrender.com` password reset paths. Password reset URLs open the native app when installed and fall back to the web app otherwise.

These endpoints must be deployed before rebuilding the native apps with the updated entitlements/intent filters.

### Android local testing

Point the Android wrapper at any base URL at build time:

```bash
bin/dev
cd android
./gradlew :app:installDebug -PwebBaseUrl=http://10.0.2.2:3000
```

- Emulator: use `10.0.2.2` for the Mac localhost.
- Physical device: use the Mac LAN IP, for example `http://192.168.1.42:3000`.
- Public tunnel: pass `-PwebBaseUrl=https://...`.

### Android release build

Release AABs use Play package `com.onrender.seasonv2.rubynative`. Create a gitignored `android/keystore.properties` with upload-key credentials, then:

```bash
cd android
./gradlew :app:bundleRelease -PciVersionCode=102 -PciVersionName=1.0.102
jarsigner -verify app/build/outputs/bundle/release/app-release.aab
```

The signed AAB is written to `android/app/build/outputs/bundle/release/app-release.aab`. GitHub Actions validates signing/Play secrets before uploading to the configured track.

## Calendar sync

- **Google Calendar**: OAuth connect from Settings → Calendar. Production uses the HTTPS callback below (must be in Google Cloud “Authorized redirect URIs”).
- **Apple Calendar (iCloud)**: CalDAV using an Apple ID + app-specific password (no OAuth). Connect verifies credentials, then import-only mode imports events immediately on connect; “Sync now” imports again (and can backfill Season events when two-way is enabled).

```text
https://app.season.vision/settings/google_calendar_callback
```

For local OAuth testing, set this in gitignored `.env` (same registered HTTPS callback for native/iOS OAuth):

```text
GOOGLE_CALENDAR_REDIRECT_URI=https://app.season.vision/settings/google_calendar_callback
```

Restart Rails after changing `.env`.

### Calendar support and QA

- **Import only** pulls new events into Season on connection and on **Sync now**. Google reads the primary calendar. Apple reads calendars discovered through iCloud CalDAV. Use a sample event within three months of today to test import. In Import only mode, imported appointments are read-only in Season.
- **Two-way sync** also exports Season appointments and propagates Season-side edits and deletions to their provider copies. Provider-side edits and deletions do not refresh previously imported events.
- **Disconnect** hides provider imports in Season. Google attempts to delete the Google copies created by Season before revoking its tokens. Apple clears the saved connection and leaves exported copies in iCloud.
- Test in the web app with a dedicated provider account. Connect in Import only, confirm a sample provider event appears, create a Season appointment, and verify it stays in Season. Run **Sync now**, check the visibility toggle, and disconnect. For Apple, a successful production connection still needs verification.
- If the Connect sheet fails to open, inspect the browser console and Network tab. If the Apple form submits and fails, filter Render logs for `[IcloudCalendar] connection failed during` and match the attempt timestamp.

## Docs

- `AGENTS.md` — critical defaults, gotchas, iOS best practices
- `docs/` — Figma notes, iOS integration, and audit notes
- `ios/SeasonApp/` — Xcode project for the iOS Hotwire Native app
- `android/` — Gradle project for the Android Hotwire Native app
