# ROUND-29 — MAIN Least-Privilege Security Design and Remediation Proposal
## Documentation-only remediation design for the four-table MAIN schema

Date: 2026-11-26 · Round: 29 · Type: local documentation-only design (no hosted access, no SQL execution)
Target: **MAIN** (`egg incubator`, `suopuhgtwyqkpupzvdng`) — design only
Status: **PROPOSED — NOT EXECUTED — AWAITING SECURITY DESIGN DECISION**

---

## 1. Executive Summary

This report proposes a least-privilege access model for the four MAIN tables, based on the verified Round-28 findings. It **does not execute or validate** anything.

**The central constraint:** the app uses **anonymous authentication**, and Supabase assigns anonymous users the **`authenticated`** role. Any external client with the public anon key can mint a new anonymous identity and become `authenticated`. Therefore, **no policy keyed on role or `auth.uid()` can distinguish the legitimate app from an arbitrary anonymous client** while anonymous auth is retained and there is no ownership/device identity.

**What this design can fix without changing the four-table architecture:**

- Remove **session DELETE** from clients (the app never deletes).
- Remove **sensor-reading INSERT** from clients (the app never inserts) — **conditional** on identifying the real producer.
- Make **presets SELECT-only** for clients.
- Remove **TRUNCATE / REFERENCES / TRIGGER** grants from clients.
- Remove **`anon` access** entirely (the app is always signed in before DB use).
- Reduce sequence privileges to **USAGE only** where inserts occur.
- Keep the **global single-active** index and the app's create/read/update flows intact.

**What this design cannot fix while anonymous auth remains:**

- **Settings tampering** — any anonymous client can still update `active_settings`.
- **Session manipulation** — any anonymous client can still create/complete sessions.
- **Full read exposure** — any anonymous client can still read all rows.
- **Fabricated readings** — if the producer is unknown, removing INSERT may break it; if it uses `authenticated`, it is equally forgeable.

**Verdict:** this is a meaningful **blast-radius reduction**, not a complete security fix. It is **not** production-ready and must not be described as such. A trusted authorization boundary (verified identity + ownership, or a server-side writer) is required to close the remaining gaps — and that is explicitly out of scope here (no per-user ownership, membership, multi-incubator, or email auth).

**Recommendation:** approve the design direction only after (a) the sensor producer is identified and (b) a separate security design decision accepts the residual anonymous-auth risk. Then rehearse in TEST before any MAIN change.

---

## 2. Scope and Authorization Boundaries

**Authorized for this round:** local repository inspection; reading schema/migrations/policies/Flutter source; reviewing Round-28; preparing SQL for human review; writing this one report.

**Not authorized (and not performed):** connecting to MAIN or TEST; running SQL; executing migrations; creating/altering/dropping objects; changing policies/grants/roles/auth/config; inspecting credentials/`.env`/`.temp`/tokens; starting Docker/PostgreSQL/Supabase; changing Flutter/Arduino/firmware; integration tests/backup/restore; Git operations.

**Architecture constraint:** Round-23 approval remains in effect — retain the four MAIN tables, do not migrate the five TEST tables, keep the machine-centric package paused. This round grants **no implementation authorization**.

---

## 3. Round-28 Security Findings (primary evidence)

All items below are **VERIFIED** by Round-28's live read-only MAIN inspection unless marked otherwise.

| # | Finding | Status |
|---|---|---|
| F1 | Four tables: `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings` | VERIFIED |
| F2 | RLS enabled on all four; **not forced**; owner `postgres` | VERIFIED |
| F3 | **13 policies**, all **PERMISSIVE**, all conditions `true`/absent | VERIFIED |
| F4 | `anon` and `authenticated` hold **all 7 table privileges** on all four tables | VERIFIED |
| F5 | 64 anonymous users exist, all with role **`authenticated`** | VERIFIED |
| F6 | App startup uses `signInAnonymously()` | VERIFIED (source) |
| F7 | `incubator_sessions` has an **ALL** policy for `authenticated` → includes **DELETE** | VERIFIED |
| F8 | Anyone (`public`) can **INSERT** sensor readings | VERIFIED |
| F9 | Anyone (`public`) can **SELECT** all rows of all four tables | VERIFIED |
| F10 | Anyone (`public`) can **INSERT/UPDATE** active settings | VERIFIED |
| F11 | App never deletes sessions, never inserts sensor readings, never writes presets | VERIFIED (source) |
| F12 | App needs SELECT/INSERT/UPDATE on sessions and active settings; SELECT on presets and sensor readings | VERIFIED (source) |
| F13 | Global single-active index `incubator_sessions_single_active` exists | VERIFIED (Round-20/24) |
| F14 | Sensor-reading **producer is unknown** | NOT VERIFIED |
| F15 | Auth provider/JWT config unreadable via DB (`auth.instances` empty) | NOT VERIFIED |

