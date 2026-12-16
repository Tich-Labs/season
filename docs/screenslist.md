---
layout: default
---

# Screens & Routes Mapping Table

This table maps coded screens to Figma design nodes. Use `docs/figma_nodes.md` as the source of truth. Routes below are the current `config/routes.rb` GET routes; non-screen endpoints (POST/PATCH, JSON config, webhooks, health checks) are omitted.

## Milestone Reference
| Milestone | Figma Screens | Status |
|-----------|---------------|--------|
| M1 | 43 | ✅ Built |
| M2 | 32 | ✅ Built |
| M3 | 64 | ✅ Built |
| M4 | 60 | ✅ Built |
| M5 | 60 | ✅ Built |
| M6 | 24 | ❌ Not built |
| M7 | 17 | ✅ Built |

## Styling Standard (Last updated: 2026-12-16)

**Approach**: Tailwind CSS with brand utility classes — no inline `style=""` attributes.

**Shared Partial Conventions**:
- `_section_header` — Section titles (color:#933a35, font-size:16px, font-weight:700)
- `_settings_nav_row` — Settings list rows with icon + label + chevron
- `_toggle_switch` — Accessible toggle (44×24, role=switch, aria-checked)
- `_phase_banner` — Phase-coloured header band
- `_content_container` — Standard max-width:430px container
- `_layout_vars` — CSS variables placeholder
- `_quick_actions` — Global plus FAB + quick-action modal (Stimulus: `quick-actions`). **Auto-hides when feedback modal or burger menu is open.**
- `_feedback_modal` — Global feedback / bug-report / support sheet (Stimulus: `feedback-modal`)

**Brand Colors**:
- Primary: #933a35
- Background: #FAF7F4
- Divider: #DDD0CB
- Field background: #EDE1D5
- Accent muted: #D18D83

**Shared Partial Library**:
| Partial | Purpose |
|---------|---------|
| `_section_header` | Section titles (16px, 700, #933a35) |
| `_settings_nav_row` | Settings list rows (icon + label + chevron) |
| `_settings_toggle_row` | Settings toggle rows |
| `_toggle_switch` | Accessible toggle (44×24, role=switch) |
| `_phase_banner` | Phase-coloured header band |
| `_content_container` | Standard max-width:430px container |
| `_layout_vars` | CSS variables placeholder |
| `_quick_actions` | Global plus FAB + quick-action modal (Track / Appointment). Auto-hides on modal/menu open. |
| `_feedback_modal` | Global feedback / bug-report / support sheet |

## Route Mapping

### Auth & Onboarding

| Route/Path | Controller#Action | Purpose/Screen Name | Figma Node | Status |
|-----------|-------------------|---------------------|------------|--------|
| /app | home#app | App landing | M1-1 | ✅ |
| /loader | home#loader | Auth-aware splash / loader | M1-2 | ✅ |
| /welcome | home#welcome | Splash / welcome | M1-3 | ✅ |
| /registration/new | registrations#new | Sign up | M1-4 | ✅ |
| /registration/check_email | registrations#check_email | Check-your-inbox (confirmation) | M1-4 | ✅ |
| /session/new | sessions#new | Log in | M1-5 | ✅ |
| /users/password/new | passwords#new | Password recovery | M1-6 | ✅ |
| /users/password/edit | passwords#edit | Password reset | M1-7 | ✅ |
| /password/done | passwords#done | Password done | M1-8 | ✅ |
| /password/error/already-reset | passwords#error_already_reset | Password error: already reset | M1-9 | ✅ |
| /password/error/link-expired | passwords#error_link_expired | Password error: link expired | M1-9 | ✅ |
| /password/error/inbox-full | passwords#error_inbox_full | Password error: inbox full | M1-10 | ✅ |
| /password/error/wrong-email | passwords#error_wrong_email | Password error: wrong email | M1-11 | ✅ |
| /password/error/contact | passwords#error_contact | Password error: contact | M1-12 | ✅ |
| /invite/:token | invites#show | Invite landing | M1-13 | ✅ |
| /onboarding/:id | onboarding#show | Onboarding steps 1–11 | M1-14 to M1-24 | ✅ |
| /onboarding/finish | onboarding#finish | Onboarding finish | M1-25 | ✅ |
| /welcome_tour | tester_tour#show | Beta tester welcome tour | M7 | ✅ |
| /terms | legal#show (terms) | Terms | M1-27 | ✅ |
| /privacy | legal#show (privacy) | Privacy | M1-28 | ✅ |
| /policy/accept | policy_acceptances#new | Policy acceptance gate (Terms + Privacy) | — | ✅ |

### Calendar & Daily

| Route/Path | Controller#Action | Purpose/Screen Name | Figma Node | Status |
|-----------|-------------------|---------------------|------------|--------|
| /calendar | calendar#index | Calendar monthly | M2-1 | ✅ |
| /calendar/weekly | calendar#weekly | Calendar weekly | M2-2 | ✅ |
| /calendar/appointments | calendar#appointments | Calendar appointments | M2-3 | ✅ |
| /calendar_events/new | calendar_events#new | Calendar event add | M2-4 | ✅ |
| /calendar_events/:id/edit | calendar_events#edit | Calendar event edit | M2-5 | ✅ |
| /daily/:date | daily_view#show | Daily view | M2-6 | ✅ |

### Tracking / Learn (M3)

| Route/Path | Controller#Action | Purpose/Screen Name | Figma Node | Status |
|-----------|-------------------|---------------------|------------|--------|
| /tracking | tracking#index | Self Analysis (donut wheel + cycle strip) | M3 | ✅ |
| /tracking/period | tracking#period | Period entry / edit | M3-6 | ✅ |
| /information | information#index | Phase education overview | M3-1 | ✅ |
| /information/:phase | information#show | Phase detail (×4 phases) | M3-2 to M3-5 | ✅ |
| /symptoms | symptoms#index | Symptom log (Mood / Physical / Mental) | M3 | ✅ |
| /symptoms/:id | symptoms#show | Symptom detail | M3 | ✅ |
| /symptoms/discharge | symptoms#discharge | Discharge guide | M3 | ✅ |
| /superpowers | superpowers#index | Superpower list | M3 | ✅ |
| /superpowers/:id | superpowers#show | Superpower detail | M3 | ✅ |
| /streaks | streaks#index | Streak display | M3 | ✅ |
| /forecast | forecast#index | Forecast | M4 | ✅ |

### Settings & Account

| Route/Path | Controller#Action | Purpose/Screen Name | Figma Node | Status |
|-----------|-------------------|---------------------|------------|--------|
| /settings/edit | settings#edit | Settings main | M4-1 | ✅ |
| /settings/profile | settings#profile | Settings profile | M4-2 | ✅ |
| /settings/subscriptions | settings#subscriptions | Settings subscriptions | M4-3 | ✅ |
| /settings/calendar | settings#calendar | Settings calendar (sync) | M4-4 | ✅ |
| /settings/notifications | settings#notifications | Settings notifications | M4-5 | ✅ |
| /settings/notification_morning | settings#notification_morning | Morning notification | M5-1 | ✅ |
| /settings/notification_period | settings#notification_period | Period notification | M5-2 | ✅ |
| /settings/notification_birth_control | settings#notification_birth_control | Birth control notification | M5-3 | ✅ |
| /settings/language | settings/language#show | Language selection | — | ✅ |
| /settings/pin | settings#pin | Set / manage PIN | — | ✅ |
| /unlock | pin#show | PIN unlock screen | — | ✅ |
| /settings/consent | settings#consent | GDPR consent (Art. 9) | — | ✅ |
| /account | account#show | Account management (export / delete) | — | ✅ |
| /account/export | account#export | Data export (Art. 20) | — | ✅ |
| /account/delete | account_deletion#new | Account deletion request (Art. 17) | — | ✅ |
| /account/delete/sent | account_deletion#sent | Deletion request sent | — | ✅ |
| /account/delete/confirm | account_deletion#confirm | Deletion confirmation (signed link) | — | ✅ |
| /notifications | notifications#index | In-app notifications | — | ✅ |
| /weekly_feedback | weekly_feedbacks#index | Weekly feedback | — | ✅ |
| /weekly_feedback/:week | weekly_feedbacks#show | Weekly feedback (by week) | — | ✅ |

### Beta & Native Handoff

| Route/Path | Controller#Action | Purpose/Screen Name | Figma Node | Status |
|-----------|-------------------|---------------------|------------|--------|
| /beta | beta_onboarding#consent | Beta tester consent | — | ✅ |
| /beta/register | beta_onboarding#register | Beta tester registration | — | ✅ |
| /beta/confirmed | beta_onboarding#confirmed | Beta confirmation | — | ✅ |
| /native/sign_in/:provider | native/sign_in#show | Native login handover (Google/Apple/Facebook) | — | ✅ |
| /native/callback | native/callback#show | Native OAuth callback | — | ✅ |
| /native/transaction | native/transaction#show | Native login transaction | — | ✅ |

### Admin (at /admin/*)

| Route/Path | Controller#Action | Purpose/Screen Name | Figma Node | Status |
|-----------|-------------------|---------------------|------------|--------|
| /admin | admin/users#index | Admin users list | M7-1 | ✅ |
| /admin/users/:id | admin/users#show | Admin user detail | M7-2 | ✅ |
| /admin/login | admin/sessions#new | Admin login | — | ✅ |
| /admin/inbox | admin/inbox#overview | Admin inbox (all messages) | M7-3 | ✅ |
| /admin/inbox/:id | admin/inbox#show | Admin inbox message | M7-3 | ✅ |
| /admin/inbox/archived | admin/inbox#archived | Admin inbox (archived) | M7-3 | ✅ |
| /admin/inbox/feedback | admin/inbox#feedback | Admin feedback | M7-4 | ✅ |
| /admin/inbox/bugs | admin/inbox#bugs | Admin bugs | M7-5 | ✅ |
| /admin/inbox/support | admin/inbox#support | Admin support | M7-6 | ✅ |
| /admin/inbox/export_csv | admin/inbox#export_csv | Admin inbox CSV export | M7-9 | ✅ |
| /admin/beta_testers | admin/beta_testers#index | Admin beta testers | M7-7 | ✅ |
| /admin/beta_testers/:id | admin/beta_testers#show | Admin beta tester detail | M7-7 | ✅ |
| /admin/beta_testers/export_csv | admin/beta_testers#export_csv | Admin beta testers CSV | M7-8 | ✅ |
| /admin/beta_tester_setting/edit | admin/beta_tester_settings#edit | Admin consent-link settings | — | ✅ |
| /admin/cycle_phase_contents | admin/cycle_phase_contents#index | Phase content CMS (index) | — | ✅ |
| /admin/cycle_phase_contents/new | admin/cycle_phase_contents#new | Phase content CMS (new) | — | ✅ |
| /admin/cycle_phase_contents/:id/edit | admin/cycle_phase_contents#edit | Phase content CMS (edit) | — | ✅ |
| /admin/cycle_day_contents | admin/cycle_day_contents#index | Cycle-day content CMS | — | ✅ |
| /admin/weekly_feedback_questions | admin/weekly_feedback_questions#index | Weekly feedback questions | — | ✅ |
| /admin/weekly_feedback_responses | admin/weekly_feedback_responses#index | Weekly feedback responses | — | ✅ |
| /admin/help | admin/pages#help | Admin help | — | ✅ |
| /admin/board | admin/board#index | Admin board | — | ✅ |
| /admin/m1_checklist | admin/m1_checklist#show | M1 checklist | — | ✅ |
| /admin/data_storage | admin/data_storage#index | Admin data storage | — | ✅ |

## Known Gaps

### M3: Tracking / Learn — ✅ Complete

Figma audit (2026-04-17) found 64 nodes reduce to ~8 unique screens. The remaining nodes are state variants, flow connectors, and labels. All screens built:

- `/information` + `/information/:phase` (×4 phases)
- `/tracking` — Self Analysis with donut wheel + cycle strip
- `/tracking/period` — Period entry / edit (calendar date picker)
- `/symptoms` — Accordion log with notes, temperature, weight
- `/symptoms/:id`, `/symptoms/discharge`
- `/superpowers`, `/superpowers/:id`
- `/streaks`

### M6: Gamification & Scoring Flames (24 screens)

**Status**: Not built (not in scope)

## How to use this table
1. Cross-reference routes with Figma nodes in `docs/figma_nodes.md`
2. For visual comparison, compare actual app screens against Figma designs
3. Update status column as screens are verified
