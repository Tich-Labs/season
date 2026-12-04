# Health-Data Consent: Technical Gap Assessment (2A.5)

Status: **assessment only. No enforcement has been implemented.** Lawful basis,
consent wording, withdrawal behaviour and age requirements require legal review
before any enforcement change (owner instruction, Phase 2A).

Date: 2026-11-27. Related: ADR-001 section 14 (T-4), `policy_acceptances` (terms and
privacy only; health consent is deliberately not part of it).

## 1. Summary

| # | Finding | Severity | Evidence |
|---|---|---|---|
| H-1 | **Withdrawal has no effect.** `UserConsent#revoke!` records the withdrawal, but nothing reads it before processing health data. | Critical | `app/models/user.rb:180` (`health_consent?`) is called only from `ConsentCheck`, which is included in no controller. Reminder jobs and mailers do not check consent. |
| H-2 | **No consent gate.** Signed-in users can enter cycle, symptom and mood data without health consent. | Critical | `app/controllers/concerns/consent_check.rb` is dead code (`grep` finds no `include ConsentCheck`). |
| H-3 | **Health data leaves the system by email** to a third party (weekly feedback forwarded to an external mailbox, containing the user's email and name, and free-text answers). | High | `app/mailers/weekly_feedback_mailer.rb`; `app/views/weekly_feedback_mailer/summary.text.erb`; AGENTS.md "Forwarding" note. |
| H-4 | Period reminder emails contain **predicted period dates**, sent through Resend (processor). | High | `app/views/reminder_mailer/period_reminder.html.erb`; `app/jobs/send_period_reminders_job.rb`. |
| H-5 | Privacy notice gives no Art. 9 legal basis. The consent copy cites "Art. 9(2)(a) GDPR", but the notice does not explain it. The notice describes the **Beta** state ("not yet end-to-end encrypted on the server during the Beta"). | High | `docs/legal/privacy.en.html`; `Consents::Recorder::COPY`. |
| H-6 | No age check for signed-in users. The beta asks for an 18+ confirmation. The main sign-up does not. Birthday is collected at onboarding step 2, after sign-up. | High (legal) | `app/forms/beta_onboarding/registration_form.rb` (age_18); onboarding steps in `app/models/user.rb:97-110`. |
| H-7 | Consent records for signed-in users are **not versioned** (no document version or digest). Beta consent records are. | Medium | `user_consents` schema has no version or digest columns; `consent_records` does. |
| H-8 | Calendar export (opt-in, default off) sends event titles and descriptions to Google. Event text may describe health. | Medium | `app/services/google_calendar_service.rb:28-56`; `users.calendar_sync_level` default `off`. |
| H-9 | Health-related data reaches Sentry only as exception messages. Request data is scrubbed by `before_send`. | Low | `config/initializers/sentry.rb`; `Sentry.capture_exception` calls. |

## 2. Current implementation (facts)

### 2.1 Consent mechanisms

| Mechanism | Table | Scope | Read by a gate? | Versioned? |
|---|---|---|---|---|
| In-app consent (settings and `consent_controller`) | `user_consents` | Signed-in users. Types: `health_data_processing`, `symptom_tracking`, `cycle_tracking`, `menstrual_data`, `reminders`, `marketing` | **No.** `ConsentCheck` is not included. | No |
| Beta funnel consent | `consent_records` | Beta testers (no account needed). Types: `terms`, `age_18`, `health_data`, `survey_contact` | Beta funnel only | Yes (`doc_version`, `text_sha256`) |
| Policy acceptance (new, 2A.2) | `policy_acceptances` | All users. Types: `terms`, `privacy` only. | Yes (gate) | Yes |

Health consent is **not** part of the policy acceptance. That separation was approved.

### 2.2 Withdrawal path

- `ConsentController#destroy` finds the active `user_consents` row and calls `revoke!`
  (`app/controllers/consent_controller.rb:23-28`). The user is redirected with a notice.
- **After withdrawal nothing changes.** No processing path reads the revoked state (see H-1).
- The privacy notice promises withdrawal "at any time" by email (`shanel@season.vision`).
  The in-app path exists, but its effect is not implemented.

### 2.3 Health-data entry points (signed-in)

| Controller | Data collected | Consent gate today |
|---|---|---|
| `onboarding_controller` | Birthday, last period, cycle length, hormonal contraception | None |
| `tracking_controller` | Period tracking | None |
| `symptoms_controller` | Mood, symptoms, bleeding, sleep, temperature, weight, notes | None |
| `superpowers_controller` | Daily ratings | None |
| `calendar_controller`, `calendar_events_controller` | Events (may describe health) | None |

### 2.4 Background jobs and integrations

| Component | Health-relevant data | Consent check | Notes |
|---|---|---|---|
| `SendPeriodRemindersJob` → `ReminderMailer.period_reminder` | Predicted dates | **No** | Email via Resend (H-4) |
| `SendWeeklyFeedbackNudgesJob` → push | Nudge only | No | Low risk |
| `WeeklyFeedbackMailer#summary` | Free-text answers, user email and name | No | Forwarded externally (H-3) |
| `DataRetentionJob` | Deletes after retention | n/a | Cycle and symptom data 3 years; calendar 1 year; consent records 3 years |
| Google Calendar export | Event text | Opt-in setting (default off) | H-8 |
| iCloud CalDAV import | Event text | Opt-in (user credentials) | Not assessed further |
| Sentry | Exception messages | n/a | Request data scrubbed (H-9) |
| Analytics | None | n/a | No analytics SDK |

### 2.5 Retention and deletion

- Retention constants: `CYCLE_RETENTION_YEARS = 3`, `SYMPTOM_RETENTION_YEARS = 3`,
  `CALENDAR_RETENTION_YEARS = 1`, `CONSENT_RETENTION_YEARS = 3`
  (`app/jobs/data_retention_job.rb`).
- Account deletion removes `user_consents` (`dependent: :destroy`) and `policy_acceptances`
  (`dependent: :delete_all`, added in 2A.2). **Legal decision:** whether the acceptance
  evidence should survive deletion for accountability. The current choice is deletion.

### 2.6 Existing consent records

Not inspected in production (no access). Local development database: `user_consents` has **0** rows
(checked 2026-11-27); `period_starts` has 8 rows. Owner action: run the count query in section 5 against
production before any enforcement change. **No historical consent records will be created.**

## 3. Legal questions for review (required before enforcement)

1. **Lawful basis for cycle and symptom data.** Is explicit consent under Art. 9(2)(a) the
   correct basis, or is another Art. 9(2) condition available? The answer determines whether
   withdrawal must stop processing or only stop optional features.
2. **Consent wording.** The current COPY (`Consents::Recorder::COPY`) is written for the beta.
   It names a withdrawal email address. Does the wording meet the standard for explicit,
   specific, informed consent, and does it cover the weekly-feedback and reminder emails?
3. **Privacy notice.** The English notice describes the Beta. It needs a production version
   with the Art. 9 basis, processors (Resend, Render, Google when enabled, Sentry), transfers
   and retention.
4. **Minors and age.** The main app collects no age. The beta requires 18+. Decide the minimum
   age for each feature, and how to handle users under that age (Art. 8 and national law).
5. **Third-party email.** Should free-text health answers and predicted dates be sent by email
   at all? Decide whether to minimise (no names or addresses, no free text, no predicted dates in
   email) or to keep and document a processor basis.
6. **Withdrawal semantics.** On withdrawal: stop collection only, stop processing and
   reminders, delete data, or offer a choice? Define the retention position for data already held.
7. **Consent versioning.** Should health consent be re-requested when its wording changes, as
   policy acceptance is?

## 4. Proposed implementation (not started; after legal sign-off)

Each step is separate, small and reversible.

1. **Separate health-data checkbox** on the policy gate (or a dedicated page), with the approved
   wording. Never bundled with terms or privacy (`policy_acceptances`). Written to `user_consents`
   (`health_data_processing`) with `granted_at`, plus a version and digest column (migration
   required; see H-7).
2. **Wire the gate deliberately.** Include `ConsentCheck` in the controllers listed in 2.3 (not
   app-wide, so the consent page, legal pages and account controls stay reachable). Redirect to
   the consent page, never to an error.
3. **Make withdrawal effective.** Reminder jobs and mailers check `health_data_processing` before
   sending. Collection controllers check it before writing. Define the data-deletion action per
   the legal decision in question 6.
4. **Minimise email.** Remove the user's email and name from the weekly-feedback subject and body
   (use a pseudonymous ID). Decide on free text (question 5). Remove predicted dates from
   period-reminder emails, or keep only a generic prompt that links into the app.
5. **Age gate** per the legal decision in question 4, applied before onboarding health questions.

## 5. Owner actions (no code changes until approved)

Read-only production queries to run (counts only, no personal data):

```sql
-- Consent state for health processing
SELECT consent_type,
       COUNT(*) FILTER (WHERE revoked_at IS NULL) AS active,
       COUNT(*) FILTER (WHERE revoked_at IS NOT NULL) AS withdrawn
FROM user_consents
GROUP BY consent_type;

-- Users with health data (period, cycle or symptom rows) and no active health consent (exposure of H-2)
SELECT COUNT(DISTINCT u.id)
FROM users u
WHERE (EXISTS (SELECT 1 FROM period_starts p WHERE p.user_id = u.id)
    OR EXISTS (SELECT 1 FROM cycle_entries c WHERE c.user_id = u.id)
    OR EXISTS (SELECT 1 FROM symptom_logs s WHERE s.user_id = u.id))
  AND NOT EXISTS (SELECT 1 FROM user_consents uc
                  WHERE uc.user_id = u.id AND uc.consent_type = 'health_data_processing'
                    AND uc.revoked_at IS NULL);
```

## 6. Decisions requiring approval

- Lawful basis and consent wording (legal).
- Whether to implement steps 4.1 to 4.5, and in what order.
- Whether to stop email delivery of health content immediately, before the full consent work.
  This is a product and legal decision with user impact, and is recommended as the first step.