**Assumption (not verified):** the current anonymous model is intended to remain for the prototype. If that changes, this design's role choices change.

---

## 4. Current Flutter Database Access Requirements

### 4.1 Authentication startup

- `lib/main.dart:30–33` initializes Supabase with the public anon key.
- `lib/main.dart:35–38` calls `signInAnonymously()` if there is no session, **before** `runApp`.
- Consequence: **all database calls occur after sign-in**, so the app operates as `authenticated`, not `anon`. No pre-auth DB query was found.

### 4.2 Exact operations by table

| Table | Operation | Method / line | Required commands |
|---|---|---|---|
| `incubator_presets` | read all, ordered by id | `getPresets()` `supabase_service.dart:56–62` | SELECT |
| `active_settings` | read first row | `updateActiveSettings()` `:72–76` | SELECT |
| `active_settings` | update first row | `:79–87` | UPDATE |
| `active_settings` | insert when none | `:89–94` | INSERT |
| `incubator_sessions` | read active (limit 1) | `getActiveSession()` `:204–213` | SELECT |
| `incubator_sessions` | insert new Active | `createSession()` `:146–156` | INSERT |
| `incubator_sessions` | read history | `getSessions()` `:191–197` | SELECT |
| `incubator_sessions` | read by id | `getSessionById()` `:219–227` | SELECT |
| `incubator_sessions` | update to Completed | `completeSession()` `:232–245` | UPDATE |
| `incubator_sessions` | counts / top species | `:249–283` | SELECT |
| `sensor_readings` | read latest | `getLatestReading()` `:287–296` | SELECT |

**Verified absences:** no `.delete()` on any table; no insert/update on `sensor_readings`; no write to `incubator_presets`; no `.rpc()`, no Edge Function invocation, no realtime channel in `lib/` (grep: 13 `.from()` calls, all in `supabase_service.dart`).

### 4.3 Sensor-reading producer

The app **reads but never writes** `sensor_readings`. A repository search found:
- `supabase/functions/_shared/bridge-monitoring.mjs:22` and `bridge-sync-core.mjs:113–173` reference `current_temperature`/`current_humidity` in a **local candidate bridge** (not deployed, not called by the Flutter app).
- No local evidence that the Arduino writes to Supabase; the Arduino has no network stack and is driven over USB serial.

**Conclusion:** the producer is **NOT VERIFIED**. This directly constrains the sensor-INSERT revocation proposal (see §11, Group C-4).

---

## 5. Proposed Least-Privilege Access Matrix

**PROPOSED — NOT EXECUTED.** `service_role` and the `postgres` owner are administrative and retain their existing rights (not shown as client access).

| Table | `PUBLIC` | `anon` | `authenticated` | Future trusted producer |
|---|---|---|---|---|
| `active_settings` | none | **none** | SELECT, INSERT, UPDATE | none |
| `incubator_presets` | none | **none** | SELECT | none |
| `incubator_sessions` | none | **none** | SELECT, INSERT, UPDATE | none |
| `sensor_readings` | none | **none** | SELECT | INSERT *(conditional — not granted now)* |
| Any table: DELETE | none | none | **none** | admin only |
| Any table: TRUNCATE | none | none | **none** | admin only |
| Any table: REFERENCES | none | none | **none** | admin only |
| Any table: TRIGGER | none | none | **none** | admin only |

**Sequence matrix (proposed):**

| Sequence | `anon` | `authenticated` | Notes |
|---|---|---|---|
| `active_settings_id_seq` | none | **USAGE** | needed for identity INSERT |
| `incubator_sessions_id_seq` | none | **USAGE** | needed for identity INSERT |
| `incubator_presets_id_seq` | none | none | app never inserts presets |
| `sensor_readings_id_seq` | none | none | no client inserts; future producer would need USAGE |

**Why `true` remains in the policies:** the current architecture has **one global batch** and no per-user rows. The least-privilege gain is at the **command/role** level, not row filtering. A row predicate would require ownership/device identity, which is out of scope and would change the approved architecture.

