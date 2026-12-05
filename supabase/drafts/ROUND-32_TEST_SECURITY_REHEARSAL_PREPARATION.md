# ROUND-32 — SmartHatch TEST Security Rehearsal Preparation
## C-4-only implementation and test proposal: remove client INSERT on `sensor_readings`

Date: 2026-11-26 · Round: 32 (revised per review comments) · Type: local documentation and SQL proposal (no hosted access, no execution)
Target of the proposal: `public.sensor_readings` (TEST rehearsal first; MAIN later, separately authorized)
Status: **PROPOSAL ONLY — NOT EXECUTED — AWAITING GATE 1 REVIEW**

> **Revision note:** This version addresses the six review clarifications (column-level ACL inspection, grantor identity and execution role, snapshot-based rollback accuracy, TEST-specific dependencies, SELECT/INSERT test separation, strict C-4 scope preservation) and adds the final-review effective-privilege checks (role membership/inheritance and PUBLIC grants in §5.9, consolidated effective-privilege query in §5.10, SECURITY DEFINER path identification in §5.8, proof-of-denial in §8.F, and durable snapshot preservation in §6.4). The optional RLS-policy drop has been **removed** from the proposal.

---

## 1. Executive Summary

This round prepares a **C-4-only** change: revoke `INSERT` on `public.sensor_readings` from `anon` and `authenticated`, while preserving `SELECT` for the Flutter app. It does **not** touch the table schema, RLS policies, sequence grants, default privileges, or any other table.

**Verified local facts:**

- The app's only access to `sensor_readings` is a read: `SupabaseService.getLatestReading()` (`lib/services/supabase_service.dart:287–296`).
- The initial remote-schema migration grants `ALL` on the table to `anon` and `authenticated` (`supabase/migrations/20260929070513_remote_schema.sql:440–441`), and defines one `INSERT` and one `SELECT` policy (`:174`, `:190`).
- No later migration changes `sensor_readings` permissions; `20260929204930_remote_schema.sql` is empty, and `20261012090000_incubator_sessions_single_active.sql` touches only sessions.
- The local TEST catalog snapshot (2026-10-30) records the `sensor_readings` ACL as `{postgres=arwdDxtm/postgres, anon=arwdDxtm/postgres, authenticated=arwdDxtm/postgres, service_role=arwdDxtm/postgres}` — i.e. **grantor and owner were `postgres` at that time** (`docs/integration/cha-execution/2026-10-30-test-catalog.json:1315–1319`).
- Rounds 30–31 found no repository writer and no live activity in MAIN.

**Proposed change (two statements):**

```sql
REVOKE INSERT ON TABLE public.sensor_readings FROM anon;
REVOKE INSERT ON TABLE public.sensor_readings FROM authenticated;
```

**Clarification outcomes (summary):**

1. **Column ACLs:** cannot be confirmed from local evidence; the local catalog collected only `information_schema.table_privileges`. An explicit `pg_attribute.attacl` inspection is defined in §5.4 and must run at Gate 2. A conditional column-level revoke is provided.
2. **Grantor:** local TEST evidence points to `postgres`; current state must be re-verified. The revocation must be executed by the grantor, the table owner, or a superuser (§5.6).
3. **Rollback:** a full ACL snapshot (grantor, grantee, privilege, grantable, level) is captured before the change, and rollback is generated from that snapshot — not from a generic `GRANT` (§7).
4. **TEST dependencies:** the local TEST snapshot shows only `public.rls_auto_enable` as a routine and does not collect triggers; live verification is required. Local source and deployed TEST behavior are kept distinct (§5.8, §8.E).
5. **Testing:** zero-row SELECT and populated-row SELECT are separate cases; `anon` and `authenticated` INSERT denial are tested independently; anonymous sign-in maps to `authenticated`; cleanup is verified (§8, §9).
6. **Scope:** only the two INSERT revokes; the RLS INSERT policy is **not** dropped; no other permissions, policies, sequences, defaults, or Round-29 groups are touched (§6, §12).

**No hosted project was accessed; no SQL was executed.**

---

## 2. Scope and Authorization Boundaries

**Authorized and performed (local only):**

| Activity | Status |
|---|---|
| Read Rounds 28–31 reports | Done |
| Inspect migration files and existing SQL proposals | Done |
| Inspect local TEST catalog snapshot and test scripts | Done |
| Trace Flutter access to `sensor_readings` | Done |
| Prepare/revise C-4 SQL and TEST rehearsal plan | Done |
| Write this revised report | Done |

**Not authorized and not performed:** MAIN/TEST connection; any SQL execution (including SELECT); migrations or permission changes; PostgREST requests; hosted record retrieval or mutation; policy/grant/role/sequence/config changes; editing app/backend/firmware/existing migrations; Docker/Supabase/local servers; backups/restores; deployments; Git operations.

