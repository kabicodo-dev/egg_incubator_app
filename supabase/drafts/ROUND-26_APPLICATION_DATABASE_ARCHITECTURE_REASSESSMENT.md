# ROUND-26 — Application Structure and Database Architecture Reassessment
## Independent, read-only reassessment of MAIN's four-table sufficiency

Date: 2026-11-26 · Round: 26 · Type: read-only investigation (no hosted access, no SQL, no file changes beyond this report)

---

## 1. Executive summary

**RETAIN FOUR MAIN TABLES.**

An independent re-inspection of the current application source confirms the four MAIN tables are **sufficient for the currently implemented application**, and no current feature requires an additional table. The prior Round-23 "keep MAIN unchanged" recommendation is therefore **confirmed by fresh evidence**, not merely inherited.

However, this reassessment surfaces a nuance the earlier rounds under-emphasized: the application is **actively building toward verified-email authentication**. There is a complete but **not-yet-wired** email/password auth service (`lib/services/account_auth_service.dart`), a sign-in/sign-up screen (`lib/screens/auth/account_access_screen.dart`), and an auth gate (`lib/screens/startup/auth_gate.dart`) — while `lib/main.dart` still calls `signInAnonymously()`. This is a **Supabase Auth** change (no new table), and it is the precursor to — but not yet — ownership/membership.

Conclusion: keep the four tables; do **not** migrate the five TEST `incubation_*` tables; treat verified-email auth as a pending integration (not a schema change); and reserve any future ownership/membership schema for a fresh MAIN-compatible design rather than importing TEST's per-session structures.

---

## 1A. Approval status (recorded 2026-11-26)

The Round-23 decision — **retain the four MAIN tables, do not migrate the five additional TEST tables, preserve TEST as a future reference** — was **formally approved by the user on 2026-11-26**. See `ROUND-23_FINAL_MIGRATION_DECISION_RECORD.md` §1A for the approval statement and scope.

This Round-26 report is the **independent reassessment evidence** supporting that approved decision. The approval is **architectural only**: it does **not** authorize any SQL, migration, database modification, hosted-project access, or application/credential change. The remaining decision points in §12 are not covered by that approval and still require separate review.

---

## 2. Actual application architecture and database usage

Verified fresh against source (not inherited from prior reports):

- **All database access is 13 `.from()` calls in one file** — `lib/services/supabase_service.dart` — against exactly **four tables**:
  - `incubator_presets` — 1 call (`:58`, `getPresets()`).
  - `active_settings` — 3 calls (`:73`, `:80`, `:89`, `updateActiveSettings()`).
  - `incubator_sessions` — 8 calls (`:147`, `:193`, `:206`, `:221`, `:238`, `:251`, `:259`, `:268`).
  - `sensor_readings` — 1 call (`:290`, `getLatestReading()`, read-only).
- **No RPC, no Edge Function, no Realtime** — a grep for `.rpc(`, `functions.invoke`, `.channel(` across `lib/` returns no database-level matches.
- **Authentication:** `lib/main.dart:35–38` calls `signInAnonymously()` when no session exists — this is the **live** startup path (41-line `main.dart`).

### The draft (not-yet-wired) auth feature — key new finding

- `lib/services/account_auth_service.dart` implements `signUp(email,password)`, `signIn(email,password)`, `signOut()`, and a `status` that distinguishes `signedOut / verificationRequired / signedIn` based on `emailConfirmedAt` and `isAnonymous`.
- Its own doc comment states: *"This service is deliberately **not wired into existing startup/screens** while their UI is being revised. It neither signs in anonymously nor assigns records."* (`:63–66`).
- Supporting screens exist but are **not reached from `main.dart`**: `lib/screens/auth/account_access_screen.dart`, `lib/screens/startup/auth_gate.dart`, `lib/screens/auth/backend_test_session.dart`.

**Implication:** the app is moving toward verified email/password accounts, but the current, wired behavior remains anonymous. This is an **Auth-layer** change (no new table).

---

## 3. Implemented versus planned feature matrix

### A. Currently implemented and used

