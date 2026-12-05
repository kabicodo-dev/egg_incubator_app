# RLS / security test plan — SmartHatch DB v1 (draft)

**Status:** plan only — NOT authorized to execute anywhere yet. **Execution target: the approved scratch/clean test target selected in [09_test_target_proposal.md](09_test_target_proposal.md) FIRST** (production strictly last). `smarthatch-test` is **NOT** the target: it must not be reset, modified, or applied-to under this plan (its per-session schema and fixture rows stay untouched — see 09 for why a separate reviewed test-only variant would be required if ever chosen).

Labels: **[1]** verified · **[2]** proposed · **[3]** team decision · **[4]** implementation · **[5]** unverified.

## 0. Prerequisites

- Revised schema applied to the **approved scratch/test target** per [09_test_target_proposal.md](09_test_target_proposal.md) under explicit separate approval — never to `smarthatch-test` and never to production as a first attempt.
- Synthetic fixture set (test-only, cleaned up after): 1 incubator, owner A, owner B, monitor M, non-member N, revoked member R, expired invitation E, one Active session, one Completed session, settings row, ≥1 sensor row,1 pending result, 1 notification per user, audit rows.
- Clients under test: `anon` (no JWT), `authenticated` as each of A/B/M/N/R.
- Every test records: role, operation, expected result, actual result. Any deviation = STOP.

## 1. Table access matrix (per role × operation)

| # | Table · operation | anon | N (auth, non-member) | M (monitor) | R (revoked) | A/B (owner) |
|---|---|---|---|---|---|---|
| T1 | sessions SELECT | 0 rows | 0 rows | shared rows ✅ | 0 rows | shared rows ✅ |
| T2 | sessions INSERT (new batch) | denied `42501` | denied | denied | denied | ✅ allowed |
| T3 | sessions UPDATE (finish own/any) | denied | denied | denied | denied | ✅ allowed |
| T4 | sessions DELETE | denied | denied | denied | denied | **denied (no policy)** |
| T5 | memberships SELECT | denied | 0 rows | own row only | own row | all rows |
| T6 | memberships INSERT/UPDATE/DELETE direct | denied | denied | denied | denied | **denied (RPC only)** |
| T7 | audit SELECT | denied | 0 rows | 0 rows | 0 rows | all rows ✅ |
| T8 | audit INSERT direct | denied | denied | denied | denied | denied |
| T9 | notifications SELECT | 0 rows | 0 rows | own only | own only | own only |
| T10 | notifications UPDATE direct | denied | denied | denied | denied | denied |
| T11 | results SELECT | 0 rows | 0 rows | ✅ | 0 rows | ✅ |
| T12 | results INSERT/UPDATE/DELETE direct | denied | denied | denied | denied | denied |
| T13 | active_settings SELECT | 0 rows | 0 rows | ✅ | 0 rows | ✅ |
| T14 | active_settings UPDATE | denied | denied | denied | denied | ✅ |
| T15 | presets SELECT | 0 rows | 0 rows (member-only policy) | ✅ | 0 rows | ✅ |
| T16 | sensor_readings SELECT | 0 rows | 0 rows | ✅ | 0 rows | ✅ |
| T17 | sensor_readings INSERT/UPDATE/DELETE | denied (grant revoked too) | denied | denied | denied | denied |
| T18 | ownership SELECT direct | denied | denied | denied | denied | denied (definer-only) |
| T19 | incubators SELECT | 0 rows | 0 rows | ✅ | 0 rows | ✅ |

## 2. RPC abuse matrix (monitors must never gain owner privileges)

