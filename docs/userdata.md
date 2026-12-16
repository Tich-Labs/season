---
layout: default
---

# Season — User Data Map & Privacy Architecture

**Last updated:** 16 December 2026 (calendar/iCloud credential fields, consent ledger, and device/auth tables — see Implementation Log)
**Audience:** Engineering, Product, Legal

---

## Principle

Season users are identified by **name and email for one purpose only: account access and recovery.**

Every piece of health data, behavioural data, and content interaction is stored and queried by **user_id alone** — never by name or email. The goal is that a data exposure of the health database reveals nothing that identifies a real person.

This is not an aspiration — it is the documented architecture target and the standard against which every future schema change, export, and integration must be assessed.

---

## Data Classification

Four tiers. Handling rules differ per tier.

| Tier | Label | Definition | Examples |
|------|-------|-----------|---------|
| 1 | **Identity** | Directly identifies the user | `email`, `name` |
| 2 | **Health (Special Category)** | GDPR Article 9 — highest protection | cycle data, contraception, symptoms, sexual activity, weight, temperature |
| 3 | **Behavioural** | Usage patterns, content read | phase content viewed, streaks, calendar events |
| 4 | **System** | Infrastructure/auth only | encrypted password, tokens, OAuth UIDs, timestamps |

---

## Full Data Inventory

### Table: `users` (Identity + Auth + Health + Calendar credentials — current state)

| Column(s) | Tier | Purpose | Privacy note |
|-----------|------|---------|-------------|
| `id` | System | Internal PK | Never exposed externally |
| `public_id` | System | External UUID reference | Opaque; safe for exports/Sentry (see below) |
| `email` | **Identity** | Login, account recovery | Tier 1 — guard in all exports/admin |
| `name` | **Identity** | Personalisation | Tier 1 — guard in all exports/admin |
| `avatar_url`, `avatar_preset` | Identity | Profile image | Guard in exports |
| `encrypted_password` | System | Auth | Never readable |
| `pin_digest` | System | App PIN (hashed) | Never readable |
| `google_uid`, `facebook_uid`, `apple_uid` | System | OAuth identifiers | Never expose |
| `google_access_token`, `google_refresh_token`, `google_token_expires_at`, `google_calendar_email` | System | Google Calendar OAuth credentials | Treat as credentials — never log |
| `icloud_email`, `icloud_app_password` | System | iCloud CalDAV credentials (app-specific password) | Sensitive — third-party password stored; never log |
| `calendar_sync_level`, `icloud_calendar_sync_level` | Behavioural | Sync direction (`off`/`one_way`/`two_way`) | Low sensitivity |
| `show_appointments`, `show_google_appointments`, `show_icloud_appointments`, `show_moonphases`, `show_cycledays`, `show_week_numbers`, `show_forecast`, `show_prediction`, `show_phases`, `show_superpowers`, `show_tracked_days`, `hide_past_events`, `week_start_day` | Behavioural | Calendar/display preferences | Low sensitivity |
| `notification_preferences` | Behavioural | Push/reminder prefs (JSON) | Low sensitivity |
| `birthday` | **Health** | Age-based cycle insight | Should move to health profile (see below) |
| `last_period_start`, `last_period_end` | **Health** | Cycle calculation | Should move to health profile |
| `cycle_length`, `period_length` | **Health** | Cycle calculation/display | Should move to health profile |
| `has_regular_cycle`, `uses_hormonal_birth_control`, `contraception_type` | **Health** | Birth control context | Should move to health profile |
| `cycle_stage_reminder`, `birth_control_reminder` | **Health** | Reminder flags | Should move to health profile |
| `food_preference` | **Health** | Nutrition tips — filtered via `CyclePhaseContent.for(dietary_preference:)` and mailer | Should move to health profile |
| `life_stage` | **Health** | App context | Should move to health profile |
| `language` | Behavioural | i18n preference | Low sensitivity |
| `onboarding_completed`, `tester_tour_seen_at` | Behavioural | Progress flags | Low sensitivity |
| `plan` | System | Subscription tier | Low sensitivity |
| `admin`, `secret_tester` | System | Access control flags | Never expose |
| `invite_token`, `invite_token_expires_at`, `invite_accepted_at` | System | Invite flow | Rotate after use |
| `email_bounce_type`, `email_bounced_at` | System | Email delivery status | Low sensitivity |
| Devise tokens (`reset_password_token`, `confirmation_token`, `remember_created_at`, …) | System | Auth | Expire, never log |