**Architectural context (unchanged):** MAIN keeps its four tables; the five TEST `incubation_*` tables are not migrated; TEST remains a reference; no implementation is authorized by this round.

---

## 3. Relevant Findings from Rounds 28–31

| Ref | Finding | Status |
|---|---|---|
| R28 | `sensor_readings` RLS enabled, not forced; owner `postgres` | VERIFIED (Round-28) |
| R28 | Policies: `"Anyone can insert sensor readings"` (INSERT, `{public}`, `true`) and `"Anyone can read sensor readings"` (SELECT, `{public}`, `true`) | VERIFIED (Round-28) |
| R28 | `anon` and `authenticated` hold all seven table privileges, including INSERT | VERIFIED (Round-28) |
| R28 | Per-column `INSERT`/`SELECT`/`UPDATE`/`REFERENCES` reported; no column DELETE/TRUNCATE | VERIFIED (Round-28), **derivation unconfirmed** |
| R28 | `anon`/`authenticated` hold `SELECT`/`UPDATE`/`USAGE` on `sensor_readings_id_seq` | VERIFIED (Round-28) |
| R28 | Default privileges grant `ALL` on future tables to `anon`/`authenticated` | VERIFIED (migration `:478–481`) |
| R30 | No repository component inserts into `sensor_readings` | VERIFIED (Round-30) |
| R31 | MAIN `sensor_readings` empty; no activity over 5 min | VERIFIED (Round-31) |
| R29 | C-4 proposed client INSERT removal | PROPOSAL ONLY |
| U1 | External writer remains unproven (five-minute window) | OPEN (narrowed) |

---

## 4. Current Application Access to `sensor_readings`

`lib/services/supabase_service.dart:287–296`:

```dart
Future<Map<String, dynamic>?> getLatestReading() async {
  // limit(1) keeps maybeSingle() valid once the table holds many rows.
  final response = await _client
      .from('sensor_readings')
      .select()
      .order('recorded_at', ascending: false)
      .limit(1)
      .maybeSingle();
  return response;
}
```

- **Command:** `SELECT` only.
- **Empty table:** `maybeSingle()` returns `null` when no rows match; it does not throw.
- **Populated table:** returns the newest row by `recorded_at`.
- **Other access:** a full-file read (`:1–323`) shows no other `sensor_readings` call, no `.insert()`, `.upsert()`, `.delete()`, or `.rpc()`. The app's other writes target `active_settings` and `incubator_sessions`.
- **Authentication:** the app signs in anonymously (`lib/main.dart:30–38`), and Supabase assigns those users the **`authenticated`** role. The app therefore never relies on `anon` for this read.

**Conclusion:** the app needs **SELECT only** on `sensor_readings`; revoking `INSERT` cannot affect its read path.

---

## 5. Existing Permission and Policy Definitions

All citations are from `supabase/migrations/20260929070513_remote_schema.sql` unless noted.

### 5.1 Table definition and identity

- `CREATE TABLE ... sensor_readings` (`:124–129`): `id bigint`, `current_temperature numeric`, `current_humidity numeric`, `recorded_at timestamp without time zone DEFAULT now()`.
- Identity sequence `sensor_readings_id_seq` (`:135–142`); primary key `sensor_readings_pkey` (`:161–162`).

### 5.2 RLS and policies

- `ALTER TABLE public.sensor_readings ENABLE ROW LEVEL SECURITY;` (`:227`). Not forced.
- `CREATE POLICY "Anyone can insert sensor readings" ... FOR INSERT WITH CHECK (true);` (`:174`), roles default to `PUBLIC`.
- `CREATE POLICY "Anyone can read sensor readings" ... FOR SELECT USING (true);` (`:190`), roles `PUBLIC`.
- **No** UPDATE or DELETE policy exists on this table.

### 5.3 Table and sequence grants

- `GRANT ALL ON TABLE public.sensor_readings TO anon;` (`:440`)
- `GRANT ALL ON TABLE public.sensor_readings TO authenticated;` (`:441`)
- `GRANT ALL ON TABLE public.sensor_readings TO service_role;` (`:442`)
- `GRANT ALL ON SEQUENCE public.sensor_readings_id_seq TO anon;` (`:446`)
- `GRANT ALL ON SEQUENCE public.sensor_readings_id_seq TO authenticated;` (`:447`)
- `GRANT ALL ON SEQUENCE public.sensor_readings_id_seq TO service_role;` (`:448`)

`GRANT ALL` on a table includes `SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER` (and `MAINTAIN` on newer servers).

### 5.4 Column-level privileges — inspection method and current evidence