| Feature | Where | DB table(s) |
|---|---|---|
| Anonymous sign-in | `main.dart:37` | Supabase Auth (no table) |
| Species presets | `getPresets()` `:56–62` | `incubator_presets` |
| Active settings | `updateActiveSettings()` `:66–96` | `active_settings` |
| Session create / history / active / by-id | `:125–227` | `incubator_sessions` |
| Session complete (hatch count) | `completeSession()` `:232–245`; `finish_batch_dialog.dart:93` | `incubator_sessions.eggs_hatched` |
| Session stats | `:249–283` | `incubator_sessions` |
| Latest sensor reading | `getLatestReading()` `:287–296` (read-only) | `sensor_readings` |
| Display name | `updateDisplayName()` `:40–52` | Supabase Auth `userMetadata` |

### B. Approved but not yet fully implemented

| Feature | Evidence | Requires new table? |
|---|---|---|
| Verified email/password account | `account_auth_service.dart` (draft, "not wired") | **No** — Supabase Auth only |
| One active batch (global) | `BE-01` D1; enforced by `incubator_sessions_single_active` index | No (already present) |

### C. Possible future features (not approved/implemented)

| Feature | Evidence | DB implication |
|---|---|---|
| Multiple users / ownership / membership | `BE-01` D2 defers; app has no membership code | Would require tables (future) |
| Multiple incubators | `BE-01` D2 defers | Would require tables (future) |
| Notifications | `profile_screen.dart:126–139` → `SettingsPlaceholderScreen` (placeholder, no DB) | Not implemented |
| Session-linked sensor readings | `sensor_readings` has no `session_id` (Round-20) | Would require column/table (future) |
| Audit log | `admin_preview_screen.dart:186` "not a durable backend audit log" | Not implemented |
| Offline sync / realtime | `toSyncPayload()` dead code; no realtime (`BE-01`) | Not implemented |

**Notably:** "hatch results" is implemented as `incubator_sessions.eggs_hatched` (a column), **not** the TEST `incubation_results` table. The app has no separate results/audit/notification/ownership table.

---

## 4. Table-by-table TEST assessment

| TEST-only table | Purpose | App uses? | Approved req needs? | Dependencies | MAIN-compatible? | Introduce independently? | App change first? |
|---|---|---|---|---|---|---|---|
| `incubation_memberships` | per-session monitor membership (`session_id`, `role='monitor'`) | No | No (D2 defers) | functions/triggers/policies | **No** (session-keyed; conflicts with global model) | No | Yes (verified auth + UI) |
| `incubation_ownership` | session→owner provenance | No | No | FK to sessions | Partial (session-keyed, unused) | No (unneeded) | Yes |
| `incubation_results` | hatch-result approval | No (app uses `eggs_hatched` column) | No | functions/triggers | Partial | No (duplicates existing column) | Yes |
| `incubation_access_audit` | access audit log | No | No | functions | Partial | No (unneeded) | Yes |
| `incubation_notifications` | recipient notifications | No (Notifications = placeholder screen) | No | functions | Partial | No (unneeded) | Yes |

None of the five can be introduced **independently**: they reference `incubator_sessions`, `auth.users`, their 23 functions, 9 triggers, and scoped policies. Introducing any would drag in the per-session model that conflicts with MAIN's global single-active rule.

---

## 5. Comparison of Options A, B, and C

| Criterion | A — Retain 4 tables | B — Migrate selected TEST tables | C — Create new MAIN tables |
|---|---|---|---|
| App compatibility | **Full** (app already uses exactly these) | Breaks (per-owner index + owner-scoped policies + triggers) | Full if only additive |
| Data integrity | Preserved | Risk (membership remap session→incubator) | Preserved |
| Security/RLS | Unchanged (prototype-grade) | Changes (owner-scoped) | Depends on design |
| Migration complexity | None | High | Medium (only if new tables are justified) |
| Future scalability | Limited (single machine) | Better (multi-user), but unapproved | Same as B if designed |
| Flutter changes | None | Large (membership/ownership UI) | Only if the new tables are consumed |
| Firmware changes | None | None (firmware is neutral) | None |
| Disruption risk | None | High | Low (if additive) |

---

## 6. Identified incompatibilities and dependencies

