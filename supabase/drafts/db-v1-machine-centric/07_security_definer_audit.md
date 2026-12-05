# SECURITY DEFINER / RPC security audit — SmartHatch DB v1 (draft)

**Stage:** design review · **Basis:** verbatim `pg_get_functiondef` export from `smarthatch-test` (2026-11-25) reviewed line by line, then reconciled with the revised `01_migration.sql`. **No function was omitted.** Labels: **[1]** existing verified behavior · **[2]** proposed design · **[3]** team decision · **[4]** required implementation · **[5]** unverified assumption.

## 1. Complete function inventory (27 functions in the draft)

| # | Function | Purpose | Client-callable | `auth.uid()` | checks membership | role check | revoked/expired rejected | RLS bypass | `search_path` | EXECUTE |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `rls_auto_enable()` | event fn: auto `ENABLE RLS` on new public tables | no (event trigger only) | no | no | no | n/a | intentional (definer, DDL side-effect); **failure now ABORTS the DDL** (F-11) | `pg_catalog` | revoked from PUBLIC/anon/authenticated |
| 2 | `incubation_is_incubator_member(smallint)` | active-member predicate | authenticated (self-fact only) | **yes** | **yes** `status='active'` | no | **yes** (only `active` matches) | definer reads memberships (anti-recursion) | pinned | anon revoked |
| 3 | `incubation_is_incubator_owner(smallint)` | owner-role predicate | authenticated (self-fact only) | **yes** | **yes** | **yes** `role='owner'` | **yes** | as above | pinned | anon revoked |
| 4 | `incubation_is_owner(bigint)` | session → owner-role-of-its-incubator | authenticated | **yes** | **yes** | **yes** | **yes** | definer reads sessions+memberships (no recursion into sessions RLS) | pinned | anon revoked |
| 5 | `incubation_is_member(bigint)` | session → any active member | authenticated | **yes** | **yes** | no | **yes** | as #4 | pinned | anon revoked |
| 6 | `incubation_can_read(bigint)` | read predicate (= #5, legacy name) | authenticated | **yes** | **yes** | no | **yes** | as #4 | pinned | anon revoked |
| 7 | `incubation_is_active_monitor(bigint)` | monitor-role predicate | authenticated | **yes** | **yes** | **yes** `role='monitor'` | **yes** | as #4 | pinned | anon revoked |
| 8 | `incubation_current_verified_email()` | caller's own confirmed e-mail | authenticated | **yes** | n/a | n/a | requires `email_confirmed_at` | definer reads `auth.users` (own row only) | pinned | anon revoked |
| 9 | `incubation_session_is_claimed(bigint)` | provenance row exists? (**membership-scoped**, F-13) | authenticated | **yes (scope gate)** | **yes** (caller must be active member of the session's incubator) | no | **yes** | definer reads provenance | pinned | anon revoked |
| 10 | `incubation_membership_summary(membership)` | JSON projection for RPC responses | **internal only** | no | n/a | n/a | n/a | **not definer** | pinned | anon+authenticated revoked |
| 11 | `incubation_emit_notification(...)` | insert notification (dedupe) | **internal only** | via caller context | n/a | n/a | n/a | definer insert (no client INSERT policy) | pinned | anon+authenticated revoked |
| 12 | `incubation_write_audit(...)` | append audit row (`actor=auth.uid()`) | **internal only** | **yes** | n/a | n/a | n/a | definer insert (no client INSERT policy) | pinned | anon+authenticated revoked |
| 13 | `incubation_sessions_assign_owner()` | BEFORE INSERT provenance stamp (**always caller-derived**, F-12) | trigger only | **yes — overwrites any client-supplied owner_user_id** | n/a | n/a | n/a | definer (stamp only, not a gate) | pinned | revoked |
| 14 | `incubation_sessions_register_owner()` | AFTER INSERT provenance row | trigger only | via #13 | n/a | n/a | n/a | definer insert | pinned | revoked |
| 15 | `incubator_sessions_lock_owner()` | block `owner_user_id`/`incubator_id` changes | trigger only | n/a | n/a | n/a | n/a | none (non-definer) | **pinned in draft [fix]** | revoked (**PUBLIC grant from test removed [fix]**) |
| 16 | `incubation_memberships_normalize_email()` | lower/trim invite e-mail | trigger only | n/a | n/a | n/a | n/a | none (touches `NEW`) | pinned | revoked |
| 17 | `incubation_memberships_enforce_limit()` | max 5 open members per incubator | trigger only | n/a | n/a | n/a | n/a | definer (serialize + count) | pinned | revoked |
| 18 | `incubation_memberships_require_owner()` | **new:** never leave 0 active owners (**serializes on the incubators row first**, F-14) | trigger only | n/a | n/a | n/a | n/a | definer lock + count check | pinned | revoked |
| 19 | `incubation_results_apply_approval()` | approved result → complete session | trigger only | n/a | n/a | n/a | n/a | definer session UPDATE (post-authorization) | pinned | revoked |
| 20 | `shared_invite_monitor(smallint,text)` | owner invites a monitor | **authenticated** | **yes** | **yes** | **owner** | expiry lazily enforced; dedupe by open-email uidx | definer insert/update (by design) | pinned | anon revoked |
| 21 | `shared_revoke_monitor(uuid)` | owner revokes membership (**monitor-only target + incubators-row lock**, F-14) | **authenticated** | **yes** | **yes** | **owner** | idempotent for already-revoked; **non-monitor target → `invalid_target`** | definer update | pinned | anon revoked |
| 22 | `shared_accept_invitation(uuid)` | invitee accepts (**explicit non-anonymous rule**, F-12) | **authenticated** | **yes** | creates active | n/a (role fixed by row) | **anonymous → `anonymous_account_not_allowed`; confirmed e-mail required; expired rejected; unique conflict → `membership_conflict`** | definer update | pinned | anon revoked |
| 23 | `shared_list_access(smallint)` | member list, e-mails masked for non-owners | **authenticated** | **yes** | **yes** | none needed | **yes** | definer read | pinned | anon revoked |
| 24 | `shared_submit_result(bigint,integer)` | record hatch result (**session row lock + status recheck under lock + final-uidx backstop**, F-14) | **authenticated** | **yes** | **yes** | **owner [fix]** | status `Active` required *under the lock*; qty bound re-checked under lock | definer session UPDATE | pinned | anon revoked |
| 25 | `shared_review_result(uuid,boolean,text)` | owner approves/returns result | **authenticated** | **yes** | **yes** | **owner** | open-result state machine | definer updates | pinned | anon revoked |
| 26 | `shared_list_notifications(integer)` | recipient's notifications | **authenticated** | **yes** | recipient-scoped | n/a | n/a | definer read | pinned | anon revoked |
| 27 | `shared_mark_notification(uuid,text)` | recipient updates own row | **authenticated** | **yes** | recipient-scoped | n/a | n/a | definer update | pinned | anon revoked |

**Monitor-escalation check (approved §3):** every owner-capable RPC (#20, #21, #24, #25) begins with `incubation_is_incubator_owner` / `incubation_is_owner`, both of which require `role='owner' AND status='active'` for `auth.uid()`. A monitor calling them directly gets `not_authorized`. Direct table writes on memberships/results/audit/notifications have **no policies and no write grants**. Predicates accept only `status='active'`, so **revoked and expired memberships lose every path immediately**. Confirmed e-mail is required only where identity matters (#8, #22).

## 2. Findings fixed in the revised draft (vs. the test schema)

| ID | Finding (from the test schema) | Correction in `01_migration.sql` |
|---|---|---|
| F-1 | `shared_submit_result` let **monitors submit results** (write) and never compared `p_eggs_hatched` with `egg_quantity` | owner-role only + `invalid_quantity` when `> egg_quantity` + `invalid_state` unless session `Active` |
| F-2 | Access keys were per-session/per-creator → other phones saw nothing; invite/revoke keyed to session owner | incubator-level membership; all guards keyed to `incubator_id` |
| F-3 | `incubator_sessions_lock_owner()` had **no pinned `search_path`** and did not protect `incubator_id` | `SET search_path` added; `incubator_id` immutability added |
| F-4 | Test granted `PUBLIC`+`anon` EXECUTE on `lock_owner` | revoked |
| F-5 | `rls_auto_enable` had platform-default EXECUTE for `anon` | revoked (event triggers are invoked by the event system, never by clients) |
| F-6 | Client table grants on memberships/results/ownership included INSERT/UPDATE/DELETE (RLS-only protection) | grants narrowed to SELECT (ownership: none) — defense in depth |
| F-7 | `sensor_readings` client INSERT/UPDATE/DELETE grants + open policies in **both** projects | policies removed for clients; write grants revoked; bridge must use `service_role` |
| F-8 | Audit rows with `session_id IS NULL` (incubator-level actions) would be invisible to an owner policy keyed on `session_id` | audit read policy keyed to incubator ownership instead |
| F-9 | No protection against revoking the **last** owner | new `incubation_memberships_require_owner()` trigger (approved §4) |
| F-10 | Membership `invited_by NOT NULL` conflicts with server-side provisioning; active members carried a 7-day `expires_at` | `invited_by` and `expires_at` nullable (documented deviations; expiry applies to pending invites only) |
| F-11 | `rls_auto_enable` **swallowed** RLS-enable failures (`RAISE LOG`) → a public table could silently be created unprotected | exception now re-raised (`RAISE EXCEPTION … FAILED to enable RLS`), aborting the triggering DDL; failure path covered by probes FAIL1/FAIL3 |
| F-12 | Provenance stamp was fill-if-null → a client could **supply another user's `owner_user_id`**; accept lacked an explicit anonymous rule and a duplicate-accept handler | `assign_owner` always overwrites with `auth.uid()` (NULL when no caller); `shared_accept_invitation` raises `anonymous_account_not_allowed` and `membership_conflict` |
| F-13 | `incubation_session_is_claimed` was an unscoped existence oracle for any authenticated caller | body scoped to the caller's active membership of the session's incubator (probes SCP-1…3) |
| F-14 | Concurrency: last-owner revocation race (two owners revoked concurrently → zero owners), `shared_submit_result` races could duplicate approved results, revoke had no monitor-only target check, membership changes were unserialized | `require_owner` + `shared_revoke_monitor` take the incubators-row `FOR UPDATE` lock before counting/changing; submit locks the session row and re-checks status under the lock; new unique `incubation_results_final_uidx`; revoke refuses non-monitor targets (`invalid_target`); probes CONC1…4, R4a/R4b. **Design assumes READ COMMITTED (PostgreSQL default) — verified only by CONC3 on the scratch target; NOT yet proven** |

## 3. Accepted residual behaviors **[3]**

- **Notifications are recipient-scoped only:** a *revoked* member can still read their own past notifications (approved §7 wording). Tighten later by AND-ing a membership predicate if undesired.
- **`incubation_current_verified_email` exposes nothing but the caller's own row** — anonymous callers get NULL (monitor invites simply don't match them).
- **Definer functions run as the function owner (`postgres`)** and therefore bypass table RLS *by design*; each one re-derives authorization from `auth.uid()` before acting — audited above, no path found where caller-supplied IDs are trusted as identity.
- **`ensure_rls` fires on every future `CREATE TABLE` in `public`** (approved behavior). **Revised by F-11:** a failure to enable RLS now **raises**, aborting the `CREATE TABLE` — a public table can no longer be created without RLS. (Earlier residual: failures logged only — no longer accepted.)