**Future trusted producer — evidence required before any grant:**
1. Identify the exact writer (service, script, firmware bridge, or manual process).
2. Confirm it uses `service_role` (which bypasses RLS) or a dedicated non-login role.
3. Define its credential handling (never in Flutter/firmware).
4. Add a minimal `INSERT` grant + policy only for that role.
5. Verify the row shape and provenance (`recorded_at`, validity flags) — the current table has no validity/source columns, so provenance cannot be proven.

Until then, **do not grant** sensor INSERT to any client role.

---

## 6. Proposed RLS Policy Design

**PROPOSED — NOT EXECUTED.** Replace the 13 permissive policies with **8 command-scoped, `authenticated`-only** policies. No `anon` or `public` policies. No DELETE policy. No sensor INSERT policy. No preset write policy.

| # | Table | Policy (proposed) | Command | Role | USING | WITH CHECK |
|---|---|---|---|---|---|---|
| P1 | `active_settings` | `active_settings_select_authenticated` | SELECT | `authenticated` | `true` | — |
| P2 | `active_settings` | `active_settings_insert_authenticated` | INSERT | `authenticated` | — | `true` |
| P3 | `active_settings` | `active_settings_update_authenticated` | UPDATE | `authenticated` | `true` | `true` |
| P4 | `incubator_presets` | `incubator_presets_select_authenticated` | SELECT | `authenticated` | `true` | — |
| P5 | `incubator_sessions` | `incubator_sessions_select_authenticated` | SELECT | `authenticated` | `true` | — |
| P6 | `incubator_sessions` | `incubator_sessions_insert_authenticated` | INSERT | `authenticated` | — | `true` |
| P7 | `incubator_sessions` | `incubator_sessions_update_authenticated` | UPDATE | `authenticated` | `true` | `true` |
| P8 | `sensor_readings` | `sensor_readings_select_authenticated` | SELECT | `authenticated` | `true` | — |

**Deliberate omissions:**
- **No DELETE policy** on any table → deletes denied by RLS even if a grant were accidentally present.
- **No INSERT policy** on `sensor_readings` → clients cannot fabricate readings.
- **No INSERT/UPDATE/DELETE** on `incubator_presets` → reference data is read-only.
- **No `anon`/`public` policies** → unauthenticated access denied.

**Residual limitation:** P1–P3 and P5–P7 still allow any anonymous client (which is `authenticated`) to read and modify settings/sessions. That is inherent to anonymous auth and cannot be fixed by policy shape alone.

---

## 7. Proposed PostgreSQL Grant Design

**PROPOSED — NOT EXECUTED.** Grants are the **ceiling**; RLS is the **gate**. Both must allow an operation.

### 7.1 Table grants

```sql
-- PROPOSED — NOT EXECUTED
REVOKE ALL ON TABLE public.active_settings FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.active_settings TO authenticated;

REVOKE ALL ON TABLE public.incubator_presets FROM anon, authenticated;
GRANT SELECT ON TABLE public.incubator_presets TO authenticated;

REVOKE ALL ON TABLE public.incubator_sessions FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.incubator_sessions TO authenticated;

REVOKE ALL ON TABLE public.sensor_readings FROM anon, authenticated;
GRANT SELECT ON TABLE public.sensor_readings TO authenticated;
```

**Intended effect:** removes DELETE, TRUNCATE, REFERENCES, TRIGGER, and all `anon` table access; leaves only the commands the app uses. **Risk:** sensor INSERT removal is conditional on the producer (§11 C-4).

### 7.2 Sequence grants

```sql
-- PROPOSED — NOT EXECUTED
REVOKE ALL ON SEQUENCE public.active_settings_id_seq FROM anon, authenticated;
GRANT USAGE ON SEQUENCE public.active_settings_id_seq TO authenticated;

REVOKE ALL ON SEQUENCE public.incubator_sessions_id_seq FROM anon, authenticated;
GRANT USAGE ON SEQUENCE public.incubator_sessions_id_seq TO authenticated;

REVOKE ALL ON SEQUENCE public.incubator_presets_id_seq FROM anon, authenticated;
REVOKE ALL ON SEQUENCE public.sensor_readings_id_seq FROM anon, authenticated;
```

**Intended effect:** identity inserts still work (`USAGE` suffices for `nextval`); clients cannot `SELECT`/`UPDATE` sequences. **Risk:** some client/driver paths could expect `SELECT` on sequences; test in TEST first.

