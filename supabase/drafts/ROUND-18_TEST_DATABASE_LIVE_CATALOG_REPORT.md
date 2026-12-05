# ROUND-18 — Test Database Live Catalog Inspection (Authorized Read-Only)
## smarthatch-test (`zbwntspdecngnicllwlw`) — fresh catalog observation

Date: 2026-11-26 · Round: 18 · Type: authorized read-only catalog inspection (single transaction, rolled back)

---

## 1. Executive verdict

**TEST DATABASE CATALOG VERIFIED — NINE TABLES CONFIRMED.**

The user's "nine tables" understanding is **correct**. The test database currently has **9 base tables** (all `public`, all ordinary, all RLS-enabled), **18 RLS policies**, and **23 functions** — directly confirming both the user's claim and the figures in `09_test_target_proposal.md:43` ("per-session schema … 18 policies, 23 function bodies").

The October-30 catalog (4 tables / 13 policies / 0 functions) was an **outdated snapshot**. The test database has since been migrated to a **per-session schema** (the `incubation_*` objects). This is a different design from the migration package's machine-centric (incubator-level) design — exactly the incompatibility `09` Option B already flagged.

The observation was performed in a **read-only transaction that was rolled back** (`transaction_read_only = "on"`). The main project (`suopuhgtwyqkpupzvdng`) was **never accessed**.

---

## 2. Confirmed project identity

| Field | Value |
|---|---|
| Project name | `smarthatch-test` |
| Project ref | `zbwntspdecngnicllwlw` |
| Region | `ap-northeast-1` |
| Status | `ACTIVE_HEALTHY` |
| PostgreSQL engine | 17 (17.11.0.003) |
| Linked | `false` |
| Connection method | `supabase db query --linked --project-ref zbwntspdecngnicllwlw` (Management API; `--project-ref` explicitly names the test ref) |
| Database name (current_database) | `postgres` |
| Database role (current_user) | `postgres` |

Identity was confirmed from `supabase projects list` (ref `zbwntspdecngnicllwlw` = "smarthatch-test") before querying. No credential, token, connection string, `.env`, or `.temp` contents were read or printed.

---

## 3. Exact observation timestamp

`2026-11-26T07:59:07.779Z` (server `current_timestamp`, timezone `UTC`). Read-only confirmation: `current_setting('transaction_read_only') = "on"`.

---

## 4. Table inventory (schema `public`; relation type `ordinary`; RLS enabled; RLS NOT forced)

| # | Table | Relation type | RLS enabled | RLS forced | Owner |
|---|---|---|---|---|---|
| 1 | `active_settings` | ordinary | true | false | postgres |
| 2 | `incubation_access_audit` | ordinary | true | false | postgres |
| 3 | `incubation_memberships` | ordinary | true | false | postgres |
| 4 | `incubation_notifications` | ordinary | true | false | postgres |
| 5 | `incubation_ownership` | ordinary | true | false | postgres |
| 6 | `incubation_results` | ordinary | true | false | postgres |
| 7 | `incubator_presets` | ordinary | true | false | postgres |
| 8 | `incubator_sessions` | ordinary | true | false | postgres |
| 9 | `sensor_readings` | ordinary | true | false | postgres |

## 5. Table counts

| Schema | Base + partitioned tables |
|---|---|
| `public` | **9** |
| `private` | 0 |
| **Overall** | **9** |

No views, materialized views, or sequences were counted as tables (the query filtered `relkind IN ('r','p')` only).

---

## 6. Policy inventory and counts

**18 policies** (all `public`, all `PERMISSIVE`):

| Table | Policy | Cmd | Roles |
|---|---|---|---|
| `active_settings` | Anyone can insert active settings | INSERT | public |
| `active_settings` | Anyone can read active settings | SELECT | public |
| `active_settings` | Anyone can update active settings | UPDATE | public |
| `active_settings` | Authenticated users can insert settings | INSERT | authenticated |
| `active_settings` | Authenticated users can read settings | SELECT | authenticated |
| `active_settings` | Authenticated users can update settings | UPDATE | authenticated |
| `incubation_access_audit` | incubation_access_audit_select_owner | SELECT | authenticated |
| `incubation_memberships` | incubation_memberships_select_owner_or_member | SELECT | authenticated |
| `incubation_notifications` | incubation_notifications_select_recipient | SELECT | authenticated |
| `incubation_ownership` | incubation_ownership_select_owner | SELECT | authenticated |
| `incubation_results` | incubation_results_select_owner_or_monitor | SELECT | authenticated |
| `incubator_presets` | Anyone can read presets | SELECT | public |
| `incubator_sessions` | incubator_sessions_delete_owner | DELETE | authenticated |
| `incubator_sessions` | incubator_sessions_insert | INSERT | authenticated |
| `incubator_sessions` | incubator_sessions_select | SELECT | authenticated |
| `incubator_sessions` | incubator_sessions_update_owner | UPDATE | authenticated |
| `sensor_readings` | Anyone can insert sensor readings | INSERT | public |
| `sensor_readings` | Anyone can read sensor readings | SELECT | public |