> **Current problem:** Tier 1 (Identity) and Tier 2 (Health) columns are co-located in the `users` table. A single table breach exposes both. See Target Architecture below.

---

### Table: `symptom_logs` — Health (Special Category)

| Column | Tier | Notes |
|--------|------|-------|
| `user_id` | System | FK only — no PII |
| `date` | Health | Date of log |
| `mood` | **Health** | Integer score |
| `energy` | **Health** | Integer score |
| `sleep` | **Health** | Integer score |
| `physical` | **Health** | Integer score |
| `mental` | **Health** | Integer score |
| `pain` | **Health** | Integer score |
| `cravings` | **Health** | Integer score |
| `discharge` | **Health** | Integer score |
| `temperature` | **Health** | Decimal — basal body temperature |
| `weight` | **Health** | Decimal — body weight |
| `notes` | **Health** | Free text — can contain PII if user writes name/details |
| `sexual_intercourse` | **Health** | Boolean — highly sensitive |

> `notes` is the only free-text health field. It must never be indexed, searched across users, or included in bulk exports.

---

### Table: `cycle_entries` — Health (Special Category)

| Column | Tier | Notes |
|--------|------|-------|
| `user_id` | System | FK only |
| `date` | Health | Calendar date |
| `phase` | Health | menstrual/follicular/ovulation/luteal |
| `season_name` | Health | winter/spring/summer/autumn |
| `cycle_day` | Health | Day number in cycle |
| `period_start` | **Health** | Menstruation marker — sensitive |
| `period_end` | **Health** | Menstruation marker — sensitive |

---

### Table: `calendar_events` — Behavioural

| Column | Tier | Notes |
|--------|------|-------|
| `user_id` | System | FK only |
| `title` | Behavioural | Free text — treat as sensitive |
| `date`, `start_time`, `end_time` | Behavioural | Appointment timing |
| `notes` | Behavioural | Free text |
| `category` | Behavioural | Event type |

> Calendar event titles and notes are user-authored free text. Treat as potentially sensitive. Never search across users or include in admin views without explicit reason.

---

### Table: `superpower_logs` — Behavioural

| Column | Tier | Notes |
|--------|------|-------|
| `user_id` | System | FK only |
| `date` | Behavioural | Date of log |

---

### Table: `streaks` — Behavioural

Linked to `user_id`. Streak counts and milestones — low sensitivity, no health content.

---

### Table: `feedbacks` — Identity-linked (requires care)

| Column | Tier | Notes |
|--------|------|-------|
| `user_id` | System | FK — links message to user |
| `type` | System | feedback / bug_report / support |
| `message` | **Identity** | Free text written by user — may contain PII, health detail |
| `attachment` / `screenshot_url` | Varies | May contain screen content |

> Feedback messages can contain anything the user writes. They are intentionally linked to `user_id` so support can respond. They must not be included in any aggregated analytics or bulk exports.

---

### Table: `beta_testers` — Identity (Pre-auth)

| Column | Tier | Notes |
|--------|------|-------|
| `email` | **Identity** | Beta waitlist |
| `name` | **Identity** | Tester name |
| `platform` | Behavioural | ios / android |
| `beta_consent`, `status` | System | Consent flag + invite status |

> No health data. Used only for beta invitation. The consent moment is captured separately in `consent_records` (see below). The old `launch_signups` waitlist table has been removed.

---

### Table: `cycle_phase_contents` / `cycle_day_contents` — System/Content

Static educational content (localized, per phase and per cycle day) — no user data. No privacy concern.

### Table: `consent_records` / `user_consents` — Consent Ledger (Identity-linked)

| Column | Tier | Notes |
|--------|------|-------|
| `consent_type` | System | terms / age_18 / health_data / survey_contact |
| `granted` | System | Boolean |
| `doc_version`, `text_sha256` | System | Versioned consent text + content hash |
| `language`, `user_agent`, `ip_address` | Identity-adjacent | Consent context (evidence only) |
| `user_id` / `beta_tester_id` | System | FK to the subject |

> Records the GDPR Art. 9 consent moment with a content hash and version — audit-grade. `ip_address` / `user_agent` are captured for consent evidence, not analytics.

### Table: `policy_acceptances` — Policy Acceptance (Identity-linked)

| Column | Tier | Notes |
|--------|------|-------|
| `policy` | System | terms / privacy |
| `version`, `content_sha256` | System | Which policy version was accepted |
| `accepted_at`, `language`, `source` | System | Acceptance context (`email_registration` / `policy_gate` / `beta_ledger`) |
| `user_id` | System | FK |

