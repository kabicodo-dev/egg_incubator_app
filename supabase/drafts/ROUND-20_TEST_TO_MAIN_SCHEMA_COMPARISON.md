# ROUND-20 — Test-to-Main Schema Comparison (Authorized Read-Only)
## Live metadata inventory of `smarthatch-test` vs `egg incubator`

Date: 2026-11-26 · Round: 20 · Type: authorized read-only two-project schema inspection (rolled back)

---

## 1. Executive verdict

**BOTH SCHEMAS VERIFIED — COMPARISON COMPLETE.**

Both projects were inspected live (read-only transactions, rolled back) with full table/column/constraint/index/policy/function/trigger metadata:

- **MAIN (`egg incubator`) = pure legacy schema** — 4 tables, 22 columns, 4 primary keys, 5 indexes (incl. the **global** `incubator_sessions_single_active`), 13 policies, **0 functions, 0 triggers**. It **has** the `supabase_migrations` schema. (This confirms the October catalog was still current.)
- **TEST (`smarthatch-test`) = per-session evolved schema** — 9 tables, 62 columns, 29 constraints, 19 indexes (incl. the **per-owner** `incubator_sessions_single_active_per_owner`), 18 policies, **23 functions, 9 triggers**. It has **no** `supabase_migrations`.

The decisive structural findings:

1. The **4 legacy tables are identical** between TEST and MAIN, **except** `incubator_sessions`: TEST adds `owner_user_id` and a **per-owner** unique index; MAIN has neither and instead has the **global** single-active index.
2. The **5 `incubation_*` tables exist only in TEST**, and they are **session-keyed** (`session_id`), not incubator-keyed.
3. The machine-centric package's `incubation_memberships` is keyed to **`incubator_id`** — matching **neither** TEST (`session_id`) **nor** MAIN (table absent). The package therefore does not reproduce either live schema exactly; it is a **third, machine-centric design**.

---

## 2. Project identity and observation timestamps

| Project | Ref | Observed at (UTC) | DB name | role | `supabase_migrations` |
|---|---|---|---|---|---|
| TEST `smarthatch-test` | `zbwntspdecngnicllwlw` | `2026-11-26T08:26:39.206Z` | `postgres` | `postgres` | **absent** |
| MAIN `egg incubator` | `suopuhgtwyqkpupzvdng` | `2026-11-26T08:26:56.601Z` | `postgres` | `postgres` | **present** |

Both were queried via `supabase db query --linked --project-ref <ref> --file … --output json`, each inside `BEGIN TRANSACTION READ ONLY … ROLLBACK`. `transaction_read_only = "on"` was confirmed in both results.

---

## 3. TEST schema inventory (9 tables, 62 columns)

**Tables** (all `public`, RLS enabled, not forced): `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings`, `incubation_access_audit`, `incubation_memberships`, `incubation_notifications`, `incubation_ownership`, `incubation_results`.

**Key structural facts (per-session):**

- `incubator_sessions` has `owner_user_id uuid` (nullable) + indexes `incubator_sessions_owner_idx` and **`incubator_sessions_single_active_per_owner` (UNIQUE on `owner_user_id` WHERE status='Active')** — i.e. the **per-owner** single-active model, not global.
- `incubation_memberships` is keyed to **`session_id`** (FK → `incubator_sessions` ON DELETE CASCADE): columns `id uuid`, `session_id bigint NOT NULL`, `invitee_email text NOT NULL`, `user_id uuid`, `role text NOT NULL CHECK (role='monitor')`, `status`, `invited_by uuid NOT NULL`, `invited_at`, `accepted_at`, `revoked_at`, `revoked_by`, `expires_at timestamptz NOT NULL DEFAULT now()+7 days`. Note: **`role` is restricted to `'monitor'` only** — there is no `owner` role in the test membership.
- `incubation_ownership`: `session_id bigint PK` → `owner_user_id uuid NOT NULL` (ownership = session → creator, provenance).
- `incubation_results`, `incubation_access_audit`, `incubation_notifications`: all session-keyed with the expected audit/notification/result fields.
- **23 functions** (all `public`; `rls_auto_enable` event trigger + 22 SECURITY DEFINER/trigger helpers), **9 triggers** on `incubation_memberships`, `incubation_results`, `incubator_sessions`.

Full column/constraint/index/policy/function/trigger details were captured (see §10 query); the comparison highlights are in §5.

---

## 4. MAIN schema inventory (4 tables, 22 columns)

**Tables** (all `public`, RLS enabled, not forced): `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings`.