Counts: `public` = 18 · `private` = 0 · **overall = 18**.

---

## 7. Function inventory and counts

**23 functions** (all `public`, `prokind = 'f'`; 0 procedures, 0 aggregates). Security-definer marked.

| Function | Signature | Result | SECURITY DEFINER |
|---|---|---|---|
| `incubation_can_read` | (p_session_id bigint) | boolean | yes |
| `incubation_current_verified_email` | () | text | yes |
| `incubation_emit_notification` | (p_recipient_user_id uuid, p_session_id bigint, p_type text, p_payload jsonb, p_dedupe_key text) | void | yes |
| `incubation_is_active_monitor` | (p_session_id bigint) | boolean | yes |
| `incubation_is_owner` | (p_session_id bigint) | boolean | yes |
| `incubation_membership_summary` | (p_membership incubation_memberships) | jsonb | no |
| `incubation_memberships_enforce_limit` | () | trigger | yes |
| `incubation_memberships_normalize_email` | () | trigger | no |
| `incubation_results_apply_approval` | () | trigger | yes |
| `incubation_session_is_claimed` | (p_session_id bigint) | boolean | yes |
| `incubation_sessions_assign_owner` | () | trigger | yes |
| `incubation_sessions_register_owner` | () | trigger | yes |
| `incubation_write_audit` | (p_session_id bigint, p_action text, p_target_user_id uuid, p_detail jsonb) | void | yes |
| `incubator_sessions_lock_owner` | () | trigger | no |
| `rls_auto_enable` | () | event_trigger | yes |
| `shared_accept_invitation` | (p_membership_id uuid) | jsonb | yes |
| `shared_invite_monitor` | (p_session_id bigint, p_email text) | jsonb | yes |
| `shared_list_access` | (p_session_id bigint) | jsonb | yes |
| `shared_list_notifications` | (p_limit integer) | jsonb | yes |
| `shared_mark_notification` | (p_notification_id uuid, p_state text) | jsonb | yes |
| `shared_review_result` | (p_result_id uuid, p_approve boolean, p_note text) | jsonb | yes |
| `shared_revoke_monitor` | (p_membership_id uuid) | jsonb | yes |
| `shared_submit_result` | (p_session_id bigint, p_eggs_hatched integer) | jsonb | yes |

Counts: `public` functions = 23 · procedures = 0 · aggregates = 0 · `private` = 0.

---

## 8. Comparison with the October 30 catalog

| Measure | Oct 30 catalog | Nov 26 (this observation) |
|---|---|---|
| Base tables | 4 | **9** |
| RLS policies | 13 | **18** |
| Public functions | 0 (+1 event-trigger helper) | **23** |
| `supabase_migrations` schema | absent | **absent** (`false`) |

**Difference explanation (evidence-based, not assumed):** the test database gained a **per-session schema** — five `incubation_*` tables (`incubation_access_audit`, `incubation_memberships`, `incubation_notifications`, `incubation_ownership`, `incubation_results`), five corresponding scoped policies, and the four legacy `incubator_sessions` policies were replaced by four session-scoped policies (`*_delete_owner`, `*_insert`, `*_select`, `*_update_owner`). Net policies 13 → 18. Functions 0 → 23. The exact change window is **not documented locally**; the current state is now directly observed.

---

## 9. Analysis of the 18-policy / 23-function discrepancy

The `09_test_target_proposal.md:43` claim (18 policies / 23 function bodies, "per-session schema") is **CONFIRMED ACCURATE** against the live catalog. The October LIVE-VERIFIED catalog (13 policies / 0 functions) described an **earlier state** of the test database. The discrepancy is therefore **a dated-snapshot difference, not a contradiction**:

- The test project was migrated to a per-session schema at some point after 2026-10-30.
- Round-16/17 incorrectly treated the October catalog as current; this observation corrects that.
- `09` was right; the older catalog was stale.

---

