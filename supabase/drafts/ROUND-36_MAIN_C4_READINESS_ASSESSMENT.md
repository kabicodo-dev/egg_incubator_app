# ROUND-36 — MAIN C-4 Read-Only Readiness Assessment
## Preparing MAIN for a separately authorized implementation of the `sensor_readings` INSERT restriction

Date: 2026-11-26 · Round: 36 · Type: read-only hosted inspection (MAIN only) + documentation
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed during this task**
Status: **ASSESSMENT COMPLETE — READY FOR SEPARATE IMPLEMENTATION APPROVAL (with noted caveats)**

---

## 1. Target Confirmation and Inspection Timestamp

| Item | Value |
|---|---|
| Inspection timestamp (DB `now()`) | **2026-11-26 14:14:43.566273+00** (UTC) |
| `current_database()` | `postgres` |
| `current_user` / `session_user` | `postgres` |
| Public table count | **4** (MAIN) |
| Public tables | `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings` |

The four-table set positively identifies **MAIN** (not TEST, which has 9 tables). Every query named `--project-ref suopuhgtwyqkpupzvdng`; TEST was not referenced.

---

## 2. Exact Read-Only Commands / Inspection Methods

All inspections used `supabase db query --linked --project-ref suopuhgtwyqkpupzvdng "<SELECT>"` (Management API). Statements executed were SELECT-only catalog/metadata queries:

1. Identity / owner / relacl / row count / table inventory.
2. Column ACLs (`pg_attribute.attacl` raw per column).
3. Policies (`pg_policies` for `sensor_readings`).
4. Triggers + event triggers (`pg_trigger`, `pg_event_trigger`).
5. Functions in `public`/`private` (`pg_proc`).
6. Role attributes (`pg_roles`) and memberships (`pg_auth_members`).
7. Effective privileges (`has_table_privilege`, `has_any_column_privilege`).
8. Default privileges (`pg_default_acl`).
9. Inspection timestamp (`now()`).

No INSERT/UPDATE/DELETE/TRUNCATE/DDL/GRANT/REVOKE was executed. No individual row was retrieved (only `count(*)`).

---

## 3. Current MAIN Table ACL and Effective Privilege Results

| Item | Value |
|---|---|
| `sensor_readings` owner | `postgres` |
| RLS | enabled (`true`) |
| RLS forced | `false` |
| Row count | **0** |
| Raw `relacl` (verbatim) | `{postgres=arwdDxtm/postgres,anon=arwdDxtm/postgres,authenticated=arwdDxtm/postgres,service_role=arwdDxtm/postgres}` |

**Privilege decode** (`arwdDxtm`): `a`=INSERT, `r`=SELECT, `w`=UPDATE, `d`=DELETE, `D`=TRUNCATE, `x`=REFERENCES, `t`=TRIGGER, `m`=MAINTAIN. Grantor is `postgres` for every entry; no `*` (no grant option); **no PUBLIC entry**.

**Column ACLs:** `pg_attribute.attacl` is `NULL` for all four columns (`id`, `current_temperature`, `current_humidity`, `recorded_at`) — **no explicit column-level grants**.

**Effective privileges (pre-change):**

| Role | INSERT (table) | INSERT (any col) | SELECT |
|---|---|---|---|
| `anon` | true | true | true |
| `authenticated` | true | true | true |

This is the expected pre-C-4 state (clients currently hold INSERT).

---

## 4. Current RLS and Policy Findings

| Policy | Cmd | Roles | USING / WITH CHECK |
|---|---|---|---|
| `Anyone can insert sensor readings` | INSERT | `{public}` | `true` (WITH CHECK) |
| `Anyone can read sensor readings` | SELECT | `{public}` | `true` (USING) |

Both policies are `PERMISSIVE` and unchanged. These are the same two policies seen on TEST and in Round-28. C-4 does not touch them.

---

## 5. Relevant Role, Ownership, Trigger, and Function Findings

