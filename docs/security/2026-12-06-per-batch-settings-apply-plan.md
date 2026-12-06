# Per-batch settings and shared access - apply plan (2026-12-06)

Status: **CANDIDATE / NOT APPLIED.** This document is a runbook, not evidence
that any hosted operation occurred. No migration was applied, no Edge Function
was deployed, and no hosted Auth setting was changed.

## What is changing

- `active_settings` becomes one row per batch (`session_id`), replacing the
  global `active_settings_singleton` index.
- Settings writes move to two `SECURITY DEFINER` RPCs:
  `start_incubation(...)` (session + ownership + settings in one transaction)
  and `update_incubation_settings(...)` (owner-only).
- Shared access (owner + monitors), the eight `shared_*` RPCs, and the Flutter
  screens/service are now on `cha-branch2`.
- Result approval is owner-only and one-time; `eggs_hatched` cannot exceed
  `egg_quantity`.
- The legacy session can be claimed once with
  `incubation_claim_legacy_session(session_id, user_uuid)`.

Files:

- `supabase/migrations/20261205000000_per_batch_settings_and_start_incubation.sql`
- `supabase/migrations/20261204000000_sec06_batch_scoped_sensor_readings.sql`
- `supabase/functions/sensor-ingest/index.ts`
- `lib/services/supabase_service.dart` (`startIncubation`, session-scoped
  `updateActiveSettings`, `getOwnActiveSession`)

## TEST (project `zbwntspdecngnicllwlw`)

Already applied: SHARE-01, SEC-01, SEC-04, SEC-05. Missing: SEC-06 and the new
per-batch migration.

### Preflight (read-only)

1. Confirm `active_settings_singleton` exists and `active_settings` has at most
   one row.
2. Confirm `incubator_sessions_single_active_per_owner` exists.
3. Confirm `active_settings.owner_user_id` exists.
4. Confirm no migration row is written by the manual path (migration history is
   absent); record the exact SQL and timestamp instead.

### Apply (one transaction where possible)

Use `supabase db query -f <file> --project-ref <ref>` (CLI 2.118 has
`db query`) or the dashboard SQL editor. Do **not** use `supabase db push`:
the hosted migration history is absent/empty, so a push would try to replay the
whole directory.

1. Apply `20261205000000_per_batch_settings_and_start_incubation.sql`.
2. Apply `20261204000000_sec06_batch_scoped_sensor_readings.sql`.
3. Deploy `sensor-ingest` with its SEC-06 secrets/configuration.

### Verify

- `active_settings.session_id` exists; `active_settings_singleton` is gone;
  `active_settings_session_uidx` exists.
- `active_settings` SELECT uses `incubation_can_read(session_id)`; client
  INSERT/UPDATE grants are absent (including the SEC-01 column grants).
- `start_incubation`, `update_incubation_settings`,
  `incubation_claim_legacy_session`, `incubation_is_verified_user`,
  `incubation_is_active_monitor`, `incubation_expire_stale_invitations`,
  `incubation_results_validate_count` exist with the expected ACLs.
- RPC contract: `start_incubation` returns
  `{session_id, settings_id, status}`; both RPC parameter names match the
  Flutter service.
- Two verified users each start a batch: both succeed, each sees only its own
  settings, and neither can read the other's.
- Concurrency: two simultaneous starts for one owner yield one success and one
  `active_batch_exists`.
- Monitor path: invite, accept, read, submit a provisional result, owner
  approves once, a second approval is rejected.
- Result bound: `eggs_hatched > egg_quantity` is rejected.
- SEC-06: `getLatestReading` still reads `incubation_sensor_readings`; legacy
  `sensor_readings` writes stay revoked.

Synthetic two-user TEST accounts need the separate approval already recorded in
the tracker; do not create them as part of this runbook implicitly.

## MAIN (project `suopuhgtwyqkpupzvdng`)

MAIN is still the legacy four-table, permissive profile. Apply forward, in this
order, after a verified backup:

1. `20261107120000_shared_incubation_access.sql` (SHARE-01)
2. `20261203000100_sec01_authorization_hardening.sql` (SEC-01)
3. `20261203000000_sec04_owner_completion_guard.sql` (SEC-04)
4. `20261205000000_per_batch_settings_and_start_incubation.sql`
5. `20261202000000_sec05_trusted_sensor_ingestion.sql` (SEC-05)
6. `20261204000000_sec06_batch_scoped_sensor_readings.sql` (SEC-06)

Then:

- Claim the one legacy active session to the registered user:
  `select public.incubation_claim_legacy_session(<session_id>, <user_uuid>);`
  Run it as the database owner, not from a client.
- Confirm the linked settings row has `session_id` and the claimed owner.
- Keep anonymous sign-ins enabled until the old builds retire; then disable them
  in hosted Auth as a separate approved change.
- The 65 anonymous accounts are disposable test accounts; no data migration is
  planned.

### MAIN verification

- The registered user sees exactly the claimed batch and its setpoints.
- A second verified user cannot read or edit it.
- `sensor_readings` INSERT remains revoked for `anon` and `authenticated`.
- Completion is owner-only and one-time.
- History reads still return the claimed batch.

## Rollback (emergency, manual)

The new migration is additive except for the dropped singleton index. Read its
header for the exact reverse statements. Do not reopen the app until the SEC-01
settings policies are restored, because this migration removes client settings
INSERT/UPDATE by design.

## Authorization boundary

Per `docs/instructions/BACKEND.md` and `supabase/README.md`, migration
application, hosted Auth changes, Edge deployment and synthetic account creation
require explicit execution authorization. This plan does not grant it.