> Links a user to the exact policy version they accepted.

### Table: `webauthn_credentials` — Passkeys (System)

| Column | Tier | Notes |
|--------|------|-------|
| `credential_id`, `public_key`, `sign_count`, `label` | System | WebAuthn passkey material |

> No PII. Never export.

### Tables: `native_devices`, `push_subscriptions` — Device / Push (System)

| Column | Tier | Notes |
|--------|------|-------|
| `device_token`, `platform`, `app_version` | System | APNs token (iOS) |
| `endpoint`, `p256dh_key`, `auth_key`, `device_type` | System | Web Push subscription |

> Device tokens are identifiers, not PII. Store minimally; delete on logout/uninstall.

### Table: `native_login_tickets` — Native Login (System)

| Column | Tier | Notes |
|--------|------|-------|
| `token_digest`, `code_challenge`, `expires_at`, `used_at` | System | Single-use PKCE login tickets |

> Short-lived, single-use. No PII.

### Table: `reminders` — Behavioural

| Column | Tier | Notes |
|--------|------|-------|
| `name`, `reminder_type`, `time`, `message`, `active` | Behavioural | User reminders (period, pill, etc.) |

### Table: `period_starts` — Health (Special Category)

| Column | Tier | Notes |
|--------|------|-------|
| `started_on` | **Health** | Period start date |

### Table: `weekly_feedback_responses` — Behavioural (Identity-linked)

| Column | Tier | Notes |
|--------|------|-------|
| `week_number`, `selected_option`, `response_text` | Behavioural | Free text — treat as sensitive |
| `user_id` | System | FK |

> `response_text` is free text and can contain health/PII detail.

---

## Target Architecture: Health Data Segregation

### The Problem Now

```
users table
├── email          ← Identity
├── name           ← Identity
├── birthday       ← Health
├── last_period_start  ← Health (Special Category)
├── contraception_type ← Health (Special Category)
└── ...
```

A single SQL query `SELECT * FROM users` exposes both identity and health data together. Breach of one = breach of both.

### The Target

```
users table (Identity + Auth only)
├── id
├── email
├── name
├── encrypted_password
├── [devise tokens]
└── [oauth uids]

user_health_profiles table (Health only, FK: user_id)
├── user_id         ← joins to users.id, never to email/name
├── birthday
├── last_period_start
├── cycle_length
├── period_length
├── has_regular_cycle
├── contraception_type
├── uses_hormonal_birth_control
├── food_preference
├── life_stage
├── language
└── plan
```

**Effect:** The health database can be queried, exported, or analysed using `user_id` only. Joining it back to a real name or email requires an explicit second query against the identity table — a deliberate step, not a default.

---

## Pseudonymous ID

`users.public_id` is a random v4 UUID (implemented 21 April 2026 — see Implementation Log). It is the **external reference** used in:

- Admin CSV exports
- Any future analytics
- Error tracking (Sentry — `ApplicationController#set_sentry_user_context` tags `public_id`, never email)
- Trello feedback cards

The UUID is not guessable and is not the database primary key. Knowing a UUID gives you no route to email or name without direct database access.

---

## Data Flow: What Gets Collected, When

| User Action | Data Collected | Table | Tier |
|-------------|---------------|-------|------|
| Signs up | email, name, encrypted password | users | Identity + System |
| OAuth sign-in | email, name, provider UID | users | Identity + System |
| Onboarding step 1 | name (if not set) | users | Identity |
| Onboarding step 2 | birthday | users → health profile | Health |
| Onboarding step 3 | has_regular_cycle | users → health profile | Health |
| Onboarding step 4 | cycle_length | users → health profile | Health |
| Onboarding step 5–7 | contraception type, reminder prefs | users → health profile | Health |
| Onboarding step 8 | contraception_type | users → health profile | Health |
| Onboarding step 9 | food_preference | users → health profile | Health |
| Onboarding step 10 | last_period_start | users → health profile | Health |
| Onboarding step 11 | cycle_stage_reminder, birth_control_reminder | users → health profile | Health |
| Daily symptom log | mood, energy, sleep, physical, mental, pain, cravings, discharge, notes, temperature, weight, sexual_intercourse | symptom_logs | Health |
| Period tracking | phase, cycle_day, period_start, period_end | cycle_entries | Health |
| Calendar event | title, date, times, notes, category | calendar_events | Behavioural |
| Reads phase content | (nothing stored currently) | — | — |
| Views superpower | (nothing stored currently) | — | — |
| Logs superpower | date | superpower_logs | Behavioural |
| Sends feedback | message, optional screenshot | feedbacks | Identity-adjacent |
| Uploads avatar | image file | active_storage | Identity |