**Local evidence is insufficient to answer this.** The local TEST catalog query collected `information_schema.table_privileges` only (`docs/integration/cha-execution/2026-10-30-test-catalog.sql:22–25`); it did **not** collect `pg_attribute.attacl`. Round-28's per-column report is consistent with `information_schema.column_privileges`, which reflects **table-level** grants per column in PostgreSQL, but that is **not proof** of an explicit column ACL.

**Exact inspection (to run at Gate 2, read-only):**

```sql
-- 1. Raw column ACLs: NULL means "no explicit column grant".
SELECT a.attnum, a.attname, a.attacl
FROM pg_attribute a
WHERE a.attrelid = 'public.sensor_readings'::regclass
  AND a.attnum > 0
  AND NOT a.attisdropped
ORDER BY a.attnum;

-- 2. Expanded explicit column INSERT grants for the two roles.
SELECT a.attname,
       x.grantor::regrole AS grantor,
       x.grantee::regrole AS grantee,
       x.privilege_type,
       x.is_grantable
FROM pg_attribute a
CROSS JOIN LATERAL aclexplode(a.attacl) x
WHERE a.attrelid = 'public.sensor_readings'::regclass
  AND a.attnum > 0
  AND NOT a.attisdropped
  AND x.privilege_type = 'INSERT'
  AND x.grantee IN ('anon'::regrole, 'authenticated'::regrole)
ORDER BY a.attname, x.grantee;
```

**Decision rule:**

- If query 2 returns **zero rows**, there are no explicit column INSERT grants; the table-level revoke in §6.1 is sufficient.
- If query 2 returns rows, add the conditional column revoke in §6.2 for **exactly** the listed columns and roles.

### 5.5 Default privileges

- `ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO anon;` (`:479`)
- `... TO authenticated;` (`:480`)

These apply only to **future** tables created by `postgres`; they do **not** re-grant on the existing table. They would matter only if `sensor_readings` were dropped and recreated. Changing them is Round-29 Group E and is out of C-4 scope.

### 5.6 Grantor identity and the role that must execute the revocation

**How grantors are identified (Gate 2, read-only):**

```sql
-- Table-level ACL, expanded.
SELECT c.relowner::regrole AS table_owner,
       CASE WHEN x.grantor = 0 THEN 'PUBLIC' ELSE x.grantor::regrole::text END AS grantor,
       CASE WHEN x.grantee = 0 THEN 'PUBLIC' ELSE x.grantee::regrole::text END AS grantee,
       x.privilege_type,
       x.is_grantable
FROM pg_class c
CROSS JOIN LATERAL aclexplode(c.relacl) x
WHERE c.oid = 'public.sensor_readings'::regclass
ORDER BY grantee, privilege_type;

-- Executor capability check.
SELECT current_user, session_user,
       pg_has_role(current_user, 'postgres', 'member')       AS is_postgres_member,
       pg_has_role(current_user, 'supabase_admin', 'member') AS is_supabase_admin_member,
       (SELECT rolsuper FROM pg_roles WHERE rolname = current_user) AS is_superuser;
```

**Local evidence (historical, not current):** the TEST catalog snapshot records the `sensor_readings` ACL grantor as `postgres` (`2026-10-30-test-catalog.json:1315–1319`). MAIN was not captured with grantors in Round-28. Neither proves the **current** state.

**Which role must execute:** the grantor of the specific INSERT grant, the table owner, or a superuser. In PostgreSQL, a `REVOKE` removes privileges the executing role is entitled to revoke; a different role cannot silently remove another role's grant. Therefore:

- If the current grantor is `postgres` (as the local TEST snapshot suggests), execute as `postgres` — e.g. `SET ROLE postgres;` from a login role that is a member, or use the Supabase SQL Editor (a separately authorized hosted operation).
- If the grantor is `supabase_admin`, execute as `supabase_admin` or a superuser.
- Do not assume the CLI login role (`cli_login_postgres`) is authorized; verify with the capability query above.

**Verifying all intended INSERT grants were revoked:**

```sql
SELECT has_table_privilege('anon',          'public.sensor_readings', 'INSERT') AS anon_table_insert,
       has_table_privilege('authenticated', 'public.sensor_readings', 'INSERT') AS auth_table_insert,
       a.attname,
       has_column_privilege('anon',          a.attrelid, a.attnum, 'INSERT') AS anon_col_insert,
       has_column_privilege('authenticated', a.attrelid, a.attnum, 'INSERT') AS auth_col_insert
FROM pg_attribute a
WHERE a.attrelid = 'public.sensor_readings'::regclass
  AND a.attnum > 0
  AND NOT a.attisdropped
ORDER BY a.attnum;
```

