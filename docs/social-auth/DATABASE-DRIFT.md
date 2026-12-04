# Database Drift Findings (Priority 3 workstream, independent of authentication)

Status: **findings only. No schema change, reset or deletion has been made.**
Keep this separate from authentication remediation (owner instruction).

## 1. The two unmigrated commits

| Commit | Date (+0300) | Subject | Relevant files |
|---|---|---|---|
| `ed816d0` | 2026-11-01 | "untracked files on main: f370697 Fix native_app? detection for the Hotwire Native iOS app" | Birth-control schedule assets and controller, superpowers helper, icons. The commit title says files were added as "untracked" but no migration was committed. |
| `e677a1b` | 2026-11-01 | "Localise app copy and mailers; add Track my day to forecast" | Reminder mailer templates (`birth_control_reminder`, `morning_summary`, `period_reminder`) and locale keys. |

## 2. Columns present in the local database with no migration in the repository

| Table | Columns | Intended feature (from locale keys and commit content) |
|---|---|---|
| `reminders` | `messages` (jsonb, default `{}`), `lead_days` (jsonb, default `[]`) | Reminder messages and "remind me before" days |
| `users` | `contraception_started_on` (date), `contraception_variant` (string), `contraception_duration_days` (integer), `contraception_skip_break` (boolean) | Birth-control schedule |

`git log --all -S <column>` finds the columns only in `ed816d0` and `e677a1b`. Neither commit adds a migration.
`db/schema.rb` at `HEAD` does not contain these columns, and `HEAD` code does not read them. The
only references are commented-out locale keys (`config/locales/*.yml`, "birth control keys below are unused on this branch").

## 3. Local schema differences

- Local database: contains the 6 columns above, plus this work's migrations.
- Repository `db/schema.rb`: does not contain them.
- Local `schema_migrations` has **no** version for these columns, so they were added outside the migration history
  (manual SQL, or a migration run from an untracked file).

## 4. Production implications

- **Running production:** the repository code does not use these columns, so the current release is not broken by their absence.
- **If the birth-control or reminder feature is merged later:** its code would fail on a database that lacks these
  columns, unless a migration is committed for each column. The local database would then hide the problem.
- **Production database:** this assessment cannot see it. Whether it has these columns is unknown. Check with a read-only query:
  ```sql
  SELECT table_name, column_name FROM information_schema.columns
  WHERE (table_name = 'reminders' AND column_name IN ('messages','lead_days'))
     OR (table_name = 'users' AND column_name LIKE 'contraception_%');
  ```
- **Clean-build check:** replaying the full migration history from an empty database **fails** at
  `20260406073657_add_missing_fields_to_season.rb` (`rename_column :users, :onboarding_complete` refers to a column no earlier migration creates).
  Production is therefore not built by replaying migrations. `bin/render-build.sh` runs `db:prepare`, which migrates an existing database. A new
  database would load `db/schema.rb` instead. This is why the authentication migrations were verified from the committed
  schema (section 5), not from an empty database.

## 5. Verification of the authentication migrations

Verified on 2026-11-27 with a scratch database (since dropped):

1. Load `HEAD:db/schema.rb` (the committed schema before this work).
2. Run `db:migrate`. The three new migrations apply without error:
   `20261127120000` (uid unique indexes), `20261127130000` (policy acceptances), `20261127140000` (native login tickets).
3. Compare the result with the working-tree `db/schema.rb`. The only differences are serialisation and ordering
   (check-constraint formatting, and the order of foreign keys and one index). No table, column or constraint differs in meaning.

## 6. Recommended reconciliation (for owner approval; not started)

1. Identify the author and source of the untracked work (`ed816d0`, `e677a1b`) and whether the birth-control and reminder features are intended.
2. If intended: commit real migrations for the six columns in a separate branch, with `down` methods, and reconcile
   `db/schema.rb`. Keep this out of the authentication release.
3. If not intended: drop the columns in the **local** database only, after confirming no local data matters.
   Production is not to be changed without a separate approval.
4. Add a CI check that the schema can be loaded and `db:migrate` run from `db/schema.rb`, and that
   `git status` is clean after `db:schema:dump`.
5. Repair the broken migration history separately (for example, by squashing the history into a baseline with an explicit
   schema load), again with approval.
