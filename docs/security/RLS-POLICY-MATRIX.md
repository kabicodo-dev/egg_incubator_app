# RLS policy and grant matrix - TEST (SEC-01 / #48)

Status: TEST implementation record. MAIN is not covered.
Captured: 2026-12-03 from `smarthatch-test` (`zbwntspdecngnicllwlw`).
Scope: the five SHARE-01 tables plus the four legacy tables
(`incubator_sessions`, `active_settings`, `sensor_readings`,
`incubator_presets`).

This matrix is descriptive evidence of the applied state, not a deployment
approval. It matches the migrations below when applied in order:

1. `20261107120000_shared_incubation_access.sql` (reconstructed baseline)
2. `20261130092600_active_settings_singleton.sql`
3. `20261202000001_sec04_session_completion_column_privileges.sql`
4. `20261203000000_sec04_owner_completion_guard.sql`
5. `20261203000100_sec01_authorization_hardening.sql`

**Not applied (candidate, 2026-12-06):**
`20261205000000_per_batch_settings_and_start_incubation.sql` replaces the
global settings singleton with one row per batch. The matrix below still
describes the applied TEST state.

## Roles

| Role | Meaning |
|------|---------|
| `anon` | No user JWT, or an anonymous Supabase session. RLS denies every table in this matrix: `anon` has no table grants and no policy targets it. Observed 2026-12-03: hosted anonymous sign-ins remain enabled on TEST by explicit project decision; do not change without separate approval. |
| `authenticated` | Any signed-in user. RLS still requires a confirmed email and an owner/monitor relationship where stated. |
| owner | Verified `authenticated` user with `incubation_ownership.owner_user_id = auth.uid()` for the session. |
| monitor | Verified `authenticated` user with an active `incubation_memberships` row for the session. |
| `service_role` | Server-side only. Bypasses RLS and keeps full table privileges. Never used in Flutter. |

`auth.uid()` is the JWT subject. `incubation_current_verified_email()` returns
the caller's email only when `auth.users.email_confirmed_at` is set; every
owner/monitor check is gated on it, so an unverified account is treated as a
non-participant even if a row links to it.

## Summary matrix

`W` = write allowed by policy and grant, `R` = read allowed, `-` = denied,
`RPC` = no direct table write; the action is only available through a
`SECURITY DEFINER` function.

| Table | anon | authenticated | owner | monitor | service_role |
|-------|------|---------------|-------|---------|--------------|
| `incubator_sessions` | - | R (own/monitored), I (own), U (completion columns) | R, I, U Active->Completed | R | all |
| `active_settings` | - | R, I, U (owner columns) | R, I, U | R | all |
| `sensor_readings` | - | R | R | R | all |
| `incubator_presets` | - | R | R | R | all |
| `incubation_ownership` | - | R (own sessions) | R | - | all |
| `incubation_memberships` | - | R (owner / self / invited email) | R | R (own row) | all |
| `incubation_results` | - | R (owner/monitor) | R | R | all |
| `incubation_notifications` | - | R (own rows) | R | R | all |
| `incubation_access_audit` | - | - | R | - | all |

Column-level `UPDATE` grants narrow the two writable tables:

- `incubator_sessions`: `status`, `end_date`, `eggs_hatched` only.
- `active_settings`: `egg_type`, `target_temperature`, `target_humidity`,
  `incubation_days` only. `owner_user_id` is not client-writable.

## Table detail

### `incubator_sessions`

| Command | Policy | Rule |
|---------|--------|------|
| INSERT | `incubator_sessions_insert` | `incubation_current_verified_email() IS NOT NULL AND owner_user_id = auth.uid()` |
| SELECT | `incubator_sessions_select` | `incubation_is_owner(id) OR incubation_is_active_monitor(id)` |
| UPDATE | `incubator_sessions_complete_owner` | `USING (incubation_is_owner(id) AND status = 'Active') WITH CHECK (incubation_is_owner(id) AND status = 'Completed')` |
| DELETE | none | no policy, no grant |

Direct `UPDATE` can only move an owned row from `Active` to `Completed` and can
only write the three completion columns. Reopening, rewriting species/count/start
date/temperature, or deleting a batch fails. Owner approval through
`shared_review_result` still completes the batch because the function is
`SECURITY DEFINER`.

### `active_settings`

| Command | Policy | Rule |
|---------|--------|------|
| SELECT | `active_settings_select_verified` | `incubation_current_verified_email() IS NOT NULL` |
| INSERT | `active_settings_insert_owner` | `owner_user_id = auth.uid() AND verified AND (incubation_is_active_session_owner() OR NOT incubation_has_active_session())` |
| UPDATE | `active_settings_update_owner` | `owner_user_id = auth.uid() AND verified` (both `USING` and `WITH CHECK`) |
| DELETE | none | no policy, no grant |

The `active_settings_singleton` unique index on `((1))` keeps at most one row.
Trigger `active_settings_assign_owner_trg` stamps `owner_user_id = auth.uid()`
on insert; `active_settings_lock_owner_trg` rejects changing it.

**Pending change (candidate, not applied):** the per-batch migration drops the
singleton and adds `session_id` + `active_settings_session_uidx`. SELECT becomes
`session_id IS NOT NULL AND incubation_can_read(session_id)`; INSERT/UPDATE
grants are revoked from `authenticated` and all settings writes move to the
`start_incubation` / `update_incubation_settings` RPCs.

### `sensor_readings`

| Command | Policy | Rule |
|---------|--------|------|
| SELECT | `sensor_readings_select_verified` | `incubation_current_verified_email() IS NOT NULL` |
| INSERT / UPDATE / DELETE | none | client grants revoked; writes are service-role only |

The trusted ingestion path is server-side. The client role keeps read-only
access.