---

## Error Tracking: What Sentry Receives

Sentry (`sentry-ruby` / `sentry-rails`) receives only error events. After the PII scrubbing pass (1 October 2026), each event contains:

**Sent to Sentry:**

- **Error identity** — event id, timestamp, environment, hostname, Ruby version + OS name/version, and the loaded gem list (names + versions).
- **The exception** — class, message, and the stack trace (file paths, line numbers, method names). Local variable *values* are **not** captured by default (`include_local_variables` is false).
- **The route that failed** — e.g. `GET /symptoms`, `POST /settings/connect_icloud_calendar` (path + HTTP method only). No query string, no request body.
- **Breadcrumbs** — recent Rails log lines (request parameters are already `[FILTERED]` by `filter_parameters`, because Sentry reads the filtered params Rails puts on each request event) and the app's outbound HTTP calls (Google Calendar API, iCloud CalDAV, Resend) as URL + status only, no headers or bodies.
- **A user tag** — `public_id` (an opaque UUID), set by `ApplicationController#set_sentry_user_context`. Nothing else.

**Never sent** (scrubbed via `config.enable_pii = false`, `send_default_pii = false`, and a `before_send` hook):

- IP address
- Email / username
- Request body / form params
- Cookies (including the session cookie)
- Request headers
- Query string
- Server env

Source: `config/initializers/sentry.rb`, `app/controllers/application_controller.rb`.

---

## Rules for Engineers

These apply to every PR that touches data:

1. **Health queries use `user_id` only.** Never query `symptom_logs`, `cycle_entries`, or any health table by joining against `email` or `name`. Scope always via `current_user.id`.

2. **Admin views truncate PII.** Email in admin displays as `n***@gmail.com`. Name shows first name only. Full values only on the user detail page, not in lists or exports.

3. **CSV exports use UUID, not email.** The `export_csv` actions in `Admin::InboxController` and `Admin::LaunchSignupsController` must reference `public_id` once it exists. Until then, truncate email.

4. **Feedback cards to Trello exclude health content.** The `TrelloMailer` sends the feedback message — fine. It must never append cycle phase, symptom data, or health profile fields.

5. **Sentry / error logging must not capture health payloads.** Implemented via `config/initializers/filter_parameter_logging.rb` (excludes `symptom_log`, `cycle_entry`, `last_period_start`, `contraception_type`, `birthday`, plus identity/OAuth/health fields). Sentry additionally strips request body/headers/cookies and user email/IP — see "Error Tracking: What Sentry Receives" above.

6. **Free-text fields (`notes`, `message`, `title`) are never searched across users.** No admin full-text search against user-authored content.

7. **Right to erasure is implementable.** Deleting a user must cascade-destroy all health tables (`dependent: :destroy` is already set). The account shell (email only) can optionally be retained for suppression lists — but no health data survives.

8. **Consent is captured at onboarding.** The current onboarding collects health data after the user explicitly chooses to continue. Document the consent moment in the Terms and Privacy Policy.

---

## Compliance Reference

| Regulation | Applies | Key Requirement | Current Status |
|-----------|---------|----------------|---------------|
| GDPR (EU) | Yes | Article 9: health data requires explicit consent + data minimisation | Consent ✅ · UUID pseudonymisation ✅ · log filtering ✅ · table segregation ⚠️ P2 |
| UK GDPR | Yes | Same as GDPR | Same |
| App Store (Apple) | Yes | Privacy nutrition label must list all data types collected | Labels needed before submission |
| Google Play | Yes | Data safety section required | Form needed before submission |
| CCPA (California) | If US users | Right to know + delete | Delete cascade ✅ |

### Data to declare for App Store / Play Store

**Data linked to identity:**
- Name
- Email address

**Health & fitness data (linked to identity):**
- Menstrual cycle data
- Body measurements (weight, temperature)
- Symptoms

**User content (linked to identity):**
- Calendar events

**App activity:**
- In-app usage (streaks, phase views)

---

## Implementation Log

### P1 — Implemented 21 April 2026

#### 1. Pseudonymous UUID (`public_id`)

**Migration:** `db/migrate/20260421100104_add_public_id_to_users.rb`

```ruby
enable_extension "pgcrypto"
add_column :users, :public_id, :uuid, default: -> { "gen_random_uuid()" }, null: false
add_index :users, :public_id, unique: true
```