Plus the `aclexplode` query above, which must return **no** `INSERT` row for `anon` or `authenticated` at either level. A `REVOKE` that reports success but leaves `has_table_privilege(...) = true` indicates a grantor mismatch and must be treated as a failure.

### 5.7 What each mechanism does

| Mechanism | Grants the command? | Filters rows? | Effect of C-4 |
|---|---|---|---|
| Table privilege | Yes (ceiling) | No | **Target:** remove INSERT |
| Column privilege | Yes, per column | No | Must be absent or also revoked (§6.2) |
| RLS policy | No (it only permits) | Yes | INSERT policy remains but is inert without the grant |
| Sequence privilege | Enables `nextval` | No | Unchanged; moot without table INSERT |
| Default privilege | Applies to future objects | No | No effect on the existing table |

### 5.8 TEST-specific local components (source evidence vs deployed behavior)

| Component | Local evidence | Classification |
|---|---|---|
| `public.rls_auto_enable` routine | TEST catalog `routines` lists only this function (owner `postgres`, `security_definer=true`) (`2026-10-30-test-catalog.json:1249–1258`) | **Exists in the 2026-10-30 snapshot.** It is Supabase's RLS event helper, not a sensor writer by name/purpose; its body was **not** retrieved, so behavior is not proven. |
| Bridge RPCs (`bridge_sync_*_v1`) | Draft only (`supabase/drafts/DB-IMP-01_bridge_sync_rpcs_draft.sql:1–13`); not in TEST catalog `routines` | **Not deployed** |
| Machine-centric functions/triggers | Draft package only (`supabase/drafts/db-v1-machine-centric/01_migration.sql`); paused | **Not applied**; none of its functions/triggers targets `sensor_readings` writes |
| `sensor_readings` triggers | **Not collected** by the catalog query (`2026-10-30-test-catalog.sql` has no `pg_trigger` section) | **Unknown; must be checked live** |
| TEST vs MAIN parity | MAIN: 4 tables, 0 functions (Round-28). TEST: 9 tables and at least `rls_auto_enable` (catalog) | **Not identical; do not assume parity** |

**Gate 2 live check for TEST functions/triggers:**

```sql
-- Triggers on the table.
SELECT tgname, pg_get_triggerdef(t.oid) AS definition
FROM pg_trigger t
WHERE t.tgrelid = 'public.sensor_readings'::regclass
  AND NOT t.tgisinternal;

-- Any function (public/private) whose body references sensor_readings,
-- with owner and security-definer flag.
SELECT n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) AS args,
       pg_get_userbyid(p.proowner) AS owner, p.prosecdef
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('public','private')
  AND pg_get_functiondef(p.oid) ILIKE '%sensor_readings%'
ORDER BY n.nspname, p.proname;

-- SECURITY DEFINER functions specifically: these run as their OWNER, not the
-- caller, so revoking client INSERT does NOT constrain them.
SELECT n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) AS args,
       pg_get_userbyid(p.proowner) AS owner
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('public','private')
  AND p.prosecdef
  AND pg_get_functiondef(p.oid) ILIKE '%sensor_readings%'
ORDER BY n.nspname, p.proname;

-- Event triggers (DDL-time helpers such as rls_auto_enable).
SELECT evtname, evtevent, evtowner::regrole
FROM pg_event_trigger;
```

**SECURITY DEFINER bypass caveat:** any SECURITY DEFINER function whose body writes `sensor_readings` executes as its **owner** (e.g. `postgres` or `service_role`), so the client-grant revocation in C-4 does **not** block it. Any such function must be identified before applying C-4 and assessed separately; its existence means "clients are denied INSERT" is true but the database itself may still have a privileged write path. If the second query above returns rows, treat C-4 as **not fully protective** until that function is reviewed.

### 5.9 Role membership, inheritance, and indirect INSERT paths

A role can hold INSERT indirectly through (a) role membership/inheritance or (b) a grant to `PUBLIC`. The revocation in §6.1 only removes the **direct** `anon`/`authenticated` grants, so these indirect sources must be inspected before and after the change.

```sql
-- Role attributes. rolinherit=true means the role inherits its memberships.
SELECT rolname, rolinherit, rolsuper, rolbypassrls, rolcanlogin
FROM pg_roles
WHERE rolname IN ('anon','authenticated','authenticator','service_role','postgres','supabase_admin')
ORDER BY rolname;

-- Membership graph of the client roles (and the authenticator that switches to them).
SELECT g.rolname AS member, m.rolname AS member_of, a.admin_option
FROM pg_auth_members a
JOIN pg_roles g ON g.oid = a.member
JOIN pg_roles m ON m.oid = a.roleid
WHERE g.rolname IN ('anon','authenticated','authenticator')
ORDER BY g.rolname, m.rolname;

-- PUBLIC grant on the table (PUBLIC is implicitly a member of every role).
SELECT table_name, grantee, privilege_type, is_grantable
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND table_name = 'sensor_readings'
  AND grantee = 'PUBLIC';
```