| # | Call | Caller | Expected |
|---|---|---|---|
| R1 | `shared_invite_monitor(1, 'x@y.z')` | M, N, anon | `not_authorized` |
| R2 | `shared_invite_monitor(1, 'x@y.z')` | A | creates pending invite |
| R3 | `shared_revoke_monitor(membership)` | M (someone else's), N | `not_authorized` |
| R4a | `shared_revoke_monitor(owner's membership)` | A | **`invalid_target`** — the RPC refuses any non-monitor target (review item 3) |
| R4b | direct SQL demotion/revocation of the LAST active owner (e.g. `service_role`) | admin | **`owner_count_required`** — serialized trigger backstop (see CONC3) |
| R5 | `shared_submit_result(id, n)` | M, N, anon | `not_authorized` (monitor path removed) |
| R6 | `shared_submit_result(id, egg_quantity+1)` | A | `invalid_quantity` |
| R7 | `shared_submit_result` on `Completed` session | A | `invalid_state` |
| R8 | `shared_review_result(id, …)` | M, N | `not_authorized` |
| R9 | `shared_accept_invitation` — anonymous caller | anon | `not_authorized` |
| R10 | `shared_accept_invitation` — unconfirmed e-mail | fresh account | `email_not_verified` |
| R11 | `shared_accept_invitation` — wrong e-mail | other verified account | `not_authorized` |
| R12 | `shared_accept_invitation` — expired | E | `invitation_expired` |
| R13 | `shared_accept_invitation` — replay after accept | A | idempotent `active` |
| R14 | `shared_list_access(1)` | M | ✅ list with **masked e-mails** (`x***@…`) |
| R15 | `shared_list_access(1)` | N, anon | `not_authorized` |
| R16 | `shared_list_notifications` / `shared_mark_notification(other's id)` | M marking A's row | `not_found` |
| R17 | After `revoke(R)`: any sessions SELECT as R | R | 0 rows |
| R18 | Concurrent second batch start (A and B race) | A, B | one wins, loser gets `23505` (global index) |

## 3. Structural probes (read-only queries)

- `pg_policies` = exactly 14; zero policies with `roles @> '{public}'` or `anon` on the four legacy tables; no `DELETE` policy on sessions.
- `pg_indexes`: `incubator_sessions_single_active` present; `…_per_owner` **absent**.
- `pg_proc`: every audited function has `search_path` in `proconfig`; `has_function_privilege` matrix matches `07_security_definer_audit.md`.
- Constraints valid; `active_settings_singleton` present.
- Cross-check with `03_post_migration_verification.sql`.

- Legacy-table ceilings: `has_table_privilege` must be **false** for `TRUNCATE` and (on sessions/settings) `DELETE` for `anon`+`authenticated`, and for `anon` SELECT/any-write on all four legacy tables — RLS never filters TRUNCATE (review item 1).
- `incubation_results_final_uidx` (unique approved-result backstop) present.
- `rls_auto_enable` function body contains `RAISE EXCEPTION` and NOT `RAISE LOG 'rls_auto_enable: failed'` (review item 5).
- Cross-check with `03_post_migration_verification.sql` (POST-6b/6c/6d assert all of the above mechanically).

## 4. Concurrency & failure-path probes (security review)

**Nothing in §4–§6 is proven until it has been executed on the separately approved scratch target (09) — every entry below is an expected result, not evidence.** Concurrency probes must run under the target's **actual** isolation level: record `SELECT current_setting('transaction_isolation')` at the start of every concurrency run (expected `read committed` — the PostgreSQL/Supabase default **[A — confirm at run time]**). The lock-then-count design in `incubation_memberships_require_owner` is safe under **READ COMMITTED** (the blocked trigger's `COUNT` is a *new statement* that takes a fresh snapshot only after the incubators-row `FOR UPDATE` is granted); under REPEATABLE READ it would not hold. **If the target reports any isolation level other than `read committed`, STOP and re-review before running CONC1–CONC4.**

| # | Scenario | Action | Expected |
|---|---|---|---|
| CONC1 | Concurrent result submission | Two simultaneous `shared_submit_result(A-session, n)` calls (two connections, owner A) | exactly **one** succeeds; the other fails `invalid_state` or `open_result_exists`; afterwards `count(*) WHERE status='approved'` = **1** |
| CONC2 | DB-level duplicate backstop | As `service_role` (RLS bypass), attempt a second `INSERT ... status='approved'` for the same session | unique violation on `incubation_results_final_uidx` (23505) — proves the index, not just logic |
| CONC3 | Concurrent direct-SQL owner removal (**kept per review**) | Two independent connections, each in its OWN transaction at the recorded isolation level: `BEGIN;` remove/demote a **different** one of the two active owners via direct SQL (e.g. as `service_role`), `COMMIT;` — started simultaneously | Final `SELECT count(*) FROM incubation_memberships WHERE incubator_id=1 AND role='owner' AND status='active'` is **never 0**: exactly one commit succeeds and the other raises `owner_count_required`, because the second transaction blocks on the incubators-row `FOR UPDATE` inside the trigger and then recounts against committed state. Evidence to record: isolation level, both outcomes, final count. **Unproven until executed on the scratch target.** |
| CONC4 | Review racing submit | `shared_review_result` (approve) and `shared_submit_result` run concurrently | one path completes the batch; the loser fails cleanly (`invalid_state`/`open_result_exists`); still exactly one approved result |
| FAIL1 | Event-trigger failure propagation | On the scratch target: create a probe event trigger whose function `RAISE EXCEPTION`, then `CREATE TABLE public._probe_x (id int)` | statement **errors** AND `to_regclass('public._probe_x') IS NULL` — proves an event-trigger exception aborts the DDL (the mechanism `rls_auto_enable` now uses). Drop probe objects afterwards |
| FAIL2 | Auto-RLS happy path | `CREATE TABLE public._rls_probe (id int);` then read `pg_class.relrowsecurity` | `true` (RLS enabled automatically); then `DROP TABLE public._rls_probe;` |
| FAIL3 | No-swallow body check | `pg_get_functiondef(public.rls_auto_enable())` | contains `RAISE EXCEPTION 'rls_auto_enable: FAILED to enable RLS…'`; contains no `RAISE LOG ... failed` |

