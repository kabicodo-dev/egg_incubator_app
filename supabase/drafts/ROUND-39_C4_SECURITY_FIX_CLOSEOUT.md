# ROUND-39 — C-4 Security Fix Closeout and Next-Issue Inventory
## Formal completion record for C-4, plus the remaining MAIN security backlog

Date: 2026-11-26 · Round: 39 · Type: documentation-only (no hosted access, no SQL)
Sources: ROUND-34, ROUND-35, ROUND-36, ROUND-37, ROUND-38, and earlier Rounds 27–33

---

# PART A — C-4 CLOSEOUT

## 1. Original Security Issue

`public.sensor_readings` was writable by any client:

- `PUBLIC` INSERT policy `"Anyone can insert sensor readings"` with `WITH CHECK (true)` (Round-28).
- `anon` and `authenticated` each held full table privileges including `INSERT` (Round-28).
- Effective privilege confirmed: `has_table_privilege(... 'INSERT')` = `true` for both roles (Round-33).

**Consequence:** anyone holding the public anon key could fabricate temperature/humidity readings into production data, while the Flutter app itself only ever *reads* this table (`getLatestReading()`).

## 2. Approved C-4 Design

Revoke `INSERT` on `public.sensor_readings` from `anon` and `authenticated`; preserve `SELECT`. No schema, policy, column-level, PUBLIC, sequence, or default-privilege change (Round-29 §9.2, Round-32).

```sql
BEGIN;
REVOKE INSERT ON TABLE public.sensor_readings FROM anon;
REVOKE INSERT ON TABLE public.sensor_readings FROM authenticated;
COMMIT;
```

Preconditions (verified in Round-33 on TEST, Round-36 on MAIN): executor = owner = grantor = `postgres`; no column-level ACLs; no PUBLIC grant; no SECURITY DEFINER/function path; no table triggers.

## 3. TEST Implementation and Behavioral Verification

- **Round-34** — implemented on TEST; post-change ACL `anon=rwdDxtm/postgres, authenticated=rwdDxtm/postgres`.
- **Round-35** — behavioral verification: `anon` and `authenticated` each denied INSERT with `42501`; both retained SELECT (successful empty read); no persistent data; policies unchanged.

## 4. MAIN Implementation and Behavioral Verification

- **Round-36** — read-only readiness assessment: MAIN state matched TEST's pre-C-4 state; concluded READY.
- **Round-37** — implemented on MAIN; post-change ACL `anon=rwdDxtm/postgres, authenticated=rwdDxtm/postgres`.
- **Round-38** — behavioral verification: `anon` and `authenticated` each denied INSERT with `42501`; both retained SELECT; no persistent data; policies unchanged.

## 5. Exact Final Permission State (TEST and MAIN)

Table ACL on `public.sensor_readings`, both projects:

```
{postgres=arwdDxtm/postgres, anon=rwdDxtm/postgres, authenticated=rwdDxtm/postgres, service_role=arwdDxtm/postgres}
```

| Role | INSERT | SELECT | UPDATE | DELETE | TRUNCATE | REFERENCES | TRIGGER |
|---|---|---|---|---|---|---|---|
| `anon` | **revoked** | allowed | allowed | allowed | allowed | allowed | allowed |
| `authenticated` | **revoked** | allowed | allowed | allowed | allowed | allowed | allowed |
| `service_role` | allowed | allowed | allowed | allowed | allowed | allowed | allowed |
| `postgres` (owner) | allowed | allowed | allowed | allowed | allowed | allowed | allowed |

## 6. Confirmed Preserved Permissions, Policies, and Ownership

- SELECT retained for `anon` and `authenticated` (app read path intact).
- UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER unchanged for both client roles (out of C-4 scope).
- Both RLS policies unchanged: `"Anyone can insert sensor readings"` (now inert without the grant) and `"Anyone can read sensor readings"`.
- Table owner `postgres`; RLS enabled, not forced — unchanged.
- `service_role` and `postgres` ACL entries unchanged.
- No column-level ACLs existed or were added; no PUBLIC grant existed or was changed.
- Sequence and default-privilege settings untouched.

## 7. Explicitly Documented Verification Limitations

1. **No populated-row read** was behaviorally verified — both projects' `sensor_readings` tables are empty, and inserting synthetic data was prohibited. SELECT was verified only as a successful empty read.
2. **No signed-JWT / PostgREST end-to-end test** was performed; denial was verified via `SET LOCAL ROLE` over the Management API query path.
3. **No dedicated Flutter unit test** exists for `getLatestReading()`; compatibility rests on source inspection plus SQL-level SELECT verification.

## 8. Final Status

**C-4 COMPLETED on TEST and MAIN.**

The `sensor_readings` client INSERT restriction is implemented, behaviorally verified for both `anon` and `authenticated`, and confirmed in the final ACL on both projects. Recovery, if ever needed, is the exact one-statement inverse (`GRANT INSERT ... TO anon, authenticated`).

---

# PART B — NEXT SECURITY ISSUE INVENTORY

## B1. `active_settings` client permissions

- **Evidence:** Round-28 — `PUBLIC` INSERT/UPDATE policies (`USING/WITH CHECK true`) and `authenticated` INSERT/SELECT/UPDATE policies; full grants to `anon`/`authenticated`.
- **Potential risk:** **HIGH (safety-relevant).** Any client can change target temperature, humidity, and incubation days for the running batch.
- **Current implementation behavior:** the app legitimately *writes* this table (`updateActiveSettings()` inserts/updates). Writes are required, so unlike C-4 this cannot be closed by a revoke.
- **Status:** **CONFIRMED issue; fix BLOCKED** by anonymous auth (no way to distinguish the app from an attacker without a trusted authorization boundary).
- **Recommended next investigation:** design a trusted write path (verified identity + ownership, or a server-side writer). This is an architectural decision, not a quick fix.
- **Separate authorization required:** Yes.