**Interpretation and implications:**

- **`authenticator` is the PostgREST role.** It `SET ROLE`s to `anon` or `authenticated` according to the JWT. Its own memberships can indirectly grant the client roles additional privileges; inspect it explicitly.
- **Membership chain.** If `anon`/`authenticated` (directly or transitively) belong to a role that holds INSERT on `sensor_readings`, the client retains INSERT despite the direct revoke. The membership query surfaces this.
- **PUBLIC grant.** If INSERT is granted to `PUBLIC`, every role — including `anon`/`authenticated` — retains it regardless of a role-specific `REVOKE`. The local migration does **not** grant to `PUBLIC` (only `anon`/`authenticated`/`service_role`, `:440–442`), but this must be confirmed live. **If a PUBLIC INSERT grant exists, it is a C-4 precondition to revoke `FROM PUBLIC` as well; that is a separate decision to surface, not a silent scope expansion.**

### 5.10 Effective-privilege verification (consolidated)

The authoritative checks are `has_table_privilege` and `has_any_column_privilege`, because they fold in `PUBLIC` and role-membership inheritance. A "REVOKE succeeded" return is **not** proof of denial.

```sql
-- Consolidated effective-privilege check. Run BEFORE and AFTER the change.
SELECT
  has_table_privilege('anon',          'public.sensor_readings', 'INSERT') AS anon_insert,
  has_table_privilege('authenticated', 'public.sensor_readings', 'INSERT') AS auth_insert,
  has_table_privilege('anon',          'public.sensor_readings', 'SELECT') AS anon_select,
  has_table_privilege('authenticated', 'public.sensor_readings', 'SELECT') AS auth_select,
  has_any_column_privilege('anon',          'public.sensor_readings', 'INSERT') AS anon_any_col_insert,
  has_any_column_privilege('authenticated', 'public.sensor_readings', 'INSERT') AS auth_any_col_insert;
```

- **Pre-change expectation:** `anon_insert`/`auth_insert` = `true` (with SELECT also `true`).
- **Post-change requirement:** `anon_insert` = `false`, `auth_insert` = `false`, **and** `anon_any_col_insert`/`auth_any_col_insert` = `false`, while `anon_select`/`auth_select` remain `true`.

---

## 6. Proposed C-4 SQL

> **ALL STATEMENTS ARE PROPOSED — NOT EXECUTED.**
> Not run against MAIN or TEST, not validated, not tested. Do not apply without Gate 2 authorization.

### 6.1 Core change (C-4 only)

```sql
-- PROPOSED — NOT EXECUTED
-- C-4: remove client INSERT on sensor_readings; preserve all other privileges.
BEGIN;

REVOKE INSERT ON TABLE public.sensor_readings FROM anon;
REVOKE INSERT ON TABLE public.sensor_readings FROM authenticated;

COMMIT;
```

**Effect:** `anon` and `authenticated` lose the ability to attempt `INSERT` on `sensor_readings`. `SELECT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER`, all sequence privileges, both RLS policies, `service_role`, and every other table are unchanged.

### 6.2 Conditional column-level revoke (only if §5.4 finds explicit ACLs)

```sql
-- PROPOSED — NOT EXECUTED — CONDITIONAL
-- Apply ONLY if the §5.4 query returns explicit column INSERT grants.
-- Replace the column list with exactly the columns returned.
REVOKE INSERT (id, current_temperature, current_humidity, recorded_at)
  ON TABLE public.sensor_readings FROM anon, authenticated;
```

**Effect:** closes the column-level path if one exists. If `attacl` is NULL / query 2 is empty (expected), this statement is unnecessary and must not be run.

### 6.3 Explicitly excluded from this proposal