1. **Single-active model conflict:** TEST's per-owner unique index vs MAIN/package's global index — the app's `getActiveSession()` (no owner filter) and `completeSession()` (update by `id`) assume global.
2. **Membership key conflict:** TEST `incubation_memberships.session_id` vs machine-centric package `incubator_id` — neither matches the app.
3. **Result duplication:** TEST `incubation_results` duplicates the app's existing `incubator_sessions.eggs_hatched`.
4. **Trigger coupling:** TEST's owner-assignment/lock triggers would rewrite the app's anonymous insert behavior.
5. **Draft auth is un-wired:** `account_auth_service.dart` is not integrated, so any ownership model has no verified identity to build on yet.

---

## 7. Recommended MAIN database architecture

**Keep the four tables, unchanged.** This is sufficient for the implemented application and for the approved requirements (D1/D2/D3: one machine, one global active batch, conceptual machine ownership).

---

## 8. Proposed table additions

**None at this time.** No current feature needs a new table. The verified-email auth work (when wired) is a **Supabase Auth** change, not a table change. If ownership/membership is later approved, it should be a **fresh MAIN-compatible design (Option C)**, not a migration of TEST's per-session structures.

---

## 9. Future architecture considerations

- The app's draft `account_auth_service.dart` signals the intended direction: **verified email/password auth** is the next backend step (Auth-layer, no table).
- Only **after** that is wired and a multi-user requirement is approved would an ownership/membership schema be justified — and it should be designed to **preserve the global single-active rule** (or explicitly re-scope it to per-owner with app changes).
- The five TEST tables + 23 functions + 9 triggers remain a useful **reference design**, but not a migration source.

---

## 10. Risks and unresolved questions

1. **Unresolved roadmap question:** is multi-user ownership/membership ever required? (D1/D2 defer it.)
2. **Draft auth integration:** when `account_auth_service.dart` is wired, will startup switch from anonymous to email/password, and what happens to existing anonymous users? (Not documented.)
3. **Firmware docs** (`oct26_a02/a03/a04`) and `.ino` source remain unavailable — architecture-neutral, so not blocking.
4. **No production-readiness evidence:** no backup/restore/rehearsal/security audit.

---

## 11. Evidence references (exact paths)

- `lib/services/supabase_service.dart` — all 13 `.from()` calls and methods (`:56–296`).
- `lib/main.dart:35–38` — `signInAnonymously()` live startup.
- `lib/services/account_auth_service.dart:63–66` — draft auth, "deliberately not wired".
- `lib/screens/auth/account_access_screen.dart`, `lib/screens/startup/auth_gate.dart`, `lib/screens/auth/backend_test_session.dart` — draft auth UI (unwired).
- `lib/screens/profile/profile_screen.dart:126–139` — "Notifications" → `SettingsPlaceholderScreen`.
- `lib/screens/admin/admin_preview_screen.dart:186` — "not a durable backend audit log".
- `docs/BE-01-session-ownership-audit.md` D1/D2/D3 (`:155,195–196`).
- Rounds 18/20 live catalogs (read-only, rolled back) — 4-vs-9 table, global-vs-per-owner, 0-vs-23 functions.

---

## 12. Final recommendation and decision points requiring approval

**Recommendation: RETAIN FOUR MAIN TABLES.** No table addition or TEST migration is required now.

**Approval status:** The recommendation above was **approved by the user on 2026-11-26** — architecture only, no execution authorized (see §1A and Round-23 §1A).

**Remaining decision points requiring explicit user approval (none granted):**
1. Whether to wire the draft `account_auth_service.dart` (verified email/password) into the live app, replacing anonymous startup.
2. Whether multi-user ownership/membership is a product requirement (determines any future schema).
3. Whether to apply the optional additive CHECK constraints from the paused package (not required).
4. Any future live inspection/change to either hosted project.

---

## Classification

**RETAIN FOUR MAIN TABLES.**

*Approval status: **APPROVED — ARCHITECTURE ONLY (2026-11-26)**; no SQL, migration, database, or hosted-project execution is authorized by this classification.*

---

## Operation-boundary confirmation (all avoided)

- Hosted Supabase access / SQL / DB inspection: **NO**
- Docker / CLI / PostgreSQL / service startup: **NO**
- Migration / backup / restore / fixtures: **NO**
- Credential / `.env` / `.temp` inspection: **NO**
- Source / config / test / tooling modification: **NO**
- Git operations: **NO**
- ZIP creation/modification: **NO**
- File modifications: only this report.

**STOP** — awaiting explicit user review and authorization. No change was executed.
