# ROUND-40 — B2 `incubator_sessions` DELETE Restriction Readiness
## Read-only readiness assessment for removing client DELETE on the sessions table

Date: 2026-11-26 · Round: 40 · Type: read-only hosted inspection (MAIN only) + local source review
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed**
Status: **READY FOR SEPARATE TEST IMPLEMENTATION APPROVAL (with a TEST pre-check caveat)**

---

## Part A — MAIN Inspection Findings

### A1. Target confirmation

| Item | Value |
|---|---|
| `current_user` / `session_user` | `postgres` |
| Public table count | **4** (MAIN) |
| `incubator_sessions` owner | `postgres` |
| RLS | enabled (`true`), not forced (`false`) |
| Row count | **1** (a live session exists) |

### A2. Current ACL (verbatim)

```
{postgres=arwdDxtm/postgres, anon=arwdDxtm/postgres, authenticated=arwdDxtm/postgres, service_role=arwdDxtm/postgres}
```

Decode (`arwdDxtm`): `a`=INSERT, `r`=SELECT, `w`=UPDATE, `d`=DELETE, `D`=TRUNCATE, `x`=REFERENCES, `t`=TRIGGER, `m`=MAINTAIN. Grantor is `postgres` for every entry; no grant option; **no PUBLIC entry**.

### A3. DELETE privileges

| Role | Table DELETE grant | Column-level DELETE | Effective DELETE |
|---|---|---|---|
| `anon` | **true** (`has_table_privilege`) | n/a (PostgreSQL has no column DELETE) | **denied by RLS** — no PUBLIC DELETE policy |
| `authenticated` | **true** | n/a | **ALLOWED** — via `"Allow all for authenticated users"` (ALL) |

Explicit column ACL count = **0**. DELETE is table-level only.

**Key nuance:** `anon` already cannot DELETE (no DELETE policy applies to it), but `authenticated` — which includes every anonymous sign-in — **can**. So the exposure is through `authenticated`.

### A4. PUBLIC grants and role memberships

- **PUBLIC grant:** none (the ACL string has no PUBLIC entry).
- **Memberships:** `authenticator` → `anon`, `authenticated`, `service_role` (standard PostgREST switch role). `anon`/`authenticated` have **no** memberships, so no indirect DELETE path exists.

### A5. RLS policies affecting DELETE

| Policy | Cmd | Roles | Effect on DELETE |
|---|---|---|---|
| `Allow all for authenticated users` | **ALL** | `{authenticated}` | **grants DELETE to `authenticated`** |
| `Anyone can insert sessions` | INSERT | `{public}` | none |
| `Anyone can read sessions` | SELECT | `{public}` | none |
| `Anyone can update sessions` | UPDATE | `{public}` | none |

Only the `ALL` policy (role `authenticated`) confers DELETE. There is no PUBLIC DELETE policy.

### A6. Triggers, functions, and indirect deletion paths

- **Triggers on `incubator_sessions`:** none.
- **Foreign keys on `incubator_sessions`:** none (no cascade-delete risk).
- **Functions referencing `incubator_sessions`:** none (MAIN has 0 functions in `public`/`private`).
- **SECURITY DEFINER path:** none.

No indirect path can delete a session other than a direct client DELETE (or an admin/owner role).

### A7. Ownership and original ACL record

Owner `postgres`; original ACL captured verbatim in A2. This is the rollback source.

---

## Part B — Application Dependency Investigation

### B1. Direct `.delete()` calls

A repository-wide search of `lib/` for `.delete(` returned **zero database delete calls**. The only `.remove(` matches are Dart `Map`/`List` operations unrelated to the database:

- `lib/controllers/interruption_inspection_controller.dart:91` — `_pending.remove(...)` (in-memory list)
- `lib/services/test_account_client.dart:34` — `_values.remove(key)` (in-memory map)
- `lib/services/arduino_serial_io.dart:148,155,205` — `_pending.remove(...)` (in-memory map)

### B2. Every `incubator_sessions` operation (all in `lib/services/supabase_service.dart`)

| Line | Method | Operation | Command |
|---|---|---|---|
| 147 | `createSession()` | start a batch | **INSERT** |
| 193 | `getSessions()` | list history | SELECT |
| 206 | `getActiveSession()` | read active batch | SELECT |
| 221 | `getSessionById()` | read one batch | SELECT |
| 238 | `completeSession()` | finish a batch | **UPDATE** |
| 251 | `getTotalSessions()` | count | SELECT |
| 259 | `getCompletedSessions()` | count completed | SELECT |
| 268 | `getTopSpecies()` | aggregate | SELECT |

### B3. Session lifecycle vs DELETE