**Executor authority:** `current_user`/`session_user` = `postgres`; `is_postgres_member=true`, `is_super=false`, `is_supabase_admin_member=false`. The executor **is** the table owner and the ACL grantor, so a `REVOKE INSERT … FROM anon, authenticated` will succeed without `SET ROLE`.

**Role attributes** (identical to TEST):

| Role | inherit | super | bypassrls | canlogin |
|---|---|---|---|---|
| `anon` | true | false | false | false |
| `authenticated` | true | false | false | false |
| `authenticator` | false | false | false | true |
| `postgres` | true | false | true | true |
| `service_role` | true | false | true | false |
| `supabase_admin` | true | true | true | true |

**Memberships:** `authenticator` → `anon`, `authenticated`, `service_role` (the standard PostgREST switch role). `anon`/`authenticated` have no memberships, so no indirect INSERT path exists.

**Triggers:** no table triggers on `sensor_readings`. Only six system event triggers (`pgrst_ddl_watch`, `pgrst_drop_watch`, `issue_graphql_placeholder`, `issue_pg_cron_access`, `issue_pg_graphql_access`, `issue_pg_net_access`).

**Functions:** **0** routines in `public`/`private` — no SECURITY DEFINER or any function write path to `sensor_readings`.

---

## 6. Comparison Against Prior Evidence

### 6.1 MAIN vs Round-28 MAIN

No material drift. Round-28 reported the same four tables, the same full `arwdDxtm`-equivalent grants, the same two `sensor_readings` policies, 0 functions, and RLS enabled/not forced. Revalidation confirms all of it still holds.

### 6.2 MAIN vs TEST post-C-4 (Round-34/35)

| Attribute | MAIN (now) | TEST (post-C-4) |
|---|---|---|
| `sensor_readings` relacl (anon/auth) | `arwdDxtm` (INSERT present) | `rwdDxtm` (INSERT removed) |
| Owner / grantor | `postgres` / `postgres` | `postgres` / `postgres` |
| Column ACLs | none | none |
| Policies | 2 permissive | 2 permissive |
| Executor | `postgres` | `postgres` |
| Functions referencing `sensor_readings` | 0 | 0 |

MAIN is exactly TEST's **pre-C-4** state. The identical change applied to TEST (Round-34) and verified behaviorally (Round-35) will therefore transfer to MAIN with the same preconditions satisfied.

### 6.3 Notable differences

- MAIN has **0** functions; TEST has **22** (the machine-centric package). This does not affect C-4, since none references `sensor_readings`.
- MAIN lacks the `ensure_rls` event trigger that TEST has; it is a platform-internal difference and irrelevant to C-4.

---

## 7. Backup and Recovery Evidence

Confidence levels: **[C]** = confirmed in official Supabase docs · **[1]** = confirmed in this environment/evidence · **[A]** = assumption · **[5]** = unverified.

| Item | Finding | Confidence |
|---|---|---|
| Platform daily backups | Pro 7 / Team 14 / Enterprise 30 days; free tier advised to export with `db dump`; PITR is a paid add-on | **[C]** (Supabase backups guide, cited in `db-v1-machine-centric/08_backup_and_recovery.md`) |
| MAIN plan tier | Not determinable via CLI; requires Dashboard → Settings → Billing | **[5]** unverified |
| Latest MAIN backup / timestamp | Not verifiable without Dashboard or Management API (no backup-listing command run; token not used) | **[5]** unverified |
| Restore capability (platform) | Documented (Dashboard restore / `backups restore` CLI + Management API), but **not tested** for MAIN | documented, not tested |
| Component-based logical backup procedure | Fully documented in `08_backup_and_recovery.md` (§2–§4), but **not executed** ("No backup has been created or restored") | documented, not executed |
| Default `db dump` scope | schema-only, excludes `auth`/`storage`, no data/roles | **[C]** |

**Recovery path for THIS change (C-4) — independent of platform backups:**

C-4 is a **metadata-only** change (two ACL revokes; no data, no schema, no rows touched). The pre-change ACL is captured verbatim in this report (§3). Recovery from an accidental application is therefore a single, exact statement:

```sql
GRANT INSERT ON TABLE public.sensor_readings TO anon, authenticated;
```

executed as `postgres` (the grantor). This restores the original `arwdDxtm` ACL exactly. This rollback is **verified by evidence** (the relacl and inverse statement are known), unlike platform backup/restore, which is unverified.

**Backup conclusion:**
- Backup availability: **reported by Supabase docs, not independently verified for MAIN** (plan tier unknown).
- Latest backup timestamp: **not verifiable**.
- Restore capability: **documented, not tested**.
- Reliable recovery for an accidental permission change: **YES** — via the ACL snapshot + `GRANT INSERT` rollback, which does not require a platform backup.

No backup was created and no restore was initiated in this round.

---

## 8. Exact Proposed C-4 SQL for MAIN (NOT executed)

```sql
-- PROPOSED — NOT EXECUTED
BEGIN;
REVOKE INSERT ON TABLE public.sensor_readings FROM anon;
REVOKE INSERT ON TABLE public.sensor_readings FROM authenticated;
COMMIT;
```

- No column-level revoke (no column ACLs exist).
- No PUBLIC revoke (no PUBLIC grant exists).
- No policy change (the two permissive policies remain, inert without the grant).
- No other privilege, sequence, or default-privilege change.

---

## 9. Risks, Blockers, Unresolved Questions, and Prerequisites

### Risks / notes

1. **Default privileges re-grant on recreate.** `pg_default_acl` has six entries (postgres + supabase_admin for sequences/functions/tables) granting `arwdDxtm` on future tables. If `sensor_readings` were dropped and recreated, client INSERT would return. This does not affect the existing table and is out of C-4 scope, but is a standing residual.
2. **Platform backup unverified.** No independent confirmation that a platform backup/PITR exists for MAIN (plan tier unknown). For this metadata-only change the ACL-snapshot rollback suffices, but if you require a platform backup as an additional safety net, its availability must be confirmed first.
3. **Tested rollback vs platform restore.** The `GRANT INSERT` rollback is verified-by-evidence but has not been executed on MAIN; it is the trivial inverse of the change.

### Blockers

**None** that block C-4 itself. Every technical precondition is verified.

### Unresolved / prerequisites

1. **Optional platform backup** — if you want a platform backup taken before the change, that is a separate decision and requires separate authorization (and its availability is currently unverified).
2. **Gate 4 authorization** — implementation on MAIN is a distinct, separately authorized step; this report does not authorize it.

---

## 10. Readiness Conclusion

**READY FOR SEPARATE IMPLEMENTATION APPROVAL.**

Rationale:

- MAIN is positively confirmed (4 tables) and its `sensor_readings` state matches the exact pre-C-4 state that TEST already had.
- The executor is `postgres`, which is the table owner and ACL grantor (verified), so the two-statement REVOKE will succeed.
- No column ACLs, no PUBLIC grant, no SECURITY DEFINER/function path, no table triggers — all the conditions that made TEST's application clean hold identically on MAIN.
- The change is metadata-only with an exact, evidence-backed rollback (`GRANT INSERT`), so a full data backup is not required for recovery.

Caveats (do not change the conclusion): platform backup/restore availability is unverified (plan tier unknown), and if a platform backup is desired as an extra prerequisite, it must be verified/authorized separately.

**This report does NOT authorize implementation.** A separate explicit Gate 4 authorization is required before executing the proposed SQL on MAIN.

---

## 11. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only SELECT catalog/metadata queries were executed against MAIN. No data, schema, policy, grant, role, membership, or configuration was changed.

- MAIN: read-only SELECT only
- TEST: **NONE**
- SQL write / DDL / GRANT / REVOKE: **NONE**
- Backup created / restore initiated: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Credential / secret / token inspection: **NONE**
- App / config / firmware change: **NONE**
- Migration / deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — assessment complete. Awaiting separate Gate 4 authorization before any MAIN implementation.