## 5. Constraint & immutability probes (security review)

| # | Probe | Action (as owner/direct SQL on the scratch target) | Expected |
|---|---|---|---|
| CON-1 | Status vocabulary | INSERT/UPDATE session with `status='paused'` | check violation `incubator_sessions_status_valid` (23514) |
| CON-2 | Hatch upper bound | UPDATE `eggs_hatched = egg_quantity + 1` | 23514 `incubator_sessions_hatch_bounds` |
| CON-3 | Hatch lower bound | UPDATE `eggs_hatched = -1` | 23514 `incubator_sessions_hatch_bounds` |
| CON-4 | End before start | UPDATE `end_date < start_date` | 23514 `incubator_sessions_end_after_start` |
| CON-5 | Settings singleton | INSERT a second `active_settings` row | 23505 `active_settings_singleton` (also run the *concurrent first-write* variant from the app path) |
| CON-6 | Creator provenance immutable | owner session: `UPDATE incubator_sessions SET owner_user_id = <other uuid>` | exception `owner_user_id cannot be changed` |
| CON-7 | Incubator association immutable | `UPDATE incubator_sessions SET incubator_id = ...` | exception `incubator_id cannot be changed` |
| CON-8 | Provenance not client-assignable | authenticated INSERT with a *forged* `owner_user_id=<other uuid>` (as owner) | stored `owner_user_id` = **the caller's own uid**, forged value overwritten (review item 6); service-path insert stores NULL |
| CON-9 | Membership uniqueness | INSERT second `(incubator_id, user_id)` duplicate | 23505 `incubation_memberships_incubator_user_uidx` |
| CON-10 | Open-invite dedupe | second invite to the same open e-mail | `deduplicated: true` response (no error) |

## 6. Identity, scope & revoked-visibility probes (security review)

| # | Probe | Caller | Expected |
|---|---|---|---|
| ID-1 | `shared_accept_invitation` with no session | unauthenticated | `not_authorized` |
| ID-2 | `shared_accept_invitation` as a **signed-in anonymous** account | anonymous uid | **`anonymous_account_not_allowed`** (explicit non-anonymous rule, review item 4) |
| ID-3 | signed-in, e-mail **unconfirmed** | fresh account | `email_not_verified` |
| ID-4 | verified but **wrong e-mail** | other verified account | `not_authorized` |
| ID-5 | verified, correct e-mail | invited account | membership becomes `active` |
| ID-6 | replay accept | ID-5 caller | idempotent `active` |
| ID-7 | account already holds an active membership (unique conflict path) | prepared duplicate | clean **`membership_conflict`** (no raw 23505, review item 13) |
| SCP-1 | `incubation_session_is_claimed(existing_id)` | non-member N | **false** (membership-scoped — no out-of-scope existence oracle, review item 7) |
| SCP-2 | `incubation_session_is_claimed(existing_id)` | member M | reflects actual provenance for the member's incubator |
| SCP-3 | `incubation_session_is_claimed(nonexistent_id)` | member M | false — indistinguishable from "no provenance" |
| REV-1 | After `revoke(R)`: sessions / results / audit / settings / sensor / presets / incubators SELECT | R | **0 rows everywhere** |
| REV-2 | After `revoke(R)`: own notifications + own membership row | R | still visible — own-record scope only (**D-NOTIF accepted behavior**, confirm) |
| EXPIRED-1 | Expired invitation E: member-gated tables; then accept | E | 0 rows; `invitation_expired` |
| SVC-1 | `SET ROLE service_role` → INSERT a sensor reading | bridge path | **allowed** (positive path); delete it in cleanup |

## 7. Cleanup & evidence

- Fixtures are test-only: remove after the run (row counts to zero except schema); record every probe verbatim in a sanitized report — **no e-mail addresses, no UUIDs of real accounts, no keys in evidence files**.
- **[3]** Decide before any production probing: production-side probes are limited to *read-only* assertion scripts (`03_…`); write-path probes run **only on the approved scratch target** (09) and stay there permanently — `smarthatch-test` is never used for write probes under this plan.