## B2. `incubator_sessions` client permissions (INSERT/UPDATE/DELETE)

- **Evidence:** Round-28 — `"Allow all for authenticated users"` policy is `ALL` (includes **DELETE**), plus `PUBLIC` INSERT/SELECT/UPDATE policies; full grants.
- **Potential risk:** **HIGH.** Any anonymous client (which is `authenticated`) can **DELETE any session** — erasing history or removing the active row and bypassing the single-active guard; can also create/complete sessions.
- **Current implementation behavior:** the app uses INSERT (`createSession`), SELECT, and UPDATE (`completeSession`). The app **never deletes** (verified: no `.delete()` in `supabase_service.dart`).
- **Status:** DELETE is a **CONFIRMED unused destructive privilege** and is the most tractable next fix (direct analog of C-4). INSERT/UPDATE are app-required and not tractable without a trusted boundary.
- **Recommended next investigation:** remove client DELETE on `incubator_sessions` (revoke DELETE grant; the `ALL` policy becomes inert for DELETE). See recommendation below.
- **Separate authorization required:** Yes.

## B3. `incubator_presets` access

- **Evidence:** Round-28 — only a `PUBLIC` SELECT policy; no write policy.
- **Potential risk:** **LOW.**
- **Current implementation behavior:** app only reads presets.
- **Status:** **Already read-only for clients**; no action needed beyond occasional re-verification.
- **Recommended next investigation:** none.
- **Separate authorization required:** No (verification only).

## B4. Anonymous authentication and lack of row ownership

- **Evidence:** Round-28 — 64/65 users are anonymous, all carrying the `authenticated` role; `main.dart` uses `signInAnonymously()`.
- **Potential risk:** **root cause** of B1/B2/B5 — no identity/ownership means every client is equivalent; no isolation is possible.
- **Current implementation behavior:** anonymous sign-in at startup; single global batch model.
- **Status:** **CONFIRMED architectural limitation; a design concern**, not a defect.
- **Recommended next investigation:** separate architectural decision on verified auth + ownership (out of scope for the current remediation series).
- **Separate authorization required:** Yes.

## B5. Broad RLS policies and unrestricted row visibility

- **Evidence:** Round-28 — all 13 policies are `PERMISSIVE` with `true`; anyone reads all rows of all four tables.
- **Potential risk:** **MEDIUM-HIGH** — full read exposure of history/settings/readings.
- **Current implementation behavior:** global single-batch model (no per-user rows to isolate).
- **Status:** **CONFIRMED**, but fixing it requires ownership (tied to B4).
- **Recommended next investigation:** defer to B4.
- **Separate authorization required:** Yes.

## B6. Sensor-reading data producer and future trusted-write architecture

- **Evidence:** Round-30 (no repository writer), Round-31 (empty table, no activity), U1 partially resolved.
- **Potential risk:** if an external producer exists, C-4 now makes it **fail closed**; a future producer needs a deliberate trusted write path.
- **Current implementation behavior:** client INSERT is now revoked; no producer identified.
- **Status:** **UNRESOLVED** for the external-producer question; C-4 is the correct safe default.
- **Recommended next investigation:** identify/design the producer and grant it a narrow write path (e.g., `service_role`) only when one actually exists.
- **Separate authorization required:** Yes.

## B7. Backup and recovery readiness

- **Evidence:** Round-36 §7 — platform backup/PITR availability is **unverified** (plan tier unknown); the component-based backup procedure is documented (`08_backup_and_recovery.md`) but **not executed**.
- **Potential risk:** for future data-affecting changes, a platform restore is not proven available.
- **Current implementation behavior:** C-4's rollback is a single `GRANT` (verified-by-evidence), so no backup was needed for it.
- **Status:** **UNRESOLVED/UNVERIFIED.**
- **Recommended next investigation:** confirm plan tier and backup availability (Dashboard/Management API) before any change that touches data.
- **Separate authorization required:** Yes.

---

# RECOMMENDED NEXT SECURITY WORK ITEM

**Remove client `DELETE` on `incubator_sessions` (B2).**

## Why this should come first

1. **It is a confirmed, active vulnerability** — any anonymous client (role `authenticated`) can delete any session, including the active batch, which erases history and can bypass the single-active guard.
2. **It is safe to remove** — the Flutter app never issues a session DELETE (verified in source), so the change breaks nothing, exactly like C-4 did for `sensor_readings`.
3. **It is tractable now** — unlike `active_settings` (B1) and row-ownership (B4/B5), which require a trusted authorization boundary, this is a simple, reversible privilege/policy change that needs no architectural decision.
4. **It is small and reversible** — analogous to C-4, with a one-statement rollback.

This is the natural continuation of the C-4 remediation pattern: eliminate unused client write/destructive privileges one table at a time, starting with the ones the app does not use.

---

# STOP

Documentation complete. No hosted project was accessed; no SQL, GRANT, REVOKE, migration, or schema change was executed; no application, firmware, configuration, credential, or Git operation was performed. Only this report was written.

Awaiting review and separate authorization before investigating or implementing B2 (or any other item).
