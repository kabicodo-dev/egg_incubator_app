# ROUND-45 — Remaining Security Risks: Focused Triage
## What can still be safely done before Nov 29, 2026 — and what must be deferred

Date: 2026-11-27 · Round: 45 · Type: read-only investigation (MAIN only) + documentation
Target: **MAIN** — project `egg incubator`, ref `suopuhgtwyqkpupzvdng`
TEST: **not accessed**
Status: **TRIAGE COMPLETE — no meaningful permission-only fix remains; only inert-grant cleanup is safely doable**

---

## 1. Executive Summary

After C-4 (`sensor_readings` INSERT) and B2 (`incubator_sessions` DELETE), the remaining MAIN backend risks fall into two groups:

1. **Meaningful risks that require an architectural change (defer).** `active_settings` write exposure (B1), anonymous identity (B4), and broad read visibility (B5) all stem from the same root cause — anonymous sign-in grants every client the `authenticated` role, and the app legitimately depends on the open write/read paths. None of these can be closed by a permission change without breaking the app, and none can be implemented *and* verified before Nov 29.

2. **Inert-grant cleanup (safe, low value).** `active_settings` and `incubator_presets` still carry full table grants, but RLS already denies the operations the app doesn't use (DELETE on settings; INSERT/UPDATE/DELETE on presets). Revoking these dead grants is safe and non-breaking, but is **defense-in-depth only** — it does not change effective access.

`B6` (sensor producer) is effectively resolved for now: C-4 remains the secure default and no writer exists. `B7` (backup) remains unverified and is a prerequisite for any future meaningful change.

**Recommended next task:** complete the inert-grant cleanup (revoke unused DELETE on `active_settings`, unused write grants on `incubator_presets`) as a final, safe, reversible least-privilege hygiene pass — while explicitly noting it does not mitigate the write/visibility risks.

---

## 2. Current Verified Status of Each Risk (re-confirmed 2026-11-27)

| Risk | Current state (read-only, today) | Effective exposure |
|---|---|---|
| **B1** `active_settings` | ACL `arwdDxtm` (full) to anon/authenticated; 6 permissive policies (PUBLIC + authenticated INSERT/SELECT/UPDATE); no DELETE policy; 1 row | Any client can SELECT/INSERT/UPDATE setpoints; DELETE RLS-denied |
| **B4** anonymous auth | `main.dart:37` still `signInAnonymously()`; `account_auth_service.dart` (signUp/signInWithPassword) present but **not wired**; no ownership columns in MAIN | Every client is `authenticated`; no identity/ownership isolation |
| **B5** broad RLS | 13 policies total, **all PERMISSIVE** (active_settings 6, sessions 4, sensor 2, presets 1) | Anyone reads all rows of all 4 tables |
| **B6** sensor producer | `sensor_readings` ACL `rwdDxtm` (C-4 in place), **0 rows**; no writer in repo (Round-30/31) | No client can insert; no producer identified |
| **B7** backup/recovery | Plan tier unknown; component procedure documented (`08_backup_and_recovery.md`) but not executed; no restore test | Unverified |

Table ACLs today:
- `active_settings`: `{postgres=arwdDxtm, anon=arwdDxtm, authenticated=arwdDxtm, service_role=arwdDxtm}`
- `incubator_presets`: `{postgres=arwdDxtm, anon=arwdDxtm, authenticated=arwdDxtm, service_role=arwdDxtm}`
- `incubator_sessions`: `{postgres=arwdDxtm, anon=arwDxtm, authenticated=arwDxtm, service_role=arwdDxtm}` (B2)
- `sensor_readings`: `{postgres=arwdDxtm, anon=rwdDxtm, authenticated=rwdDxtm, service_role=arwdDxtm}` (C-4)

---

## 3. Evidence Sources and Dates

- Round-42 (2026-11-27): B1 `active_settings` full inspection (structure, grants, policies, app requirements).
- Round-43/44 (2026-11-27): B2 `incubator_sessions` re-verification + implementation.
- Round-28 (2026-11-26): full 13-policy inventory, anonymous-auth counts, grants.
- Round-30/31 (2026-11-26): sensor producer investigation + activity observation.
- Round-36 §7 (2026-11-26): backup/recovery assessment.
- Round-37/38 (2026-11-26): C-4 MAIN implementation + verification.
- Live re-confirmation this round: four-table ACLs, policy counts, row counts, `signInAnonymously()`.

---

## 4. Risks That Can Be Safely Mitigated Before Nov 29 (inert-grant cleanup)

These are the only remaining **permission-only** changes that are safe and non-breaking. They are **defense-in-depth**, not material security improvements, because RLS already denies the affected operations.

### 4.1 `active_settings` — revoke unused DELETE

- App requires SELECT/INSERT/UPDATE (Round-42); it never deletes.
- No DELETE policy exists, so DELETE is already RLS-denied; the `arwdDxtm` DELETE grant is dead.
- **Effect on app:** none (no `.delete()` on settings; RLS already blocked it).
- **Proposed (NOT EXECUTED):** `REVOKE DELETE ON TABLE public.active_settings FROM anon, authenticated;`

### 4.2 `incubator_presets` — revoke unused write grants

- App only reads presets (`getPresets()`); it never inserts/updates/deletes.
- Only a SELECT policy exists, so INSERT/UPDATE/DELETE are already RLS-denied; the full grant is dead.
- **Effect on app:** none (read-only path unaffected).
- **Proposed (NOT EXECUTED):** `REVOKE INSERT, UPDATE, DELETE ON TABLE public.incubator_presets FROM anon, authenticated;`

