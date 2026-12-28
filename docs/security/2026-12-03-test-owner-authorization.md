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
| 1 | `20261202000001_sec04_session_completion_column_privileges.sql` | Revoked table-wide UPDATE; granted column UPDATE on `status`, `end_date`, `eggs_hatched` to `authenticated`. |
| 2 | `20261203000000_sec04_owner_completion_guard.sql` | Owner-only `Active → Completed` UPDATE policy; revoked client DELETE; created `active_settings_singleton`. |
| 3 | `20261203000100_sec01_authorization_hardening.sql` | Verified-email owner checks; owner-owned `active_settings`; verified-only reads of settings/readings/presets/notifications; revoked unused client writes on SHARE-01 tables. |

Applied in one `BEGIN … COMMIT` via `supabase db query --linked --project-ref zbwntspdecnglicllwlw`.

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

## Not done / remaining

1. **MAIN is unchanged.** The owner model is TEST-only until a separate,
   explicitly scoped production change with backup/rollback.
2. **SHARE-01 baseline is still missing from the repository.** TEST already had
   `20261107120000_shared_incubation_access.sql` applied (5 tables, functions,
   triggers, policies) and it was not preserved in this checkout. The new
   hardening migration therefore depends on that baseline. A `pg_dump`-based
   reconciliation is still required for full migration reproducibility.
3. **`20261130120000_sec01_user_id_column.sql` is superseded.** It adds
   `user_id`; the approved model uses `owner_user_id`. It is marked DO NOT APPLY.
4. **App-side owner filter is deferred.** `completeSession()` still filters only
   `id + status = 'Active'`; TEST RLS now enforces ownership, so a non-owner gets
   `SessionNotActiveException`. Adding `.eq('owner_user_id', user.id)` in Dart
   must wait until the column exists on MAIN, or MAIN builds would break.
5. **Hosted Auth settings** (anonymous sign-ins off, email confirmations on) are
   dashboard-only and were not changed.
6. **One-active rule on TEST is per-owner** (`incubator_sessions_single_active_per_owner`),
   not global. This is consistent with multiple incubators but should be an
   explicit decision before a single-unit production rollout.

## Issue impact

- **#51 (SEC-04):** the completion guard, column-level protection, no-DELETE
  posture and `active_settings` singleton are now enforced on TEST. Remaining
  before closure: MAIN rollout decision, CI green, and the missing baseline
  capture.
- **#48 (SEC-01):** the TEST authorization matrix now matches owner-only
  completion, monitor provisional results, and anonymous/unverified denial.
  Keep the issue open until the SHARE-01 baseline is in the repo, MAIN has a
  scoped plan, and the live Flutter path is exercised end-to-end.