- `incubator_sessions`: **no `owner_user_id`**, no per-owner index; has **`incubator_sessions_single_active` (UNIQUE on `status` WHERE status='Active')** — the **global** single-active index.
- 4 primary keys only (no FKs, no CHECKs, no functions, no triggers).
- 13 permissive legacy policies (the original open policies).
- `supabase_migrations` schema **present**.

MAIN's catalog matches the October 27, 2026 historical inventory exactly — the main database has **not** changed.

---

## 5. Source-to-destination comparison (TEST vs MAIN)

| Object | TEST | MAIN | Difference | Compatibility impact |
|---|---|---|---|---|
| `active_settings` | 5 cols, PK | 5 cols, PK | **identical** | None |
| `incubator_presets` | 5 cols, PK | 5 cols, PK | **identical** | None |
| `sensor_readings` | 4 cols, PK | 4 cols, PK | **identical** | None |
| `incubator_sessions` | + `owner_user_id`; per-owner unique idx | no `owner_user_id`; **global** unique idx | **differs** (ownership + single-active model) | High — conflicting single-active semantics |
| `incubation_memberships` | session-keyed (9→12 cols) | **absent** | TEST-only | High — membership model |
| `incubation_ownership` | session→owner | **absent** | TEST-only | Medium |
| `incubation_results` | session-keyed | **absent** | TEST-only | Medium |
| `incubation_access_audit` | session-keyed | **absent** | TEST-only | Medium |
| `incubation_notifications` | session-keyed | **absent** | TEST-only | Medium |
| Functions (23) | present | **absent** | TEST-only | High |
| Triggers (9) | present | **absent** | TEST-only | High |
| `supabase_migrations` | absent | present | differs | Guard A relevance |

**Objects only in TEST:** 5 `incubation_*` tables, `incubator_sessions.owner_user_id`, per-owner index, 23 functions, 9 triggers.
**Objects only in MAIN:** the global `incubator_sessions_single_active` index; `supabase_migrations` schema.
**Differing between both:** `incubator_sessions` (ownership column + single-active model).

---

## 6. Package compatibility assessment (vs both live schemas)

| Package object | vs TEST | vs MAIN |
|---|---|---|
| `incubators` (new) | **absent in TEST** → would be created | absent in MAIN → would be created |
| `incubation_memberships` keyed `incubator_id` | **incompatible** (TEST keyed `session_id`) | absent in MAIN (package creates it) |
| `incubation_ownership` (session→owner) | **compatible** (both session-keyed) | absent in MAIN |
| `incubation_results` (session-keyed) | **compatible** (both session-keyed) | absent in MAIN |
| `incubation_access_audit` (session-keyed) | **compatible** (both session-keyed) | absent in MAIN |
| `incubation_notifications` (session-keyed) | **compatible** (both session-keyed) | absent in MAIN |
| `incubator_sessions.incubator_id` FK | TEST has no `incubator_id` | MAIN has no `incubator_id` |
| single-active model | package keeps **global** (guard D/D2) | MAIN = global (matches) · TEST = per-owner (conflicts) |

**Conclusion:** the package's assumptions match **MAIN** for the legacy baseline and global index, but match **TEST** for the four session-keyed `incubation_*` tables — **and match neither** for `incubation_memberships` (its `incubator_id` key and `owner`+`monitor` role are a new design). The package also introduces the `incubators` table that exists in neither. The package is therefore a **machine-centric redesign**, not a reproduction of the test schema.

---

## 7. Data preservation and dependency risks