- **Completion** is an `UPDATE` (`completeSession()` sets `status='Completed'`, `end_date`, `eggs_hatched`) — **not** DELETE.
- **Stopping/restarting/history management** are all read or update operations; none deletes a session.
- There is **no executable code path** that deletes a session.

### B4. Executable vs unused code

All eight `incubator_sessions` calls are live application methods. None of them deletes. No abandoned or commented-out delete path was found.

**Conclusion:** the Flutter application has no dependency on session DELETE. Removing client DELETE cannot break the app.

---

## Part C — TEST Comparison and Rollback Preparation

### C1. TEST session DELETE state (inferred, not re-verified this round)

- Round-20 (`TEST_TO_MAIN_SCHEMA_COMPARISON`) recorded the four legacy tables (including `incubator_sessions`) as **identical** between TEST and MAIN (same policies/grants).
- Round-33 (this session) confirmed TEST's `sensor_readings` still carried the **original** permissive policies and full grants (the machine-centric re-gating was not applied to it).
- **Inference:** TEST's `incubator_sessions` likely also retains `"Allow all for authenticated users"` (ALL) + full grants including DELETE.

**This is inferred, not verified.** A TEST read-only pre-check (mirroring Round-33) must confirm TEST's current `incubator_sessions` ACL and policies before TEST implementation. No TEST access was performed in this round.

### C2. Proposed REVOKE (not executed)

```sql
-- PROPOSED — NOT EXECUTED
BEGIN;
REVOKE DELETE ON TABLE public.incubator_sessions FROM anon;
REVOKE DELETE ON TABLE public.incubator_sessions FROM authenticated;
COMMIT;
```

This is the direct B2 analog of C-4: remove only the unused destructive privilege. It leaves SELECT/INSERT/UPDATE (and all other privileges) intact. The `"Allow all for authenticated users"` (ALL) policy remains but becomes inert for DELETE once the grant is gone.

### C3. Rollback (from the captured original ACL)

```sql
-- PROPOSED — NOT EXECUTED — ROLLBACK
BEGIN;
GRANT DELETE ON TABLE public.incubator_sessions TO anon;
GRANT DELETE ON TABLE public.incubator_sessions TO authenticated;
COMMIT;
```

Executed as `postgres` (the grantor), this restores the exact `arwdDxtm` set (the `d` bit re-added).

### C4. Dependencies and risks

- **No app dependency** on DELETE (Part B).
- **No external writer/deleter found** in the repository (0 functions/triggers).
- **Row count = 1** — the table holds a live session, so removing DELETE protects real data from accidental/attacker erasure.
- **Scope note:** this revokes only DELETE. The redundant `ALL` policy and the broader session write permissions (INSERT/UPDATE) are separate concerns (Round-39 B1/B2) and are out of scope here.

---

## Part D — Readiness Conclusion

**READY FOR SEPARATE TEST IMPLEMENTATION APPROVAL.**

Rationale:

- MAIN evidence is complete: `authenticated` currently holds effective DELETE (grant + `ALL` policy), and no app code or database object depends on it.
- The change is safe-by-construction: the Flutter app never deletes a session.
- The change is minimal and reversible (one `REVOKE` per role; exact `GRANT` rollback).
- Preconditions verified: executor = owner = grantor = `postgres`; no column ACLs; no PUBLIC grant; no triggers/functions/FK.

**Caveat:** TEST's current `incubator_sessions` DELETE state was **not** re-verified this round (no TEST access authorized). A TEST read-only pre-check is required before applying there, consistent with the C-4 flow (Round-33 → Round-34).

---

## Risks and Blockers

| Item | Status |
|---|---|
| App breaks on DELETE removal | **No** — app never deletes |
| External process deletes sessions | **None found** (0 functions/triggers; no repository writer) |
| `ALL` policy remains | Inert for DELETE once grant revoked (out of scope to drop) |
| TEST current state unknown | **Must re-verify in a TEST pre-check** |
| Live session row (count=1) | Protected by the change (no data touched) |

**No blockers for the design; one prerequisite (TEST pre-check) before TEST implementation.**

---

## Operation-Boundary Confirmation

**Explicit confirmation:** only read-only SELECT catalog/metadata queries were executed against MAIN. No data, schema, policy, grant, role, or membership was changed.

- MAIN: read-only SELECT only
- TEST: **NONE**
- INSERT / UPDATE / DELETE / TRUNCATE / DDL / GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Application / firmware / config / credential change: **NONE**
- Migration / deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — readiness assessment complete. The proposed SQL was **not** executed. Awaiting separate authorization to proceed (TEST pre-check, then TEST implementation).