## 10. Is the nine-table claim verified or contradicted?

**VERIFIED.** Nine base tables exist, and they belong to the **test project** (`smarthatch-test`, `zbwntspdecngnicllwlw`). The nine names are listed in §4.

---

## 11. Migration-package coverage implications

The nine tables split into two groups with different relationships to the `db-v1-machine-centric` package:

- **4 legacy tables** — `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings` — are the tables the migration package **transforms** (its `01_migration.sql` adds `incubator_id`/`owner_user_id` to sessions and re-gates the rest).
- **5 per-session `incubation_*` tables** — `incubation_memberships` (keyed to `session_id`), `incubation_ownership`, `incubation_results`, `incubation_access_audit`, `incubation_notifications` — are a **per-session design**, which is **incompatible with** the package's **machine-centric (incubator-level)** design. The package's own `incubation_memberships`/`incubation_ownership` are keyed to `incubator_id`, not `session_id`.

This confirms `09` Option B: applying the machine-centric migration to `smarthatch-test` **would require dropping/absorbing the per-session schema**. It also confirms the package is a **targeted schema/security migration of the legacy tables**, **not** a promotion of the nine test tables as-is.

---

## 12. Exact SQL statements executed

One read-only catalog query (equivalent to the required skeleton), run via `supabase db query --linked --project-ref zbwntspdecngnicllwlw --file … --output json`:

```sql
BEGIN TRANSACTION READ ONLY;
SELECT jsonb_build_object(
  'observed_at', to_char(now(), 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'database_name', current_database(),
  'database_role', current_user,
  'transaction_read_only', current_setting('transaction_read_only'),
  'server_timezone', current_setting('TimeZone'),
  'supabase_migrations_present', (to_regnamespace('supabase_migrations') IS NOT NULL),
  'tables', (SELECT … FROM pg_class c JOIN pg_namespace n … WHERE n.nspname IN ('public','private') AND c.relkind IN ('r','p')),
  'table_count_public', … , 'table_count_private', …,
  'policies', (SELECT … FROM pg_policies WHERE schemaname IN ('public','private')),
  'policy_count_public', … , 'policy_count_private', …,
  'functions', (SELECT … FROM pg_proc p JOIN pg_namespace n … WHERE n.nspname IN ('public','private')),
  'function_count_public', … , 'procedure_count_public', … , 'aggregate_count_public', … , 'function_count_private', …
) AS catalog;
ROLLBACK;
```

Only `SELECT` against `pg_class`/`pg_namespace`/`pg_policies`/`pg_proc` (system catalogs) and `current_setting` were run. No INSERT/UPDATE/DELETE/DDL/GRANT/REVOKE.

---

## 13. Read-only and rollback confirmation

`transaction_read_only = "on"` was returned in the result. The transaction was terminated with `ROLLBACK`. No write of any kind was performed. The only additional CLI side effect was the CLI's own "Initialising login role…" log line (same as prior authorized audits); no schema/data/auth change was made.

---

## 14. Main project never accessed

Confirmed **NO** access to `suopuhgtwyqkpupzvdng` (`egg incubator`). The only SQL command used `--project-ref zbwntspdecngnicllwlw` (test ref). `supabase projects list` (a read-only account metadata listing) showed all three projects but no query, SQL, or inspection was directed at the main project.

---

## 15. Errors, limitations, and unresolved questions

- **CLI notice:** the CLI emitted "A new version of Supabase CLI is available (v3.4.0)" and "Initialising login role…" (stderr) — the latter is the standard Management-API connection setup, not a schema change. The CLI also wrapped output with a standard "untrusted data" warning; no instructions appeared in the database data (catalog metadata only).
- **Unresolved:** the exact date/authorization of the test project's per-session migration is not recorded locally; only its current state is now established.
- **Not inspected:** column-level details, constraints/indexes (beyond the table list), `auth.users` counts, and row contents — outside this round's authorized scope.
- No errors occurred; the query returned cleanly.

---

## Final confirmation

- Read-only transaction and rollback: **CONFIRMED** (`transaction_read_only = "on"`, `ROLLBACK`).
- Main project access: **NONE**.
- Writes / migrations / backups / fixtures / schema changes: **NONE**.
- Credential/secret/`.env`/`.temp` content inspection: **NONE**.
- File modifications: only this report (and a temporary catalog SQL in the session temp dir).
- Git operations: **NONE**.

**STOP** — no scratch initialization, backup, restore, migration, or technical validation was performed or authorized by this round.