### 7.3 What remains for administration

- `service_role`: keep existing `ALL` (backups, admin, future trusted writer).
- `postgres` owner: keep existing rights.
- Do **not** revoke `USAGE` on schema `public` from `PUBLIC` in this proposal — table grants are the effective ceiling, and schema-wide changes risk unrelated tooling.

### 7.4 Grants vs RLS (explicit distinction)

| Layer | Question answered | Effect of removal |
|---|---|---|
| **GRANT** | May this role *attempt* the command on this table? | Command fails before RLS is evaluated |
| **RLS policy** | *Which rows* / *which new rows* are allowed? | Command is denied (default deny) even with a grant |
| **TRUNCATE** | Table-level only | **RLS does not apply**; grants are the only control |
| **REFERENCES / TRIGGER** | DDL-adjacent rights | Not filtered by RLS; not needed by the app |

A table with a grant but no policy is **denied** by RLS. A policy without a grant is **denied** by the grant check. Least privilege needs both layers aligned.

---

## 8. Anonymous Authentication Considerations

**What can be secured while retaining anonymous auth:**
- Command scope (no DELETE, no sensor INSERT, no preset writes).
- Removal of `anon` (pre-sign-in) access.
- Removal of dangerous table privileges (TRUNCATE/REFERENCES/TRIGGER).
- Read-only reference data.

**What cannot be secured:**
- **Identity/authorization.** Every anonymous client is a new `authenticated` user. There is no way to tell the app from an attacker.
- **Settings integrity.** Any anonymous client can call UPDATE on `active_settings`.
- **Session integrity.** Any anonymous client can insert/complete sessions.
- **Read confidentiality.** Any anonymous client can read all rows.
- **Sensor authenticity.** If the producer uses `authenticated`/`anon`, readings are equally forgeable; if it uses `service_role`, the client path can be closed.

**Explicit warning:** revoking `anon` grants alone does **not** secure the app, because the app does not use `anon` — it uses `authenticated` after anonymous sign-in. The meaningful change is command-scoping the `authenticated` policies and grants.

**Dependency:** if anonymous sign-in is ever disabled, the app loses DB access (fail closed). That is acceptable for security but is a product decision.

---

## 9. Incubation Settings and Sensor-Reading Protection

### 9.1 Incubation settings (`active_settings`)

- The table holds **safety-relevant** targets (temperature, humidity, days).
- The current global prototype has **no trusted authorization boundary**: no owner, no device identity, no server-side write path.
- Therefore, **any anonymous client can change setpoints**. This cannot be fixed by grants/RLS while retaining anonymous auth and the global model.
- Options (all requiring separate architectural decisions, not proposed for implementation here):
  1. Move settings writes behind a **trusted backend** (Edge Function with `service_role` + a real authorization check). This requires a trusted identity or device credential — neither exists today.
  2. Add **verified auth + ownership** (explicitly out of scope; would change the approved architecture).
  3. Accept the risk for the prototype and document it.
- **Do not invent a device identity or a secret embedded in the app** — a secret in a distributed Flutter app is not a trust boundary.

### 9.2 Sensor readings (`sensor_readings`)

- The app needs **SELECT only**.
- The producer is **unknown**. Do not assume the Arduino writes to Supabase — it has no network stack.
- **Proposed:** client roles get SELECT only; INSERT reserved for a future trusted producer (service_role or dedicated role).
- **Blocker:** before revoking INSERT from `authenticated`/`anon`, confirm the producer's role. If an unknown producer currently uses the anon key, revocation breaks it. This is the single most important unresolved dependency in this design.

---

## 10. RLS FORCE Assessment

**Recommendation: do NOT include `FORCE ROW LEVEL SECURITY` in the initial remediation. Evaluate separately.**

**What it does:** `ALTER TABLE ... FORCE ROW LEVEL SECURITY` makes RLS apply to the **table owner** as well (unless the role has `BYPASSRLS` or is superuser).

**Implications:**
- The app uses `anon`/`authenticated`, so **FORCE does not change app behavior**.
- `postgres` owner and `service_role` may have `BYPASSRLS` in Supabase; if so, FORCE has little effect on them. **This must be verified** (`SELECT rolname, rolbypassrls FROM pg_roles ...`) before relying on it.
- If the owner lacks `BYPASSRLS`, FORCE can **break administrative/migration/backup paths** that assume owner bypass — a serious operational risk.
- FORCE does **not** solve the anonymous-auth problem; it only hardens against owner-role bypass.

