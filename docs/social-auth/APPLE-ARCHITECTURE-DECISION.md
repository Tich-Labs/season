# Apple Authentication: Architecture Decision (Priority 3)

Status: **recommendation for review.** Native Apple-specific backend work is **not** started.

## 1. What was verified (official sources, retrieved 2026-11-27)

| Topic | Source | Finding |
|---|---|---|
| Logo-only buttons | HIG, *Sign in with Apple*, "Custom logo-only buttons" | Supported. Must use Apple Design Resources artwork, a 1:1 aspect ratio, and a mask for shape. Never crop the artwork or use the logo as a button. |
| Titles | HIG, "Using the system-provided buttons" and custom button section | Only *Sign in with Apple*, *Sign up with Apple* or *Continue with Apple* for text buttons. The system buttons localise the title automatically. |
| Private relay | HIG, *Collecting data* | Do not ask for a personal email when the user supplied a relay address. Use other identifying values. |
| App Store Guideline 4.8 | App Review Guidelines, section 4.8 | An app using a third-party or social login (Google, Facebook) as the primary account must also offer an equivalent option that: limits data collection to name and email; lets the user keep email private; and does not use app interactions for advertising without consent. |

## 2. What was not verified (open)

- Whether Apple's `sub` identifier for one person is the same across a Services ID (web) and an App ID (native) under the same team.
- The token audience for native Sign in with Apple (expected to be the bundle ID, not the Services ID). Verify against Apple's Authentication Services documentation before any native backend change.
- Whether App Review accepts the web-rendered Apple option in the iOS app as the Guideline 4.8 equivalent. Ask App Review or confirm in the App Review notes.

## 3. Options

| Option | Description | Assessment |
|---|---|---|
| A. Web flow only (current) | Apple web sign-in through OmniAuth, Services ID, form_post callback, bridge cookie | Works with the existing identity model. Needs the bridge cookie. Safari and WKWebView behaviour not yet verified on a device. |
| B. Web flow inside the system-browser handover | Apple sign-in via ASWebAuthenticationSession, then the POST ticket handover | Uses the approved handover. No native Apple code. Preserves existing accounts because identity still resolves by `apple_uid`. **Recommended first.** |
| C. Native Sign in with Apple (`ASAuthorizationController`) | Native token, verified on the backend with the bundle-ID audience | Best native UX. Needs a new backend verification path, a second audience, and the sub-compatibility answer (section 2). Adds a second route to the same identity. **Deferred** until section 2 is verified. |

## 4. Recommendation

1. Keep **Option B** as the Apple path for iOS and Android: the same backend, the same identity
   policy, and the same handover.
2. Do not add a separate Apple account-creation path. Every new Apple sign-in goes through
   `OauthSignInService`, which resolves by `apple_uid` first, then by verified email.
3. Revisit **Option C** after the sub-compatibility question is verified. If it is needed, it is a
   new verifier that feeds the same `OauthSignInService`, so it cannot create duplicate accounts.

## 5. Account behaviour (required, and tested)

| Case | Behaviour | Test |
|---|---|---|
| New user, first authorisation with name and email | Account created. Apple email is verified (`email_verified`), so linking is allowed later. | `oauth_sign_in_service_test` (Apple unverified creates an unconfirmed account) |
| Returning user, email absent (only sent on first authorisation) | Signed in by `apple_uid`. | `oauth_sign_in_service_test` ("Apple repeat sign-in without an email") |
| Relay address | Used as the account email. Never used to merge or to link. Linking from Settings uses `apple_uid` only. | `provider_link_service_test` (relay); `provider_link_test` |
| Existing email/password user, Apple verified email | Linked by `apple_uid`. Password unchanged. | `oauth_sign_in_service_test` |
| Apple with an unverified email | Refused for linking, and never auto-linked. | `oauth_sign_in_service_test` |

## 6. Release requirements

- The Apple button must follow the HIG rules in section 1 (1:1 logo-only, or the approved title). **Currently
  not met**: the button is 59×52 and the logo artwork is unverified. See `BRANDING-REVIEW.md` (V-1). The approved
  Option B button uses a text label, which satisfies the title rule once the official artwork is in place.
- Apple must stay available on every platform that offers Google or Facebook (Guideline 4.8).
- The Apple Services ID return URL must match `…/users/auth/apple/callback` (external checklist).

## 7. Blockers

- Apple logo artwork: needs the owner to download it from Apple Design Resources and accept Apple's terms. **Not done by this work.**
- Sub-compatibility and token audience: verification in Apple's documentation (section 2).
- Safari and WKWebView behaviour of the bridge cookie: device test.