**Verification required (later, authorized):** re-read ACL (`arwDxtm` for settings; `rDxtm`… i.e. SELECT/TRUNCATE/REFERENCES/TRIGGER for presets), `has_table_privilege` false for the revoked commands, `getPresets()`/`updateActiveSettings()` still function, and RLS policies unchanged.

> **Honest caveat:** neither change closes B1's real risk (settings *writes*) or B5 (read exposure). They only remove grants that RLS already neutralized.

---

## 5. Risks Requiring Architectural Change (defer)

### B1 (settings write control) — DEFER
The app legitimately INSERTs/UPDATEs `active_settings`, so restricting writes requires a trusted boundary: verified (non-anonymous) identity + ownership, or a server-side writer (Edge Function + `service_role`). Not feasible via grants/RLS.

### B4 (identity/ownership) — DEFER
`signInAnonymously()` is the app's auth model; the smallest viable transition is wiring verified email auth (`account_auth_service.dart` is already scaffolded) plus adding `owner_user_id` and owner-based RLS to sessions/settings. That is a multi-table schema + auth + app change — **not realistically implementable and verifiable before Nov 29.**

### B5 (read visibility) — DEFER
Restricting reads requires `auth.uid()` ownership predicates, which depend on B4. Presets are reference data (appropriately public); sessions/settings/readings are the sensitive data. No safe policy-only fix exists without breaking the app's read paths.

---

## 6. B6 — Sensor-Reading Producer: resolved for now

- No operational trusted component inserts readings (Round-30; no Arduino networking; bridge disabled/undeployed).
- `sensor_readings` is empty (0 rows) and C-4 keeps client INSERT revoked.
- **C-4 must remain in place** as the secure default. No writer should be enabled without a separate design + authorization.

---

## 7. B7 — Backup and Recovery: unverified

- Platform daily backups/PITR are documented by Supabase, but **MAIN's plan tier and backup existence are unverified** (no Dashboard/Management API access this round).
- The component-based procedure (`08_backup_and_recovery.md`) is documented but **not executed**; no restore test has been performed.
- **Minimum evidence for recovery readiness:** (1) confirm plan tier, (2) confirm a backup exists with a timestamp, or (3) perform/verify a restore rehearsal. None of these is a SQL fix and none was performed.
- Note: for the C-4/B2/inert-grant changes already applied, recovery is a single exact `GRANT` (verified), so a platform backup was not required for those metadata-only changes.

---

## 8. Recommended Next Task

**Complete the inert-grant cleanup** (Section 4): revoke unused DELETE on `active_settings` and unused INSERT/UPDATE/DELETE on `incubator_presets`.

**Why:** it is the only remaining security-relevant work that (a) is safe and non-breaking, (b) is squarely in the permission domain already proven by C-4/B2, and (c) completes a consistent least-privilege baseline (no client carries a grant for an operation RLS already denies). It is **low-risk and reversible**, with a one-statement rollback per table.

**Precise scope:** two `REVOKE` statements only; no policy, role, schema, or app change.

**Do not conflate this with B1.** It does **not** restrict settings writes or read visibility; those remain deferred to B4.

---

## 9. Proposed Execution Sequence (separate authorization gates)

1. **Gate 1 — approval:** approve the two `REVOKE` statements (Section 4).
2. **Gate 2 — implementation:** execute on MAIN, one transaction; then read-only verify ACLs and `has_table_privilege`.
3. **Gate 3 — verification:** behavioral checks (optional, low value here since RLS already denied) and Flutter compatibility (presets read, settings write still work).
4. **Parallel prerequisite — B7:** separately confirm the Supabase plan tier and establish a verified backup before any future architectural (B4) work.

---

## 10. Verified vs Historical vs Unresolved

| Item | Classification |
|---|---|
| Four-table ACLs, policy counts, row counts | **VERIFIED (2026-11-27, this round)** |
| `signInAnonymously()` at `main.dart:37` | **VERIFIED (source, this round)** |
| `account_auth_service.dart` unwired | **VERIFIED (source; Round-29 §3.3)** |
| All 13 policies permissive | **VERIFIED (Round-28; re-confirmed counts today)** |
| No sensor writer; table empty | **VERIFIED (Round-30/31; re-confirmed 0 rows today)** |
| Backup plan tier / backup existence | **UNRESOLVED / UNVERIFIED** (no Dashboard access) |
| Restore capability | **DOCUMENTED, NOT TESTED** |
| B1/B5 tractability without ownership | **ASSUMPTION, strongly supported** (app needs writes/reads) |

---

## 11. Operation-Boundary Confirmation

**Explicit confirmation:** only read-only SELECT catalog/metadata queries were executed against MAIN. No data, schema, policy, grant, role, membership, or configuration was changed.

- MAIN: read-only SELECT only · TEST: **NONE**
- INSERT / UPDATE / DELETE / TRUNCATE / DDL / GRANT / REVOKE: **NONE**
- Policy / role / membership / function / trigger / sequence / default-privilege change: **NONE**
- Application / firmware / config / credential change: **NONE**
- Backup / restore / migration / deployment / hardware / Git: **NONE**
- Files written: **only this report**

**STOP** — triage complete. No change was executed. Awaiting review and authorization.