- **Legacy tables (both projects):** identical; a migration can carry all existing rows.
- **`incubator_sessions` single-active model:** TEST uses per-owner uniqueness; MAIN/package use global. Preserving TEST data while adopting the package would require dropping the per-owner index (its `WHERE status='Active'` predicate on `owner_user_id` could conflict with the global index if multiple owners had active rows).
- **Membership:** TEST's per-session memberships (monitor-only, `session_id`-keyed) do **not** map to the package's incubator-level memberships; a transform step is unavoidable and is not provided by the package.
- **Function/trigger dependencies:** TEST's 23 functions/9 triggers reference the per-session model; adopting the package's `incubator_id` model would orphan or require rewriting many of them (the package's `07` doc lists these as F-2/F-8/F-10 deviations).

---

## 8. Options A / B / C implications (no selection made)

- **Option A (preserve per-session):** the live TEST schema already implements this. Promoting to MAIN would replay TEST's 5 `incubation_*` tables + 23 functions + 9 triggers + per-owner index onto MAIN's 4-table baseline. Risk: replaces MAIN's global single-active with per-owner; membership stays session-level.
- **Option B (adopt machine-centric):** the package's design. Requires transforming TEST's session-keyed membership into `incubator_id`-keyed membership, and removing the per-owner index in favor of global. Data transform not provided.
- **Option C (hybrid):** retain session-level records while adding incubator-level access. The package is already partially hybrid (session-keyed results/audit/notifications/ownership + incubator-level membership), but it does **not** preserve TEST's session-level membership, so a true hybrid needs a **redesigned** migration.

---

## 9. Recommended next step

1. **Decide the architecture** (per-session vs machine-centric vs hybrid). This is now a concrete, evidence-based decision — the live schemas are fully characterized.
2. **Resolve the `incubation_memberships` divergence** (session-level vs incubator-level) and the **single-active model** (per-owner vs global) explicitly, since these are the only two structurally incompatible areas.
3. **Do not reuse the current package as-is** for either project: it reproduces neither live schema and is missing the test-data transform.
4. Any future live inspection/write against either project remains **separately authorized**; this round authorized read-only catalogs only.

---

## 10. Exact queries executed

One read-only catalog query per project (equivalent to the skeleton), each `BEGIN TRANSACTION READ ONLY … ROLLBACK`:

```sql
SELECT jsonb_build_object(
  'observed_at', to_char(now(),…), 'database_name', current_database(),
  'database_role', current_user, 'transaction_read_only', current_setting('transaction_read_only'),
  'server_timezone', current_setting('TimeZone'),
  'supabase_migrations_present', (to_regnamespace('supabase_migrations') IS NOT NULL),
  'tables',    (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',c.relname,'relkind',c.relkind::text,'rls_enabled',c.relrowsecurity,'rls_forced',c.relforcerowsecurity,'owner',pg_get_userbyid(c.relowner)) ORDER BY n.nspname,c.relname),'[]') FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('public','private') AND c.relkind IN ('r','p')),
  'columns',   (SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.table_schema,x.table_name,x.ordinal_position),'[]') FROM (SELECT table_schema,table_name,column_name,ordinal_position,data_type,udt_name,is_nullable,column_default,is_identity,identity_generation,is_generated FROM information_schema.columns WHERE table_schema IN ('public','private')) x),
  'constraints',(SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'table',c.relname,'name',con.conname,'type',con.contype::text,'definition',pg_get_constraintdef(con.oid)) ORDER BY n.nspname,c.relname,con.conname),'[]') FROM pg_constraint con JOIN pg_class c ON c.oid=con.conrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('public','private')),
  'indexes',   (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',schemaname,'table',tablename,'name',indexname,'definition',indexdef) ORDER BY schemaname,tablename,indexname),'[]') FROM pg_indexes WHERE schemaname IN ('public','private')),
  'policies',  (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',schemaname,'table',tablename,'policy',policyname,'permissive',permissive,'roles',roles::text,'cmd',cmd) ORDER BY schemaname,tablename,policyname),'[]') FROM pg_policies WHERE schemaname IN ('public','private')),
  'functions', (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',n.nspname,'name',p.proname,'identity_args',pg_get_function_identity_arguments(p.oid),'result_type',pg_get_function_result(p.oid),'prokind',p.prokind::text,'security_definer',p.prosecdef) ORDER BY n.nspname,p.proname),'[]') FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('public','private')),
  'triggers',  (SELECT coalesce(jsonb_agg(jsonb_build_object('schema',event_object_schema,'table',event_object_table,'trigger',trigger_name,'event',event_manipulation,'timing',action_timing,'orientation',action_orientation,'statement',action_statement) ORDER BY event_object_schema,event_object_table,trigger_name),'[]') FROM information_schema.triggers WHERE event_object_schema IN ('public','private'))
) AS catalog;
```

Only SELECT against `pg_class`/`pg_namespace`/`pg_constraint`/`pg_indexes`/`pg_policies`/`pg_proc`/`information_schema.*` and `current_setting`. **No function bodies, no application data, no user records were retrieved.**

---

## 11. Read-only and rollback confirmation

Both transactions returned `transaction_read_only = "on"` and were terminated with `ROLLBACK`. No INSERT/UPDATE/DELETE/DDL/GRANT/REVOKE was executed. The only CLI side effect was the standard "Initialising login role…" log line.

---

## 12. Prohibited-operation confirmation (all avoided)

- Write operations / migrations / backups / restores / fixtures: **NONE**
- Docker / CLI / PostgreSQL service startup: **NONE** (only `supabase db query` Management-API reads)
- Credential / secret / `.env` / `.temp` content inspection: **NONE**
- Function-body retrieval: **NONE** (metadata only)
- Application-data extraction: **NONE**
- Project linking / config changes: **NONE**
- Git operations: **NONE**
- ZIP creation/modification: **NONE**
- File modifications: only this report (+ a temp catalog SQL in the session temp dir)

**STOP** — awaiting review. No migration/architecture decision was made on the user's behalf, and no write or further database operation was performed or authorized by this round.
