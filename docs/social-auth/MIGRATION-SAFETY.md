# Social Auth: Identity Uniqueness Migration Safety

Migration: `db/migrate/20261127120000_add_unique_indexes_to_user_provider_uids.rb`

Adds partial unique indexes on `users.google_uid`, `users.facebook_uid` and
`users.apple_uid` (`WHERE <uid> IS NOT NULL`), built `CONCURRENTLY`.

## Status

- Applied to the local development database only.
- **Not applied to production.** Production data has not been audited. Do not
  deploy until steps 1 to 3 below are complete and signed off.

## Rules

1. The migration never merges, deletes or re-links accounts.
2. If duplicate identities exist for a column, the migration **aborts** with a
   count and does not print any user data. Resolve duplicates by hand.
3. The migration runs outside a DDL transaction (required for `CONCURRENTLY`).

## Step 1: Read-only audit (run against production replica or with read access)

Each query returns counts only, so no personal data leaves the database.

```sql
-- Identity coverage and duplicates per provider column
SELECT 'google_uid'   AS identity, COUNT(*) AS linked, COUNT(DISTINCT google_uid)   AS distinct_ids FROM users WHERE google_uid   IS NOT NULL
UNION ALL
SELECT 'facebook_uid' AS identity, COUNT(*) AS linked, COUNT(DISTINCT facebook_uid) AS distinct_ids FROM users WHERE facebook_uid IS NOT NULL
UNION ALL
SELECT 'apple_uid'    AS identity, COUNT(*) AS linked, COUNT(DISTINCT apple_uid)    AS distinct_ids FROM users WHERE apple_uid    IS NOT NULL;

-- Duplicate identities (must be 0 for each column before deploying)
SELECT
  (SELECT COUNT(*) FROM (SELECT google_uid   FROM users WHERE google_uid   IS NOT NULL GROUP BY google_uid   HAVING COUNT(*) > 1) d) AS google_duplicates,
  (SELECT COUNT(*) FROM (SELECT facebook_uid FROM users WHERE facebook_uid IS NOT NULL GROUP BY facebook_uid HAVING COUNT(*) > 1) d) AS facebook_duplicates,
  (SELECT COUNT(*) FROM (SELECT apple_uid    FROM users WHERE apple_uid    IS NOT NULL GROUP BY apple_uid    HAVING COUNT(*) > 1) d) AS apple_duplicates;

-- Case-variant emails (lookups are by downcased email; a case-variant pair
-- could make email matching ambiguous). Must be 0.
SELECT COUNT(*) AS case_variant_email_groups
FROM (SELECT LOWER(email) FROM users GROUP BY LOWER(email) HAVING COUNT(*) > 1) d;

-- Unconfirmed accounts that carry a provider identity (informational)
SELECT COUNT(*) AS unconfirmed_with_identity
FROM users
WHERE confirmed_at IS NULL
  AND (google_uid IS NOT NULL OR facebook_uid IS NOT NULL OR apple_uid IS NOT NULL);
```

## Step 2: Decide on any duplicates

If any duplicate count is above zero:

- Do **not** deploy the migration.
- Take a snapshot or backup first.
- For each duplicate identity, a human decides which account is correct,
  using account ownership evidence (for example, the account owner confirming
  access). Record the decision in the decision log.
- Clearing the duplicate identity from the wrong account is a data change and
  needs explicit approval. Do not script it.

## Step 3: Deploy

1. Confirm the audit results are zero (or resolved and approved).
2. Deploy the application code first. It includes the app-level uniqueness
   validation, so new duplicates are blocked before the index exists.
3. Run `bin/rails db:migrate`. The index build is `CONCURRENTLY`, so reads and
   writes continue during the build.
4. Verify indexes exist:

```sql
SELECT indexname, indexdef
FROM pg_indexes
WHERE tablename = 'users' AND indexname LIKE 'index_users_on_%_uid_unique';
```

## Rollback

```bash
bin/rails db:rollback   # removes the three indexes (CONCURRENTLY)
```

Rollback only removes indexes. It does not touch data.

## Failure mode

If `CONCURRENTLY` fails part-way it can leave an `INVALID` index. Check with:

```sql
SELECT indexrelid::regclass, indisvalid FROM pg_index
WHERE indrelid = 'users'::regclass AND NOT indisvalid;
```

Drop any invalid index and re-run the migration after resolving the cause.

## Phase 2 migrations (not applied to production)

| Migration | Purpose | Production steps |
|---|---|---|
| `20261127130000_create_policy_acceptances` | Append-only acceptance records. No backfill. Check constraints on policy, language and source. | Plain `create_table`, safe. Deploy with the gate. The gate prompts existing users once, so deploy during a low-traffic window and tell users to expect the acceptance page. |
| `20261127140000_create_native_login_tickets` | Single-use login tickets (digest only). | Plain `create_table`. Inert until a native client calls the endpoints. |

Rollback for both: `db:rollback` drops the table. No other table is changed.

Dev-only schema caution: the local database has columns with no migration in the repository.
Do not run `db:schema:load` or dump the schema from the local database. Hand-merge the new table
into `db/schema.rb` (this was done for both migrations, and was verified against HEAD).

Also before deploying Phase 2: the identity indexes from `20261127120000` still need the duplicate
audit above.

## Deployment-time migrations (critical release control, found 2026-11-27)

`bin/render-build.sh` runs `bundle exec rails db:prepare` on **every deploy**. An existing production
database therefore applies **all pending migrations automatically** when the new code is deployed.

Consequences:
- A deploy of the full authentication remediation **will** apply `20261127120000` (uid unique indexes),
  `20261127130000` (policy acceptances) and `20261127140000` (native login tickets).
- `20261127120000` aborts the deploy build if duplicate provider identities exist. That is a safe failure,
  but it is an unplanned outage of the deploy. Run the audit queries **before** merging.
- **The hotfix contains no migrations** and is safe to deploy alone.
- Recommended control: run the audit, approve the migration window, then deploy. Do not deploy the full
  remediation branch without this check.

## Clean-database verification (2026-11-27)

- Replaying the full migration history from an empty database **fails** at
  `20260406073657_add_missing_fields_to_season.rb` (`onboarding_complete` does not exist). This is a pre-existing
  defect. See `DATABASE-DRIFT.md`.
- Verified path: load the committed `HEAD:db/schema.rb`, then run `db:migrate`. The three authentication migrations
  apply cleanly. The result matches the working-tree schema except for serialisation and ordering. Scratch database dropped.
