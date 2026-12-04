# Provider Button Branding Review (2A.6)

Status: **review only. No design or markup has been changed.** Visual changes need approval
before implementation (owner instruction). The three-button arrangement is retained unless a
confirmed requirement justifies a change.

Date: 2026-11-27. Supersedes ADR-001 section 16 where the two differ. The Apple finding there
was overstated and is corrected below.

## 1. Sources (official, retrieved this session)

- **Apple:** Human Interface Guidelines, *Sign in with Apple*, Markdown source at
  `developer.apple.com/design/human-interface-guidelines/sign-in-with-apple.md`.
- **Google:** *Sign in with Google* Branding Guidelines, `developers.google.com/identity/branding-guidelines`
  (last updated 2026-07-07).
- **Meta:** *User Experience Design*, Facebook Login, `developers.facebook.com/docs/facebook-login/userexperience`.

## 2. Corrected Apple finding

**Logo-only buttons are supported by Apple.** The HIG has a section, *Custom logo-only buttons*,
that allows them with these rules:

| Rule (Apple HIG) | Current implementation | Status |
|---|---|---|
| Logo artwork from Apple Design Resources only | `app/assets/images/apple-logo.png`, 35×35 RGBA. Provenance **not verified**. | **Unverified** |
| "A logo-only Sign in with Apple button always has a **1:1 aspect ratio**" | Button is **59×52** | **Non-compliant** |
| Don't add horizontal padding to a logo-only image | Image is 35 px inside a 59×52 button, so padding is added around it | **Non-compliant** (follows from the aspect ratio) |
| Use a mask for shape (circle or rounded rectangle) | Rounded rectangle (`rounded-lg`) | Compliant |
| Black style on a light background | Black `bg-black` on white | Compliant |
| Never crop the artwork or use the logo by itself | Logo is not cropped | Compliant |
| Minimum size 44×44 pt for PNG artwork | Button 59×52 px | Check units (CSS px ≠ pt) |

**Correction:** the earlier statement that logo-only buttons are "likely non-compliant" was
wrong. The real defects are the **non-square button** and the **unverified artwork**.

**Proposed change (needs approval):** make the Apple button 1:1 (for example 52×52, matching the
button height), use the official logo-only artwork at the correct size, and keep black. The
visual change is small: 7 px narrower, same colour, same position in the row.

## 3. Google

| Rule (Google) | Current | Status |
|---|---|---|
| Standard colour "G" on white | `google.png` 34×34 on white with a light border. Asset **not verified** as the official standard-colour G. | **Unverified** |
| "Use the Google G by itself for action button if needed" | Icon-only, no label | **Permitted** |
| Recommended text "Sign in with Google", "Sign up with Google" or "Continue with Google" | No visible text. Accessible name is set. | Recommended, **not required** for the icon-only form |
| Do not create your own icon, or use an outdated G | Unknown | **Verify** the asset |
| Button at least as prominent as other providers | Equal size (59×52) | Compliant |

**Proposed change (optional, needs approval):** replace `google.png` with the official
pre-approved G from Google's brand assets if the existing file is not that asset. No layout change.

## 4. Facebook (Meta)

| Rule (Meta) | Current | Status |
|---|---|---|
| Use the approved "f" logo from the Facebook brand resource centre; do not modify it | `facebook.png` 45×45. Provenance **not verified**. | **Unverified** |
| **Label inside the button**: "Continue with Facebook" or "Login with Facebook" | **No label.** Icon-only. | **Non-compliant** |
| "DON'T use the 'f' logo on a button without an appropriate call to action" | Icon-only | **Non-compliant** |
| Colour: Facebook blue `#1877F2` (documented "FACEBOOK BLUE COLOR VALUES"), or white with blue text, or black, or white with black text | `bg-google-blue` = `#448AFF` (**Google's** blue token) | **Non-compliant** (wrong colour) |
| Note: the same page's prose gives `5890FF` once, and `#1877F2` in its colour-values list | — | **Verify** the value against the Meta brand resource centre before implementing |

**Proposed change (needs approval; the wording must follow Meta's approved button):**
use `#1877F2` with the approved "f" logo and the label "Continue with Facebook" (or "Login with
Facebook" to match the screen wording). This is a visible change to the Facebook button and
needs design approval. The three-button row stays; the Facebook button becomes wider than
59 px to fit the label. This is the one change that the approval rule covers: a confirmed
requirement (label inside the button) justifies it.

## 5. Accessibility, loading and disabled states

| Item | Status | Change |
|---|---|---|
| Accessible names on all three buttons | Present (`aria-label`) | None |
| Native `<button>` elements | Yes | None |
| Tap target | 59×52 px (above 44 px) | None |
| Loading state | **Added in 2A.3:** the submit guard sets `aria-busy` on the form and disables its controls on submit | Done |
| Disabled state after submit | **Added in 2A.3** | Done |
| Visible focus indicator | Not reviewed in this session | Review in Phase 3 |
| Visible text for icon-only buttons | None. The accessible name matches the screen wording. | Consider a visible label for Facebook (see section 4) |

## 6. Summary of proposed visual changes (approval required)

| ID | Provider | Change | Scope | Required by |
|---|---|---|---|---|
| V-1 | Apple | Square 1:1 button, official logo-only artwork | Small, 7 px narrower | Apple HIG |
| V-2 | Facebook | `#1877F2`, approved "f" logo, label "Continue with Facebook" | Medium, wider button | Meta guidelines |
| V-3 | Google | Official G asset (only if the current file is not the official asset) | None | Google guidelines |

Nothing has been changed. Provide approval per item, after the provider assets are verified
against the official brand resource downloads.

## 7. Verification still required

- Apple: confirm `apple-logo.png` against the official logo-only artwork from Apple Design Resources.
- Google: confirm `google.png` against the official pre-approved assets.
- Facebook: confirm the "f" logo and the blue value against the Meta brand resource centre,
  and resolve the `5890FF` / `#1877F2` discrepancy.
- Test all three buttons on iOS and Android WebViews (Phase 4 matrix).