### `incubator_presets`

| Command | Policy | Rule |
|---------|--------|------|
| SELECT | `incubator_presets_select_verified` | `incubation_current_verified_email() IS NOT NULL` |
| INSERT / UPDATE / DELETE | none | reference data; client writes revoked |

### `incubation_ownership`

| Command | Policy | Rule |
|---------|--------|------|
| SELECT | `incubation_ownership_select_owner` | `incubation_is_owner(session_id)` |
| INSERT / UPDATE / DELETE | none | rows are written by trigger/functions only |

### `incubation_memberships`

| Command | Policy | Rule |
|---------|--------|------|
| SELECT | `incubation_memberships_select_owner_or_member` | `incubation_is_owner(session_id) OR user_id = auth.uid() OR invitee_email = incubation_current_verified_email()` |
| INSERT / UPDATE / DELETE | none | lifecycle is RPC-only (invite / accept / revoke) |

### `incubation_results`

| Command | Policy | Rule |
|---------|--------|------|
| SELECT | `incubation_results_select_owner_or_monitor` | `incubation_can_read(session_id)` (owner or active monitor) |
| INSERT / UPDATE / DELETE | none | submission and review are RPC-only |

### `incubation_notifications`

| Command | Policy | Rule |
|---------|--------|------|
| SELECT | `incubation_notifications_select_recipient` | `recipient_user_id = auth.uid() AND verified` |
| INSERT / UPDATE / DELETE | none | emitted and updated by RPC / trigger only |

### `incubation_access_audit`

| Command | Policy | Rule |
|---------|--------|------|
| SELECT | `incubation_access_audit_select_owner` | `incubation_is_owner(session_id)` |
| INSERT / UPDATE / DELETE | none | written by `incubation_write_audit()` |

## RPC surface

All lifecycle writes run through `SECURITY DEFINER` functions that re-check
`auth.uid()` and the owner/monitor relationship. Callers need only `EXECUTE`;
the underlying tables grant `SELECT` only to `authenticated`.

| Function | Caller allowed | Effect |
|----------|----------------|--------|
| `shared_invite_monitor(session_id, email)` | owner | create/dedupe a pending monitor invitation; max 5 open |
| `shared_accept_invitation(membership_id)` | invited verified email | activate the membership |
| `shared_revoke_monitor(membership_id)` | owner | revoke a monitor |
| `shared_list_access(session_id)` | owner or active monitor | list owner/monitor access |
| `shared_submit_result(session_id, eggs_hatched)` | owner or active monitor | owner result is final (batch completed); monitor result stays `pending_owner_confirmation` |
| `shared_review_result(result_id, approve, note)` | owner | approve (batch completed) or return a provisional result |
| `shared_list_notifications(limit)` | recipient | list own notifications |
| `shared_mark_notification(id, state)` | recipient | set `unread` / `read` / `actioned` / `dismissed` on own row |

Helper functions used inside policies (`incubation_is_owner`,
`incubation_is_active_monitor`, `incubation_can_read`,
`incubation_current_verified_email`, `incubation_session_is_claimed`) are
executable by `authenticated`. Trigger and audit helpers are service-role only.
`incubation_has_active_session()` and `incubation_is_active_session_owner()`
currently retain the platform default `PUBLIC` execute; they return booleans
only and are used by the settings policies.

## Verification

- **Baseline reconstruction:** the reconstructed
  `20261107120000_shared_incubation_access.sql` was replayed in a rolled-back
  TEST transaction after dropping the SHARE-01 and December hardening objects.
  Columns, indexes, policies, triggers, function identities, table grants and
  function ACLs matched the captured pre-hardening catalog 7/7. The transaction
  ended in `ROLLBACK`; TEST data and the post-hardening policies were unchanged.
- **Full-chain replay:** baseline plus `20261130092600`, `20261202000001`,
  `20261203000000` and `20261203000100` replayed in a rolled-back TEST
  transaction matched the current TEST policies, table grants, column grants
  and 25 of 26 function ACLs. The only difference is the intentional
  `PUBLIC`/`anon`/`authenticated` `EXECUTE` revoke on
  `incubator_sessions_lock_owner()`.
- **Live matrix:** the 14-case owner/monitor/anonymous matrix in
  `docs/security/2026-12-03-test-owner-authorization.md` passed on TEST and left
  no persisted rows.
- **Captured state:** this document was generated from read-only catalog
  queries (`pg_policy`, `information_schema.role_table_grants`,
  `information_schema.role_column_grants`) after the hardening migrations.
- **Hosted Auth (read-only check 2026-12-03):** `GET /auth/v1/settings` on TEST
  reports `mailer_autoconfirm = false` (email confirmation required) and
  `external.anonymous_users = true` (anonymous sign-ins still enabled). The
  `auth.users` table holds 4 users: 1 confirmed, 1 anonymous. There is not yet
  a second confirmed account for monitor end-to-end testing.
- **Anonymous access audit (read-only, 2026-12-03):**
  `information_schema.role_table_grants` returns **no rows** for `anon` on the
  nine tables, and all 13 RLS policies target `authenticated` only. Anonymous
  callers therefore have no table read/write path, independent of the Auth
  sign-in setting.

## Deferred

- MAIN (`egg incubator`, `suopuhgtwyqkpupzvdng`) still runs the legacy anonymous
  profile. Do not apply this matrix, the baseline, or the December hardening
  migrations there without a separate backup/rollback plan and app rollout.
- Pending/superseded candidates `20261130100700_incubator_sessions_update_guard.sql`
  and `20261130120000_sec01_user_id_column.sql` are not part of the applied TEST
  chain. A bare `supabase db push` would include them and fail or add an unused
  column; apply the recorded TEST set explicitly.