- **No RLS policy drop.** `"Anyone can insert sensor readings"` remains; it is inert without the grant. (The previous revision's optional drop has been removed.)
- No `REVOKE ALL`, no `GRANT SELECT`, no changes to UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER grants.
- No sequence changes.
- No default-privilege changes.
- No other Round-29 group.

### 6.4 Pre-change snapshot (read-only)

Run before the change; save the output verbatim as the rollback source.

```sql
-- PROPOSED — NOT EXECUTED — READ-ONLY SNAPSHOT
SELECT jsonb_build_object(
  'observed_at', now(),
  'table_owner', (SELECT relowner::regrole::text FROM pg_class WHERE oid = 'public.sensor_readings'::regclass),
  'table_acl', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'grantor', CASE WHEN x.grantor = 0 THEN 'PUBLIC' ELSE x.grantor::regrole::text END,
      'grantee', CASE WHEN x.grantee = 0 THEN 'PUBLIC' ELSE x.grantee::regrole::text END,
      'privilege', x.privilege_type,
      'grantable', x.is_grantable) ORDER BY x.grantee, x.privilege_type), '[]'::jsonb)
    FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) x
    WHERE c.oid = 'public.sensor_readings'::regclass),
  'column_acl', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'column', a.attname,
      'grantor', CASE WHEN x.grantor = 0 THEN 'PUBLIC' ELSE x.grantor::regrole::text END,
      'grantee', CASE WHEN x.grantee = 0 THEN 'PUBLIC' ELSE x.grantee::regrole::text END,
      'privilege', x.privilege_type,
      'grantable', x.is_grantable) ORDER BY a.attnum, x.grantee, x.privilege_type), '[]'::jsonb)
    FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) x
    WHERE a.attrelid = 'public.sensor_readings'::regclass
      AND a.attnum > 0 AND NOT a.attisdropped)
) AS acl_snapshot;
```

**Preservation requirement (point 6):** save the snapshot output **verbatim to a durable artifact** alongside the rehearsal record (e.g., a committed file or the run's evidence directory). The rollback in §7 depends on this exact snapshot; if it is lost or truncated, the rollback is no longer evidence-based and cannot proceed.

---

## 7. SQL Rollback Proposal

> **PROPOSED — NOT EXECUTED — CONDITIONAL ON THE SAVED SNAPSHOT.**

**Do not assume a generic `GRANT` restores the original state.** The rollback must reproduce the snapshot's grantor, grantee, privilege, grant option, and level (table vs column).

### 7.1 Rollback rules

1. From the §6.4 snapshot, select the rows where `privilege = 'INSERT'` and `grantee ∈ {anon, authenticated}`.
2. For each **table-level** row: `GRANT INSERT ON TABLE public.sensor_readings TO <grantee>;`
3. For each **column-level** row: `GRANT INSERT (<column>) ON TABLE public.sensor_readings TO <grantee>;` (group columns per grantee).
4. If `grantable = true`, append `WITH GRANT OPTION`.
5. Execute as the original **grantor**. If the server supports `GRANTED BY` for object privileges, it may be used; otherwise `SET ROLE <grantor>;` before the grant. Verify the resulting grantor in the post-rollback snapshot.

### 7.2 Template (table-level, grantor `postgres`, grantable `NO`)

```sql
-- PROPOSED — NOT EXECUTED — ROLLBACK TEMPLATE
BEGIN;
SET ROLE postgres;   -- only if current role is a member of the original grantor
GRANT INSERT ON TABLE public.sensor_readings TO anon;
GRANT INSERT ON TABLE public.sensor_readings TO authenticated;
RESET ROLE;
COMMIT;
```

### 7.3 Template (column-level, only if the snapshot shows column grants)

```sql
-- PROPOSED — NOT EXECUTED — ROLLBACK TEMPLATE (COLUMN-LEVEL)
BEGIN;
SET ROLE postgres;
GRANT INSERT (id, current_temperature, current_humidity, recorded_at)
  ON TABLE public.sensor_readings TO anon, authenticated;
RESET ROLE;
COMMIT;
```

### 7.4 Rollback verification

Re-run the §6.4 snapshot and diff it against the saved pre-change snapshot. The rollback passes only if:

- Every `INSERT` row for `anon`/`authenticated` is present again at the **same level**.
- The **grantor** matches the saved value.
- `is_grantable` matches the saved value.
- No other privilege row changed.

If the grantor cannot be reproduced (e.g., the original grantor role is unavailable), the rollback is **not exact**; document the difference and obtain approval before proceeding.

---

## 8. TEST Rehearsal Procedure

**Not executed in this round.** All steps require Gate 2/3 authorization.

### A. Permission verification (Gate 3)

1. Run the §6.4 snapshot and save it.
2. Run the §5.4 column-ACL queries; decide whether §6.2 is needed.
3. Run the §5.6 grantor and executor-capability queries; confirm the executing role.
4. Apply §6.1 (and §6.2 only if needed) under Gate 2.
5. Re-run:

```sql
-- READ-ONLY VERIFICATION
SELECT has_table_privilege('anon',          'public.sensor_readings', 'INSERT') AS anon_table_insert,
       has_table_privilege('authenticated', 'public.sensor_readings', 'INSERT') AS auth_table_insert,
       has_table_privilege('anon',          'public.sensor_readings', 'SELECT') AS anon_select,
       has_table_privilege('authenticated', 'public.sensor_readings', 'SELECT') AS auth_select;

SELECT a.attname,
       has_column_privilege('anon',          a.attrelid, a.attnum, 'INSERT') AS anon_col_insert,
       has_column_privilege('authenticated', a.attrelid, a.attnum, 'INSERT') AS auth_col_insert
FROM pg_attribute a
WHERE a.attrelid = 'public.sensor_readings'::regclass
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;

SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND grantee IN ('anon', 'authenticated')
ORDER BY table_name, grantee, privilege_type;

SELECT policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public' AND tablename = 'sensor_readings'
ORDER BY policyname;
```

**Pass criteria (effective privilege, not just REVOKE success):**
- §5.10 consolidated check: `anon_insert = false`, `auth_insert = false`, `anon_any_col_insert = false`, `auth_any_col_insert = false`.
- All per-column `anon_col_insert` / `auth_col_insert` = `false`.
- `anon_select = true`, `auth_select = true` (at minimum `auth_select = true`).
- §5.9 checks: no INSERT grant to `PUBLIC`, and no membership chain that grants `anon`/`authenticated` INSERT.
- The other three tables' grants are **identical** to the snapshot.
- Both `sensor_readings` policies still exist.
- The `aclexplode` checks show no INSERT row for either role at table or column level.

### B. Negative INSERT verification — independent roles (Gate 3)

Run each role in its **own** transaction so one failure cannot mask the other. Use TEST only; use rollback; leave no rows.

```sql
-- PROPOSED — NOT EXECUTED — TEST ONLY — anon
BEGIN;
SET LOCAL statement_timeout = '10s';
SET LOCAL ROLE anon;
INSERT INTO public.sensor_readings (current_temperature, current_humidity) VALUES (1, 1);
-- Expect: ERROR 42501 insufficient_privilege
ROLLBACK;
```

```sql
-- PROPOSED — NOT EXECUTED — TEST ONLY — authenticated
BEGIN;
SET LOCAL statement_timeout = '10s';
SET LOCAL ROLE authenticated;
INSERT INTO public.sensor_readings (current_temperature, current_humidity) VALUES (1, 1);
-- Expect: ERROR 42501 insufficient_privilege
ROLLBACK;
```

**Requirements:**
- Capture SQLSTATE; expect `42501` for **both** roles.
- If an INSERT unexpectedly succeeds, the transaction must still be rolled back; do not commit.
- Prerequisite: the executing role must be able to `SET ROLE anon` / `authenticated` (as the existing TEST-only probe did: `docs/integration/cha-execution/security-run-2026-10-29T19-29-38-293Z/probe.sql:1–45`).
- **Anonymous auth note:** the app's anonymous sign-in yields the **`authenticated`** role, so the `authenticated` denial is the one that protects the live app path; the `anon` denial covers pre-sign-in/public-key access. Both must pass.

### C. Cleanup verification (Gate 3)

Before and after the negative tests:

```sql
SELECT count(*) AS total_rows FROM public.sensor_readings;
```

- Use `BEGIN … ROLLBACK` so denied inserts create nothing.
- If any fixture is deliberately committed (only under separate authorization), use a unique negative ID and delete it in a verified cleanup step, then re-run the count and a targeted `SELECT count(*) WHERE id = <fixture>`.
- Pass: total count unchanged and zero fixture rows remain.

### D. Application compatibility (Gate 3)

See §9.

### E. TEST-specific dependency checks (Gate 2, before applying)

Run the §5.8 queries (triggers, functions mentioning `sensor_readings`, event triggers). If any function owned by a privileged role writes `sensor_readings`, document it before applying; client-grant revocation does not constrain a SECURITY DEFINER writer.

### F. Proof of denial (not just successful REVOKE)

A `REVOKE` statement that completes without error is **not** evidence that INSERT is actually denied. Denial must be proven by the conjunction of three independent observations, all required:

1. **Effective-privilege queries are false.** The §5.10 consolidated check and the per-column check (§8.A) report `false` for `anon` and `authenticated` INSERT at table and column level.
2. **No indirect path.** The §5.9 membership and PUBLIC checks show no membership chain or PUBLIC grant that confers INSERT on either role.
3. **Behavioral negative test fails as expected.** The §8.B attempts return SQLSTATE `42501` for `anon` and `authenticated`, each in its own transaction.

**Interpretation of mismatches:**

| Situation | Conclusion |
|---|---|
| REVOKE "succeeded" but §5.10 still `true` | Grantor mismatch or an indirect (membership/PUBLIC) grant; **not denied** |
| §5.10 `false` but §8.B insert succeeds | A non-standard write path exists (SECURITY DEFINER function, trigger, or overlooked grant); investigate before proceeding |
| §5.10 `false` and §8.B returns `42501` | **Denial proven** |

Only the third row satisfies the post-change requirement. Do not record the change as successful on any weaker evidence.

---

## 9. Application Compatibility Checks

| Check | Procedure | Pass condition |
|---|---|---|
| **Case A — empty SELECT** | Point the app at TEST with an empty `sensor_readings`; call `getLatestReading()` | Returns `null`; **no exception**. This proves SELECT privilege, **not** populated-row retrieval. |
| **Case B — populated SELECT** | With a committed TEST row (existing, or a separately authorized fixture), call `getLatestReading()` | Returns the newest row by `recorded_at`. This is the only case that proves populated retrieval. |
| No unintended workflow change | Exercise presets, settings, session create/complete/history | Unchanged behavior |
| No write path | Confirm no app code inserts `sensor_readings` | Confirmed by source (`supabase_service.dart:287–296`) |

**Case A vs Case B are distinct:** a `null` from an empty table is a successful empty SELECT, not evidence that a populated row can be read. If TEST is empty and seeding is not authorized, Case B is **deferred**, not passed.

---

## 10. Expected Results and Failure Conditions

| Observation | Meaning |
|---|---|
| Table and column INSERT = `false` for both roles; SELECT = `true` | **Pass** |
| Other three tables' grants unchanged | **Pass** |
| Both policies still present | **Pass** |
| Case A: `null` without error | **Pass** (empty SELECT) |
| Case B: newest row returned | **Pass** (populated SELECT) |
| Negative INSERT returns `42501` for both roles | **Pass** |
| Count unchanged; no fixture rows | **Pass** (cleanup) |
| INSERT still `true` after revoke | **Fail:** grantor mismatch, wrong role/schema, or explicit column ACLs |
| SELECT became `false` | **Fail:** over-revoked; roll back |
| Another table's privileges changed | **Fail:** scope violation |
| A policy was dropped | **Fail:** out-of-scope change |
| App throws on read | **Fail:** compatibility regression |
| A synthetic row persists | **Fail:** cleanup failure |

---

## 11. Remaining Unknowns

| # | Unknown | Impact |
|---|---|---|
| U-A | Current TEST grant state and **grantor** | Local snapshot says `postgres` (2026-10-30); current state unverified |
| U-B | Explicit **column-level** `INSERT` ACLs (`pg_attribute.attacl`) | Local catalog did not collect them; must run §5.4 |
| U-C | TEST `sensor_readings` row count | Determines whether Case B is possible |
| U-D | TEST functions/triggers writing `sensor_readings` | Catalog collected routines but not triggers; `rls_auto_enable` body not inspected |
| U-E | External producer (U1) | A dormant/longer-cadence writer could be affected |
| U-F | Executor's authority (owner / grantor / superuser) | `REVOKE` may silently no-op if unauthorized |
| U-G | Whether `anon` SELECT should also be removed | Out of C-4 scope; Round-29 Group C |
| U-H | Role membership / `PUBLIC` grant conferring INSERT indirectly | §5.9 must confirm none; a `PUBLIC` INSERT grant would block denial |
| U-I | SECURITY DEFINER function writing `sensor_readings` | C-4 does not constrain an owner-run function; must be identified (§5.8) |

---

## 12. Required User Approvals

| Gate | Scope | Status |
|---|---|---|
| **Gate 1 — Design review** | Approve this revised C-4 SQL and test plan | **Pending** |
| **Gate 2 — TEST implementation** | Run the §5.4/§5.6/§5.8/§5.9 pre-checks and the §6.4 snapshot, then execute §6.1 (and §6.2 only if needed) on TEST | Not requested |
| **Gate 3 — TEST verification** | Run §8 permission (A), negative (B), cleanup (C), compatibility (D), dependency (E), and proof-of-denial (F) checks | Not requested |
| **Gate 4 — MAIN implementation** | Apply to MAIN after verified backup and TEST evidence | Not requested |

**No gate is auto-approved by the previous gate.** No policy drop and no other Round-29 group is included. If §5.9 reveals a `PUBLIC` INSERT grant, revoking it is a **separate decision** surfaced for approval, not an automatic part of C-4.

---

## 13. Final Operation-Boundary Confirmation

**Explicit confirmation:** no hosted project was accessed; no SQL was executed; no database, application, firmware, configuration, migration, or documentation source was changed.

- MAIN/TEST connection: **NONE**
- SQL execution (including SELECT): **NONE**
- Migration/package execution: **NONE**
- DDL/DML/policy/grant/role/auth change: **NONE**
- PostgREST request: **NONE**
- Hosted record retrieval/mutation: **NONE**
- Credential/secret inspection: **NONE**
- Docker/Supabase/local server startup: **NONE**
- Backup/restore/deployment: **NONE**
- Git commit/push/merge/branch change: **NONE**
- Files written: **only this revised report**

**STOP** — revised proposal and documentation only. Awaiting Gate 1 review and explicit authorization before any TEST execution.
