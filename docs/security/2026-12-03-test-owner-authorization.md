# TEST owner-only authorization — applied evidence (2026-12-03)

**Target:** `smarthatch-test` (`zbwntspdecnglicllwlw`) only.
**Git branch:** `cha-branch2`.
**Approval basis:** SHARE-01 v0.2 (design accepted 2026-11-07) + D32 owner/monitor
role assignment (2026-11-09), and the project owner's 2026-12-03 instruction that
final completion and approval are **owner-only**, with monitor provisional results.

MAIN (`egg incubator`, `suopuhgtwyqkpupzvdng`) was **not** modified.

## Applied migrations

| Order | File | Effect on TEST |
| --- | --- | --- |
| 0 | `20261107120000_shared_incubation_access.sql` | SHARE-01 baseline (owner/monitor model, 5 tables, functions, triggers, policies). Reconstructed from the live catalog on 2026-12-03; see below. |
| 1 | `20261202000001_sec04_session_completion_column_privileges.sql` | Revoked table-wide UPDATE; granted column UPDATE on `status`, `end_date`, `eggs_hatched` to `authenticated`. |
| 2 | `20261203000000_sec04_owner_completion_guard.sql` | Owner-only `Active → Completed` UPDATE policy; revoked client DELETE; created `active_settings_singleton`. |
| 3 | `20261203000100_sec01_authorization_hardening.sql` | Verified-email owner checks; owner-owned `active_settings`; verified-only reads of settings/readings/presets/notifications; revoked unused client writes on SHARE-01 tables. |

Applied in one `BEGIN … COMMIT` via `supabase db query --linked --project-ref zbwntspdecnglicllwlw`.

## Baseline reconstruction (2026-12-03)

`20261107120000_shared_incubation_access.sql` was reconstructed from the live
TEST catalog because the original file was never committed. It recreates:

- `incubator_sessions.owner_user_id`, the owner index and the
  one-active-batch-per-owner index;
- `incubation_ownership`, `incubation_memberships`, `incubation_results`,
  `incubation_notifications`, `incubation_access_audit` (columns, keys, checks,
  indexes);
- the 22 `incubation_*` / `shared_*` functions and their execute ACLs;
- the six triggers and the SHARE-01 RLS policies and grants.

Validation method: inside one `BEGIN … ROLLBACK` on TEST, the SHARE-01 and
December hardening objects were dropped, the baseline was replayed, and the
resulting catalog was compared with the captured pre-hardening catalog.

| Check | Result |
| --- | --- |
| columns (6 tables) | match |
| indexes (6 tables) | match |
| policies (6 tables) | match |
| triggers (6 tables) | match |
| function identities (22) | match |
| table grants (5 SHARE-01 tables) | match |
| function ACLs (22) | match |

The transaction ended with `ROLLBACK`; TEST data and the post-hardening
policies were unchanged. One deliberate tightening versus the observed TEST
state: `PUBLIC`/`anon` `EXECUTE` on the trigger function
`incubator_sessions_lock_owner()` is revoked in the reconstructed baseline.
Trigger functions do not need client `EXECUTE`.

A second rolled-back replay applied the full TEST chain (baseline plus
`20261130092600`, `20261202000001`, `20261203000000`, `20261203000100`). It
matched the current TEST policies, table grants, column grants and 25 of 26
function ACLs. The only difference is the same intentional
`incubator_sessions_lock_owner` `EXECUTE` tightening.

The applied TEST set is baseline + `20261130092600` + `20261202000001` +
`20261203000000` + `20261203000100`. Pending/superseded candidates
`20261130100700_incubator_sessions_update_guard.sql` (bare `DROP POLICY`,
never applied) and `20261130120000_sec01_user_id_column.sql` (unused `user_id`)
are not part of that set; a bare `supabase db push` would include them.

## Before → after (TEST)

| Check | Before | After |
| --- | --- | --- |
| Session UPDATE policy | `incubation_is_owner(id)` only | `incubation_is_owner(id) AND status = 'Active'`, check `… AND status = 'Completed'` |
| Owner can rewrite `egg_type` during completion | **yes** | **no** (42501) |
| Owner can DELETE the batch | **yes** | **no** (42501) |
| Non-owner verified user can complete | no | no (0 rows) |
| Anonymous can complete | no | no (42501) |
| Owner can reopen `Completed → Active` | yes (owner UPDATE policy) | **no** (0 rows) |
| `active_settings` write | PUBLIC INSERT/UPDATE | verified **active-session owner** only |
| `active_settings` read | PUBLIC | verified only |
| `sensor_readings` read | PUBLIC | verified only |
| `incubator_presets` read | PUBLIC | verified only |
| `incubation_notifications` read | any recipient uid | verified recipient only |
| Owner verification | not required | confirmed email required |