**Proposed (optional, gated):**

```sql
-- PROPOSED — NOT EXECUTED — OPTIONAL, REQUIRES BYPASS ASSESSMENT
ALTER TABLE public.active_settings     FORCE ROW LEVEL SECURITY;
ALTER TABLE public.incubator_presets   FORCE ROW LEVEL SECURITY;
ALTER TABLE public.incubator_sessions  FORCE ROW LEVEL SECURITY;
ALTER TABLE public.sensor_readings     FORCE ROW LEVEL SECURITY;
```

**Preconditions:** verify `rolbypassrls` for `postgres`/`service_role`; test migrations/backups/admin queries in an isolated environment; confirm no legitimate owner-bypass workflow.

---

## 11. Proposed SQL — Not Executed

> **ALL STATEMENTS BELOW ARE PROPOSED — NOT EXECUTED.**
> They have **not** been run against MAIN or TEST, **not** validated, and **not** tested. Do not apply without a separate written authorization, a TEST rehearsal, and a verified backup.

### Group A — Drop the 13 legacy permissive policies

```sql
-- PROPOSED — NOT EXECUTED
DROP POLICY IF EXISTS "Allow all for authenticated users"        ON public.incubator_sessions;
DROP POLICY IF EXISTS "Anyone can insert sessions"               ON public.incubator_sessions;
DROP POLICY IF EXISTS "Anyone can read sessions"                 ON public.incubator_sessions;
DROP POLICY IF EXISTS "Anyone can update sessions"               ON public.incubator_sessions;

DROP POLICY IF EXISTS "Anyone can insert active settings"        ON public.active_settings;
DROP POLICY IF EXISTS "Anyone can read active settings"          ON public.active_settings;
DROP POLICY IF EXISTS "Anyone can update active settings"        ON public.active_settings;
DROP POLICY IF EXISTS "Authenticated users can insert settings"  ON public.active_settings;
DROP POLICY IF EXISTS "Authenticated users can read settings"    ON public.active_settings;
DROP POLICY IF EXISTS "Authenticated users can update settings"  ON public.active_settings;

DROP POLICY IF EXISTS "Anyone can insert sensor readings"        ON public.sensor_readings;
DROP POLICY IF EXISTS "Anyone can read sensor readings"          ON public.sensor_readings;

DROP POLICY IF EXISTS "Anyone can read presets"                  ON public.incubator_presets;
```

**Effect:** removes all permissive access. **Compatibility risk:** if the new policies are not created in the same transaction, the app loses access until Group B runs. Apply Groups A+B atomically.

### Group B — Create the 8 least-privilege policies

```sql
-- PROPOSED — NOT EXECUTED
CREATE POLICY active_settings_select_authenticated
  ON public.active_settings FOR SELECT TO authenticated USING (true);
CREATE POLICY active_settings_insert_authenticated
  ON public.active_settings FOR INSERT TO authenticated WITH CHECK (true);
CREATE POLICY active_settings_update_authenticated
  ON public.active_settings FOR UPDATE TO authenticated USING (true) WITH CHECK (true);

CREATE POLICY incubator_presets_select_authenticated
  ON public.incubator_presets FOR SELECT TO authenticated USING (true);

CREATE POLICY incubator_sessions_select_authenticated
  ON public.incubator_sessions FOR SELECT TO authenticated USING (true);
CREATE POLICY incubator_sessions_insert_authenticated
  ON public.incubator_sessions FOR INSERT TO authenticated WITH CHECK (true);
CREATE POLICY incubator_sessions_update_authenticated
  ON public.incubator_sessions FOR UPDATE TO authenticated USING (true) WITH CHECK (true);

CREATE POLICY sensor_readings_select_authenticated
  ON public.sensor_readings FOR SELECT TO authenticated USING (true);
```

**Effect:** only signed-in users may read; only the app's commands are allowed; no DELETE, no sensor INSERT, no preset writes. **Compatibility risk:** pre-sign-in queries would fail (none exist in current app).

### Group C — Table grants