**What this does and why:**

Every user row now carries a `public_id` — a random UUID (e.g. `a3f7c219-84b1-4e02-9a17-...`) generated by PostgreSQL's `gen_random_uuid()` function. It is:

- **Not guessable** — cryptographically random v4 UUID, not sequential
- **Not the database primary key** — `id` stays internal; `public_id` is for external reference only
- **Stable** — generated once at row creation, never changes
- **Automatically assigned** — the DB default means no application code is required; every new user gets one without any Rails model change

**What existing users got:** PostgreSQL generated a unique UUID for every existing row at migration time. No backfill job was needed.

**How to use it:**

```ruby
# In admin CSV exports — reference public_id, not id or email
user.public_id  # => "a3f7c219-84b1-4e02-9a17-c1b3e2f90d44"

# In error tracking (Sentry) — tag with public_id, never email
Sentry.set_user(id: current_user.public_id)

# In Trello card mailer — use public_id as the user reference
"Submitted by user #{user.public_id}"
```

**What it does NOT do:**

- It does not change any existing routes — all app routes still use `id`
- It does not pseudonymise data already stored — that requires the P2 health profile segregation
- It does not replace the need for the `user_health_profiles` table split

---

#### 2. Health Data Filter Parameters

**File:** `config/initializers/filter_parameter_logging.rb`

Rails logs every HTTP request parameter by default. Without filtering, a `PATCH /symptoms` request would write the user's mood score, weight, temperature, and notes to the Rails log in plain text — both in development and production.

**Status:** added 21 April 2026, then accidentally dropped in the Rails 8.1 defaults update (`cf85c4c`, 6 May 2026) and restored on 6 October 2026. `test/config/filter_parameters_test.rb` now fails if it is dropped again.

**Filtered (partial match, so `:mood` also covers `mood_text`, `:physical` covers `physical_symptoms`, etc.):**

```ruby
# Credentials
:passw, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :pin, :api_key, :auth, ...

# Identity and OAuth UIDs
:email, :name, :google_uid, :facebook_uid, :apple_uid,

# Health — GDPR Article 9
:birthday, :last_period_start, :last_period_end, :period_start, :period_end, :started_on,
:cycle_length, :period_length, :has_regular_cycle, :contraception_type,
:uses_hormonal_birth_control, :food_preference, :life_stage,
:mood, :energy, :sleep, :physical, :mental, :pain, :cravings, :discharge, :bleeding,
:temperature, :weight, :sexual_intercourse, :intercourse_tags, :ratings,

# Free text
:notes, :message, :title, :location, :guests
```

**How filtering works:**

Rails replaces filtered parameter values with `[FILTERED]` in the log. The parameter name still appears so you can debug routing — only the value is hidden.

```log
# Before — health data visible in plain text:
Parameters: {"symptom_log"=>{"mood"=>"4", "weight"=>"62.5", "notes"=>"feeling tired"}}

# After — values redacted:
Parameters: {"symptom_log"=>{"mood"=>"[FILTERED]", "weight"=>"[FILTERED]", "notes"=>"[FILTERED]"}}
```

This applies to:

- Rails development log (`log/development.log`)
- Production log on Render
- Any log aggregation service connected in future (Datadog, Betterstack, etc.)
- Sentry breadcrumbs that include request parameters

**`:notes` is filtered globally.** This is intentional — `notes` fields appear on `symptom_logs` and `calendar_events`, both of which can contain sensitive free text written by the user. The cost of filtering it everywhere outweighs the debugging inconvenience.

---

## Migration Priorities (Updated)

| Priority | Action | Effort | Status |
|----------|--------|--------|--------|
| P1 | Add `public_id` UUID to `users` | 30 min | ✅ Done — 21 Apr 2026 |
| P1 | `filter_parameters` for health fields in logs | 15 min | ✅ Done — 21 Apr 2026; dropped 6 May 2026 (Rails 8.1 defaults); restored + tested 6 Oct 2026 |
| P2 | Truncate email in admin list views | 30 min | ⬜ Open |
| P2 | Create `user_health_profiles` table + migration | 2 hrs | ⬜ Open |
| P3 | Move health columns from `users` to `user_health_profiles` | 3 hrs | ⬜ Requires P2 |
| P3 | Update Trello card mailer to use `public_id`, strip health data | 30 min | ⬜ Open |
| P4 | App Store / Play Store privacy disclosures | 1 hr | ⬜ Before store submission |