## Verification matrix (live TEST, rollback-only transactions)

| # | Actor / action | Result |
| --- | --- | --- |
| 1 | Verified owner completes Active batch | **1 row completed** |
| 2 | Non-owner verified user completes | **0 rows** |
| 3 | Anonymous completes | **denied (42501)** |
| 4 | Owner rewrites `egg_type` | **denied (42501)** |
| 5 | Owner deletes the batch | **denied (42501)** |
| 6 | Owner reopens Completed → Active | **0 rows** |
| 7 | Owner inserts `active_settings` (no owner field sent) | **owner auto-assigned** |
| 8 | Non-owner verified user inserts `active_settings` while a batch is active | **denied (RLS)** |
| 9 | Monitor submits a provisional result | **`pending_owner_confirmation`; session stays `Active`** |
| 10 | Monitor approves its own provisional result | **denied (`not_authorized`)** |
| 11 | Owner approves the monitor result | **result `approved`; session `Completed`; `eggs_hatched` copied** |
| 12 | Owner starts a new batch after completion | **new Active row; `owner_user_id` auto-assigned; ownership row created** |
| 13 | Verified user reads presets/readings | **visible** |
| 14 | Unverified user reads presets/readings | **0 rows** |

All cases ran inside `BEGIN … ROLLBACK`; no test data persisted.

## Scope decisions (2026-12-03)

- **Monitor authorization is accepted at the RPC/database level.** The matrix
  cases above cover provisional submission, monitor approval denial, and owner
  approval completing the batch. Monitor UI implementation and UI E2E are
  tracked separately and are not a blocker for backend authorization closure.
- **Hosted anonymous sign-ins stay enabled for now.** This is an explicit
  project decision, not a security control. Anonymous access is still denied by
  RLS: a read-only audit found zero table grants for `anon` and all 13 policies
  target `authenticated` only. Do not change the Auth setting without separate
  approval.
- **Synthetic TEST accounts were not created.** They require explicit approval
  and must be stored only in a Git-ignored local file.

One matrix gap remains to be tested explicitly before closure: **a monitor
cannot complete a session** (the owner-completion UPDATE policy is owner-only,
but the denial has not been exercised as its own case).

## Not done / remaining

1. **MAIN is unchanged.** The owner model is TEST-only until a separate,
   explicitly scoped production change with backup/rollback.
2. **SHARE-01 baseline is now reconstructed and validated.** The file is in
   the repository and the rolled-back replay matched 7/7. Full migration
   reproducibility still requires deciding what to do with the pending
   candidates `20261130100700` and `20261130120000` before a bare
   `supabase db push` can run cleanly.
3. **`20261130120000_sec01_user_id_column.sql` is superseded.** It adds
   `user_id`; the approved model uses `owner_user_id`. It is marked DO NOT APPLY.
4. **App-side owner filter is deferred.** `completeSession()` still filters only
   `id + status = 'Active'`; TEST RLS now enforces ownership, so a non-owner gets
   `SessionNotActiveException`. Adding `.eq('owner_user_id', user.id)` in Dart
   must wait until the column exists on MAIN, or MAIN builds would break.
5. **Hosted Auth settings** (anonymous sign-ins off, email confirmations on) are
   dashboard-only and were not changed. A read-only `GET /auth/v1/settings`
   check on 2026-12-03 shows `mailer_autoconfirm = false` (confirmation
   required) but `external.anonymous_users = true` (anonymous sign-ins still
   enabled). This is an explicit project decision for now; do not change it
   without separate approval. TEST has 4 Auth users (1 confirmed, 1 anonymous);
   monitor E2E needs a second confirmed account, which has not been created.
6. **One-active rule on TEST is per-owner** (`incubator_sessions_single_active_per_owner`),
   not global. This is consistent with multiple incubators but should be an
   explicit decision before a single-unit production rollout.

## Issue impact

- **#51 (SEC-04):** closed after PR #72 merged. The completion guard,
  column-level protection, no-DELETE posture and `active_settings` singleton
  are enforced on TEST; CI is green. MAIN rollout remains deferred.
- **#48 (SEC-01):** the TEST authorization matrix now matches owner-only
  completion, monitor provisional results, and anonymous/unverified denial. The
  baseline is in the repo and the per-table matrix is recorded in
  `docs/security/RLS-POLICY-MATRIX.md`. Keep the issue open until the live
  Flutter path is exercised end-to-end against TEST, hosted Auth settings are
  confirmed, and MAIN has a scoped plan.