```sql
-- PROPOSED — NOT EXECUTED
REVOKE ALL ON TABLE public.active_settings FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.active_settings TO authenticated;

REVOKE ALL ON TABLE public.incubator_presets FROM anon, authenticated;
GRANT SELECT ON TABLE public.incubator_presets TO authenticated;

REVOKE ALL ON TABLE public.incubator_sessions FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.incubator_sessions TO authenticated;

-- C-4: CONDITIONAL — see unresolved decision U1 (sensor producer).
REVOKE ALL ON TABLE public.sensor_readings FROM anon, authenticated;
GRANT SELECT ON TABLE public.sensor_readings TO authenticated;
```

**Effect:** aligns the grant ceiling with the policies; removes DELETE/TRUNCATE/REFERENCES/TRIGGER and `anon`. **Compatibility risk:** C-4 may break an unknown sensor producer.

### Group D — Sequence grants

```sql
-- PROPOSED — NOT EXECUTED
REVOKE ALL ON SEQUENCE public.active_settings_id_seq FROM anon, authenticated;
GRANT USAGE ON SEQUENCE public.active_settings_id_seq TO authenticated;

REVOKE ALL ON SEQUENCE public.incubator_sessions_id_seq FROM anon, authenticated;
GRANT USAGE ON SEQUENCE public.incubator_sessions_id_seq TO authenticated;

REVOKE ALL ON SEQUENCE public.incubator_presets_id_seq FROM anon, authenticated;
REVOKE ALL ON SEQUENCE public.sensor_readings_id_seq FROM anon, authenticated;
```

**Effect:** inserts still work; sequence metadata is not client-visible. **Compatibility risk:** low; verify in TEST.

### Group E — Default privileges (OPTIONAL)

```sql
-- PROPOSED — NOT EXECUTED — OPTIONAL
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM anon, authenticated;
```

**Effect:** future objects created by `postgres` will not auto-grant to clients. **Compatibility risk:** may affect Supabase tooling or future migrations; needs review. Depends on unresolved decision U5.

### Group F — RLS FORCE (OPTIONAL, GATED)

See §10. Not recommended initially; requires `rolbypassrls` verification.

### Group G — Verification queries (read-only)

```sql
-- PROPOSED — NOT EXECUTED — READ-ONLY VERIFICATION
SELECT tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname='public'
  AND tablename IN ('active_settings','incubator_presets','incubator_sessions','sensor_readings')
ORDER BY tablename, policyname;

SELECT table_name, grantee, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema='public'
  AND table_name IN ('active_settings','incubator_presets','incubator_sessions','sensor_readings')
  AND grantee IN ('anon','authenticated')
ORDER BY table_name, grantee, privilege_type;

SELECT c.relname, c.relrowsecurity, c.relforcerowsecurity
FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='public'
  AND c.relname IN ('active_settings','incubator_presets','incubator_sessions','sensor_readings');

SELECT has_table_privilege('authenticated','public.sensor_readings','INSERT') AS auth_can_insert_sensor,
       has_table_privilege('authenticated','public.incubator_sessions','DELETE') AS auth_can_delete_sessions;
```

**Effect:** none (read-only). **Risk:** none; still requires authorization to run against a hosted project.

---

## 12. Compatibility and Risk Assessment

| Change | Classification | Notes |
|---|---|---|
| Drop 13 legacy policies + create 8 authenticated policies (A+B) | **Compatible** with current Flutter source | App is always signed in before DB use; no pre-auth query |
| Revoke `anon` table access (C) | **Compatible** | App uses `authenticated`; fails closed if sign-in fails |
| Remove session DELETE (A+B+C) | **Compatible** | App never deletes; `completeSession` is UPDATE |
| Remove sensor INSERT (C-4) | **Potentially breaking / requires trusted producer** | Producer unknown; may break an external writer |
| Presets SELECT-only (B+C) | **Compatible** | App only reads presets |
| Remove TRUNCATE/REFERENCES/TRIGGER (C) | **Compatible** | App never uses them |
| Sequence USAGE-only (D) | **Compatible** (verify in TEST) | `nextval` needs USAGE; app doesn't read sequences |
| Default privilege revokes (E) | **Requires additional decision** | May affect tooling/future objects |
| FORCE RLS (F) | **Potentially breaking for admin/migration** | Verify `rolbypassrls`; test backups/migrations |
| Settings/session write restriction | **Cannot be safely decided with current evidence** | No trusted boundary; anonymous auth makes all clients equivalent |

**Global single-active preservation:** none of the proposed changes touches `incubator_sessions_single_active` or the create/complete flow. The index and the app's `23505` handling remain intact.

