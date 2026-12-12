# Season iOS App

Native iOS wrapper using **Hotwire Native** (`hotwire-native-ios` via SPM).

## Architecture

| File | Purpose |
|------|---------|
| `SeasonApp.xcodeproj` | Xcode project — uses `PBXFileSystemSynchronizedRootGroup` (Xcode 16+ auto-syncs source files) |
| `SeasonApp/AppDelegate.swift` | Path config loading, bridge component registration, push notification callbacks |
| `SeasonApp/SceneDelegate.swift` | `HotwireTabBarController` as root VC, notification router, `NavigatorDelegate` |
| `SeasonApp/Tabs.swift` | Calendar / Tracking / Settings tab definitions (tabs from launch) |
| `SeasonApp/Components/` | Bridge components: ButtonComponent, NotificationTokenComponent, NativeAuthTokenComponent |
| `SeasonApp/Models/` | NotificationRouter, NotificationToken, KeychainHelper |
| `SeasonApp/ViewModels/` | NotificationTokenViewModel |
| `SeasonApp/SeasonApp.entitlements` | Push notification capability (aps-environment) |
| `Info.plist` | Bundle ID, scene manifest, ATS, push background mode |
| `SeasonApp/PrivacyInfo.xcprivacy` | App Store compliance |
| `SeasonApp/LaunchScreen.storyboard` | Branded splash |
| `SeasonApp/Assets.xcassets/AppIcon.appiconset/` | All icon sizes |
| `ExportOptions.plist` | App Store Connect signing config |
| `Fastlane/Fastfile` | Build + TestFlight upload lane |

## Key Design Decisions

- **`HotwireTabBarController` from launch** — no pre-auth navigator or `switchToTabs()`. All 3 tabs (Calendar, Tracking, Settings) are available immediately. Unauthenticated users see login within the tabs.
- **Auth via cookies + Keychain** — session cookie handles WKWebView auth automatically. Token bridge (`NativeAuthTokenComponent`) stores `native_auth_token` in Keychain for cold-restart persistence.
- **Push notifications** — `NotificationTokenComponent` bridge requests permission on the page it appears. `NotificationRouter` handles notification taps and routes to the correct screen.
- **Path config from server only** — rules served at `/configurations/ios_v1.json`. Settings/Account open as modals.
- **No XcodeGen** — `.xcodeproj` is committed directly (macOS 12 host cannot compile XcodeGen). Project uses Xcode 16+'s `PBXFileSystemSynchronizedRootGroup` which auto-discovers files — adding new Swift files just requires placing them in the `SeasonApp/` directory and re-running SPM resolution.

## Development

Open `SeasonApp.xcodeproj` in Xcode, let Swift Package Manager resolve Hotwire Native, then run the SeasonApp scheme on a simulator.

`SeasonApp/Tabs.swift` sets the base URL. Debug currently points to a development tunnel. For local development, start Rails and set the Debug URL to `http://localhost:3000` in your local checkout. Release builds use `https://app.season.vision`.

## TestFlight

Run **iOS Build** from `main` in GitHub Actions. The workflow checks the iOS 27 SDK, assigns a build number, and publishes a signed IPA artifact. Download and unzip the artifact, then upload the IPA in Transporter. See the [store deployment runbook](../docs/STORE-DEPLOYMENT.md#ios-testflight) for signing and verification.

## Server Bridge Components

| Component | Server Attribute | Purpose |
|-----------|-----------------|---------|
| `button` | `data-bridge--button` | Native UIBarButtonItem |
| `notification-token` | `data-bridge--notification-token` | Push notification permission + registration |
| `native-sign-in` | `data-bridge--native-sign-in` | Starts native social sign-in and hands the session back to Rails |

---

**Status:** Hotwire Native with 3-tab bar, push notifications, and native social sign-in. CI-ready for TestFlight.
