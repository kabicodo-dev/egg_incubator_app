# Shared access hardening — review record (2026-12-03)

> **WITHDRAWN candidate / historical report.** Do not follow the deploy order,
> account-deletion instructions or rollback guidance below. The unapplied SQL was
> quarantined byte-for-byte outside automatic migrations. Findings, inventory
> qualifications and verification claims are corrected in
> [the local security review](2026-12-02-backend-alignment-review.md).
> The old migration path below is historical, not a runnable recommendation.

Status: **review candidate, not applied**. No hosted database, Auth setting or
deployment was changed while preparing this.

Companion migration:
`supabase/migrations/20261203090000_shared_access_hardening.sql`

## Why

The 2026-12-02 review of `preserve/shared-access-20261202-unique` (PR #69) found
that the shared-access migration added owner/monitor objects but left the legacy
access paths open. The table below records what the hardening migration changes.

| # | Finding | Fix in `20261203090000` |
|---|---|---|
| 1 | Legacy `USING (true)` policies and `anon` grants on `incubator_sessions`, `active_settings`, `sensor_readings` let anyone bypass every RPC | All legacy policies dropped; anon access revoked; sessions scoped to owner/monitor; settings/readings limited to verified accounts |
| 2 | Memberships and results were writable directly despite the "RPC-only" claim | INSERT/UPDATE/DELETE revoked from `authenticated`; direct write policies dropped |
| 3 | `auth.uid() is not null` accepted anonymous Supabase users | `incubation_is_verified_user()` requires non-anonymous + confirmed email; all access helpers use it |
| 4 | Session owner could be spoofed on insert | `incubation_sessions_assign_owner()` forces `auth.uid()` and rejects a different supplied owner |
| 5 | Any approved row completed a session, whoever wrote it | Approval requires the owner and an `Active` session; one approved result per session (unique index) |
| 6 | Egg count had no upper bound server-side | `incubation_results_validate_count` trigger + `CHECK (eggs_hatched >= 0)` |

Added helpers:

- `incubation_is_verified_user()` — non-anonymous, confirmed email.
- `incubation_require_verified_uid()` — raising variant for new RPCs.
- `incubation_expire_stale_invitations(bigint)` — persists invitation expiry.
- `incubation_claim_legacy_session(bigint, uuid)` — admin-only ownership backfill
  for records that predate ownership.

## Deploy order (important)

The shipped clients sign in anonymously at startup
(`lib/main.dart:22-25`). Applying STEP 4 before those clients are replaced will
remove their data access and break the released app.

1. Release an app build that removes anonymous sign-in, wires `AuthGate`, and
   routes monitors correctly.
2. Apply `20261107120000_shared_incubation_access.sql` (already reviewed as the
   base) to the target project.
3. Apply `20261203090000_shared_access_hardening.sql`.
4. Run the STEP 8 verification queries.
5. Only then disable anonymous sign-ins in the project Auth settings.
6. Delete the anonymous accounts that remain.

## Residual risks and decisions still needed

1. **Global settings and readings.** `active_settings` and `sensor_readings`
   have no session or owner column. They stay project-global and are only
   limited to verified accounts. Per-incubation scoping needs a schema decision.
2. **Monitor cap.** The trigger counts pending + active (max 5). The contract
   wording says "5 active monitors". Either the UI wording changes or the cap
   splits into an active limit plus an invitation rate limit.
3. **Accepted membership expiry.** Only pending invitations expire. If accepted
   monitors should expire, a policy change is required.
4. **Approval authority.** `shared_review_result` and the approval trigger both
   complete the session. The trigger is now the guarded single path; the RPC's
   own session UPDATE is an idempotent no-op. Consolidating it into one place is
   a follow-up cleanup, not a behavior change. One behavior does change: an owner
   can no longer record a result for a session that is already Completed, because
   approval now requires an `Active` session. Confirm this matches the manual
   result rules before applying.
5. **Unowned legacy sessions.** After the lockdown, records without an ownership
   row are invisible to every normal account. The main project has one such
   record (session id 4, Completed). Use `incubation_claim_legacy_session` as
   the postgres role to assign it before announcing the change.
6. **Email delivery.** Invitations are discovered in-app. Outbound email still
   needs a provider, and the "Confirm email" setting must not be enabled until
   SMTP is configured, otherwise new accounts cannot verify.
7. **One active batch (D1/D2).** The global unique index is kept unchanged.

## Main-project observations (read-only inventory, 2026-12-02)

Target project `suopuhgtwyqkpupzvdng` ("egg incubator", production):

- Four tables only: `incubator_sessions` (1 row), `sensor_readings` (0),
  `active_settings` (1), `incubator_presets` (3).
- `supabase_migrations.schema_migrations` has 0 rows: the schema was created by
  hand, so the repository migration history was never applied.
- No functions and no triggers in `public`; no `owner_user_id` column.
- Policies are `roles = public, USING true`; `anon` holds INSERT/UPDATE grants.
- 66 auth users: 65 anonymous, 1 confirmed account.
- Anonymous sign-ins enabled, email confirmation disabled, no storage buckets.

The single session is a completed chicken batch (6 eggs, 5 hatched, started
2026-10-31). There is no substantial production data to migrate; the work is
schema alignment and access control, not a data transfer.

## Verification performed

- Static review of the migration against the base migration's object list.
- No SQL was executed. No `psql`, Supabase CLI or database connection is
  available in this environment.
- Flutter tests were not re-run for this change; it contains no Dart changes.

**NOT RUN:** migration execution, RLS behaviour tests, anonymous-user
rejection, trigger behaviour, unique-index creation against live data.

Two things must be checked on a disposable database before applying:

1. The base migration declares two triggers as
   `BEFORE INSERT OR UPDATE OF <column>`. Confirm the target PostgreSQL version
   accepts that event combination, or split each into separate INSERT and UPDATE
   triggers.
2. `incubation_results_approved_uidx` must be created only after pre-check 0a
   returns no rows, otherwise the migration aborts part-way.