**No per-user ownership, membership, multi-incubator, or email auth is introduced.**

---

## 13. Unresolved Decisions

| ID | Decision | Why it blocks |
|---|---|---|
| U1 | **Who/what inserts `sensor_readings`?** | C-4 cannot be applied safely until the producer's role is known |
| U2 | Is anonymous auth a **permanent** prototype choice? | Determines whether a trusted boundary is worth building |
| U3 | Is a **trusted backend** (Edge Function/service_role) acceptable for settings/session writes? | Only way to stop anonymous tampering without ownership |
| U4 | Should presets be readable **pre-auth**? | Current app signs in first; affects `anon` revocation |
| U5 | Should **default privileges** be changed? | Tooling/future-migration impact |
| U6 | Should **FORCE RLS** be adopted? | Admin/migration/backup impact; `rolbypassrls` unknown |
| U7 | Is **verified auth + ownership** ever required? | Would change the approved architecture; out of scope now |
| U8 | What is the **backup/restore** plan before any change? | Required safety precondition |

---

## 14. Recommended Implementation Sequence

**Documentation/decision phase (this round):**
1. Review this design and resolve U1–U8.
2. Record a **separate security design decision** accepting the residual anonymous-auth risk (or choosing a trusted boundary).

**Rehearsal phase (separate authorization required):**
3. Apply Groups A+B+C+D to **TEST** only, in one transaction.
4. Run the Flutter flows (presets, settings, create/active/complete/history, sensor read) against TEST.
5. Run Group G verification queries; confirm no `anon` access, no DELETE, no sensor INSERT, no TRUNCATE.
6. Confirm the global single-active behavior and `23505` handling still work.

**MAIN phase (separate authorization required):**
7. Take and verify a backup (Round-27 plan).
8. Apply the rehearsed SQL to MAIN in one transaction.
9. Re-run Group G verification and a smoke test.
10. Document the new posture; update Round-28's findings.

**Later hardening (separate decision):**
11. Evaluate FORCE RLS and default privileges.
12. Decide on a trusted sensor producer and, if chosen, grant it minimal INSERT.

---

## 15. Final Operation-Boundary Confirmation

**Explicit confirmation:** no hosted project was accessed; no SQL or migration was executed; no database, application, configuration, firmware, or hardware change was made.

- MAIN/TEST connection: **NONE**
- SQL execution: **NONE**
- Migration/package execution: **NONE**
- DDL/DML/policy/grant/role/auth change: **NONE**
- Credential/`.env`/`.temp`/secret inspection: **NONE**
- Docker/PostgreSQL/Supabase startup: **NONE**
- Flutter/Arduino/firmware change: **NONE**
- Integration tests/backup/restore: **NONE**
- Git operations: **NONE**
- Files written: **only this report**

**STOP** — documentation and proposals only. No remediation, hosted inspection, integration testing, backup, restore, or implementation was started. Awaiting explicit review and separate authorization.

---

## Final Recommendations

**Safest proposed model for the current prototype:** `authenticated`-only, command-scoped policies with matching grants — SELECT/INSERT/UPDATE on `active_settings` and `incubator_sessions`; SELECT on `incubator_presets` and `sensor_readings`; **no DELETE, no TRUNCATE/REFERENCES/TRIGGER, no `anon` access**; sequence `USAGE` only where inserts occur.

**Addressable without changing the four-table architecture:**
- Session DELETE removal.
- Sensor INSERT removal *(once the producer is known)*.
- Preset write removal.
- Excessive privilege removal (TRUNCATE/REFERENCES/TRIGGER, `anon`).
- Sequence over-privilege.
- Public read exposure **partially** (any anonymous sign-in can still read).

**Not fully addressable without a trusted authorization boundary or trusted sensor producer:**
- Settings tampering by anonymous clients.
- Session creation/completion by anonymous clients.
- Full read exposure to any anonymous client.
- Sensor authenticity.

**Review before any implementation authorization:** U1 (sensor producer), U2 (anonymous-auth permanence), U3 (trusted backend), U5/U6 (default privileges/FORCE RLS), U8 (backup), plus TEST rehearsal results.

**Separate security design decision needed?** **Yes.** The proposed changes alter access control and depend on unresolved architecture (sensor producer, trusted boundary). They must not be applied under the existing architectural approval alone.

**Production readiness:** **not claimed.** This is a risk-reduction design, not a certification.
