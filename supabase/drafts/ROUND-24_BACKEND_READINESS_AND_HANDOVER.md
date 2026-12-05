# ROUND-24 — SmartHatch Backend Readiness and Handover Report
## Practical backend handover for the current prototype (documentation only)

Date: 2026-11-26 · Round: 24 · Type: documentation-only handover (no implementation, no migration, no DB access)

---

## 1. Project and backend overview

SmartHatch is a single-physical-incubator prototype. The backend's role is to persist and serve the application's cloud state via Supabase — species presets, the active incubation parameters, batch/session history, and the latest sensor reading — and to enforce the "one active batch at a time" invariant.

The current architecture is deliberately minimal:

- A **Flutter Android app** talks directly to **Supabase PostgREST** (no custom Edge Functions, no RPCs, no realtime) through `lib/services/supabase_service.dart`.
- An **Arduino Uno** regulates the incubator locally; it has **no network stack** and is driven over USB serial by the Flutter app.
- Two Supabase projects exist: **MAIN** (`egg incubator`, `suopuhgtwyqkpupzvdng`) — the legacy 4-table schema the app uses — and **TEST** (`smarthatch-test`, `zbwntspdecngnicllwlw`) — which has since been migrated to a richer 9-table per-session schema the app does **not** use.

No ownership, membership, or multi-incubator support is implemented; these are deferred future scope.

---

## 2. Current MAIN database architecture

Four legacy tables (all `public`, RLS enabled, not forced). Column sets are from the Round-20 live catalog.

### `active_settings` — current incubation parameters

Columns: `id` (bigint identity PK), `egg_type`, `target_temperature`, `target_humidity`, `incubation_days`.

- Stores the farmer's chosen setpoints. It is **not** constrained to one row and **not** linked to a session/device by a foreign key (`BE-01` gap G2).
- App: `updateActiveSettings()` (`supabase_service.dart:66–96`) does a read-modify-write — `select('id').limit(1).maybeSingle()`, then `update` or `insert`.

### `incubator_presets` — species lookup

Columns: `id` (bigint identity PK), `egg_type` (NOT NULL), `target_temperature`, `target_humidity`, `incubation_days`.

- Species profiles read by the app. `egg_type` is free text, not a unique/enum key.
- App: `getPresets()` (`supabase_service.dart:56–62`) selects all ordered by `id`.

### `incubator_sessions` — batches / history

Columns: `id` (bigint identity PK), `egg_type`, `start_date`, `status` (default `'Active'`), `egg_quantity` (NOT NULL, default 0), `end_date`, `eggs_hatched` (default 0), `temperature`.

- The batch lifecycle table. Created by `createSession()` and completed by `completeSession()`.
- **Global single-active rule:** the partial unique index `incubator_sessions_single_active` (`UNIQUE … (status) WHERE status='Active'`) permits at most one `Active` row **across the whole project** (`BE-01` §3.2). The app maps the resulting `23505` to a friendly refusal (`supabase_service.dart:158–166`).

### `sensor_readings` — latest telemetry

Columns: `id` (bigint identity PK), `current_temperature`, `current_humidity`, `recorded_at` (default `now()`).

- Latest global reading. **No `session_id`/device column** (`BE-01` gap G3), so readings are not attributable to a batch.
- App: `getLatestReading()` (`supabase_service.dart:287–296`) reads the most recent row only. **No writer exists in the app** — the producer of these rows is unverified.

---

## 3. Flutter application integration

Entry point: `lib/main.dart` (41 lines) — loads config, `Supabase.initialize(...)`, then `signInAnonymously()` if no session (`main.dart:35–38`), then `runApp`.

All database I/O is in `lib/services/supabase_service.dart` (13 `.from()` calls; no `.rpc()`, no `functions.invoke()`, no realtime — `BE-01` §3.4). Flow:

1. **Anonymous authentication** — `signInAnonymously()` (`main.dart:37`); the app never references `auth.uid()` in any policy or query.
2. **Session creation** — `createSession()` (`supabase_service.dart:125–168`): validates 6–12 eggs, pre-checks `getActiveSession()`, then inserts `{egg_type, start_date, egg_quantity, temperature, status:'Active'}`. **No owner/user/incubator ID is sent.** A lost race surfaces `23505` → `ActiveBatchException`.
3. **Reading/updating data** — `getPresets()`, `getSessions()`, `getActiveSession()` (`:204–213`), `getSessionById()`, `getTotalSessions()`, `getCompletedSessions()`, `getTopSpecies()`, `updateActiveSettings()`, `updateDisplayName()` (auth `userMetadata` only).
4. **Sensor data** — `getLatestReading()` read-only; the app never inserts sensor rows.
5. **Status/lifecycle** — `completeSession()` (`:232–245`) updates `{status:'Completed', end_date, eggs_hatched}` by `id` (called from `lib/dialogs/finish_batch_dialog.dart:93`). No status compare-and-set, no returned-row re-read.

**Implemented vs documented:** the above is the **implemented** behavior. Note that historical line references such as "`main.dart:2685–2747`" (from the Oct-27 inventory) are **stale** — the current `lib/main.dart` is a 41-line entry point and the session logic lives in `supabase_service.dart` + screens/dialogs. UI callers include `lib/screens/incubation/incubation_setup_screen.dart` (presets load + active-batch check) and `lib/screens/hardware/incubator_dashboard_page.dart:62` (`getActiveSession()`).

---

## 4. TEST versus MAIN

Verified from the Round-20 live catalogs (both read-only, rolled back):

| Item | MAIN | TEST |
|---|---|---|
| Tables | 4 | 9 |
| Policies | 13 | 18 |
| Functions | 0 | 23 |
| Triggers | 0 | 9 |
| Active-session model | **Global** (`incubator_sessions_single_active` on `status`) | **Per-owner** (`incubator_sessions_single_active_per_owner` on `owner_user_id`) |
| `supabase_migrations` | present | absent |

**TEST-only additions (per-session ownership/membership):**
- `incubator_sessions.owner_user_id` column + per-owner unique index + `incubator_sessions_owner_idx`.
- Owner-scoped policies replacing the legacy permissive session policies (`*_insert/select/update_owner/delete_owner`, authenticated).
- 5 tables: `incubation_memberships` (session-keyed, `role CHECK (role='monitor')`), `incubation_ownership` (session→owner), `incubation_results`, `incubation_access_audit`, `incubation_notifications`.
- 23 functions (`incubation_*`, `shared_*`, `rls_auto_enable`) and 9 triggers (owner assignment/lock, membership limit/normalize, result approval).

**Why not promote wholesale:** the app assumes the global permissive model — `getActiveSession()` has no owner filter, `completeSession()` updates by `id` only, and `createSession()` sends no owner ID (`BE-01` D3 "peers share one batch"). The TEST per-owner index, owner-scoped update/delete, and owner-assignment triggers would change or break cross-device completion and the single-global-active invariant. None of this is used or required by the current app.

---

## 5. Authentication, ownership, and access control

- **Authentication:** anonymous (`signInAnonymously()`); every install is an undifferentiated peer. `updateDisplayName()` writes only auth `userMetadata`.
- **Approved decisions (`BE-01`):**
  - **D1** (line 195): "M1 (global) … one physical incubator ⇒ one active batch across the whole project."
  - **D2** (line 196): "The physical incubator owns the session **conceptually**; **no** machine-ownership column is added now, and the existing global model stands."
  - **D3** (line 155): multiple installations share the project as peers and all see the same active batch.
- **Not implemented:** user ownership, membership, monitor roles, verified e-mail, per-owner isolation. `BE-01` §3.3 lists gaps G1–G6 (global one-active, unscoped settings, no sensor attribution, cross-device history leakage, any-client completion).
- **Security caveat:** anonymous auth and the permissive legacy policies have **not** passed an independent security audit. This is a prototype-grade access model, not a verified security posture.

---

## 6. Firmware and hardware integration boundary

- The **Arduino Uno** regulates temperature/humidity/turning locally and has **no network stack** (`BE-01` §3.4 line 177). It is driven over USB serial by the app via `lib/controllers/arduino_controller.dart` (individual **actuator** commands — `type, id, actuator, state`) and `lib/services/arduino_protocol.dart`.
- The firmware identifies **neither** an incubator nor a session; session identity is app/backend-owned (server-generated `bigint`).
- `IncubatorController.toSyncPayload()` is dead code (`BE-01` §3.4 line 184–185) — there is **no** working synchronization path.
- **Limitation preserved (Round-21):** the actual `.ino` firmware source and the interface docs `oct26_a02_firmware_interface.md`, `oct26_a03_…`, `oct26_a04_final_ndjson_format_decision.md` are **unavailable in this checkout** (`backend-handover/13` lines 1504–1507). No firmware session IDs, network communication, synchronization, or hardware validation are assumed or claimed.

---

## 7. Migration decision and package disposition

**Status: `RECOMMENDED — AWAITING USER REVIEW`** (Round-23; no formal approval recorded).

- **MAIN remains unchanged** for the current prototype — its 4-table global single-active schema already matches the app.
- **TEST-only ownership/membership additions are deferred** (5 tables, 23 functions, 9 triggers, per-owner model).
- **The machine-centric package stays paused** — `db-v1-machine-centric_review9_2026-11-26.zip` (SHA `630EFAF5…C350`) implements `incubators` + `incubator_id`-keyed membership + owner/monitor roles, matching neither live schema and exceeding approved D1/D2.
- **Optional CHECK constraints are not required** — the package's additive constraints (`incubator_sessions_hatch_bounds`, `incubator_sessions_status_valid`, `incubator_sessions_end_after_start`, `active_settings_singleton`; `01_migration.sql:232–255`) are app-compatible but non-essential.

---

## 8. Backend readiness assessment

| Area | Status | Basis |
|---|---|---|
| MAIN schema catalog | **VERIFIED** | Round-20 live read-only catalog |
| TEST schema catalog | **VERIFIED** | Round-18/20 live read-only catalogs |
| Flutter integration | **VERIFIED** (implemented) | `supabase_service.dart` + screens read; Round-21 |
| Authentication & RLS security | **NOT VERIFIED** | anonymous + permissive policies; no security audit |
| Migration compatibility | **DOCUMENTED** | Rounds 19, 22 (Approach A) |
| Production backup | **NOT VERIFIED** | never performed |
| Restore validation | **NOT VERIFIED** | never performed |
| Migration rehearsal | **NOT VERIFIED** | never performed |
| Firmware integration | **DOCUMENTED** (partial) | `.ino` + interface docs unavailable |
| Hardware validation | **NOT VERIFIED** | not performed |
| Ownership/membership roadmap | **DEFERRED** | D1/D2 defer; roadmap decision unresolved |

The system is **not** production-ready; only the schema catalogs and the app's implemented integration are verified.

---

## 9. Outstanding risks and next actions

**Documentation:**
- Complete handover docs (this report); obtain the missing firmware interface docs (`oct26_a02/a03/a04`) and the `.ino` source.
- Record a future architecture decision if ownership/membership ever becomes a requirement.

**Technical validation (future, separately authorized):**
- Backup and restore validation; migration rehearsal (only if a future change is chosen).
- Independent security/RLS review.
- Firmware integration verification.

**Authorization (none granted here):**
- Any live database inspection, backup, restore, migration, or deployment.
- Any source-code or firmware change.

None of these actions is performed in this round.

---

## 10. Final handover summary

**What exists:** MAIN has four legacy tables (`active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings`) with a global single-active-session rule; TEST has been migrated to a nine-table per-session ownership/membership schema.

**What the app actually uses:** anonymous auth + the four legacy tables only, via `lib/services/supabase_service.dart` — no ownership, membership, RPCs, or functions.

**Why MAIN is retained:** MAIN's schema exactly matches the app's assumptions; promoting the TEST per-session schema (or running the machine-centric package) would break the single-global-active behavior and introduce unapproved ownership/membership.

**What must not change without authorization:** any hosted-project schema, backup/restore/migration, source code, firmware, or configuration.

**What remains future scope:** user ownership and membership, multiple incubators, per-owner concurrent sessions, and the associated functions/policies/triggers — pending an explicit roadmap decision.

---

## Operation-boundary confirmation (all avoided)

- Supabase access / SQL / DB inspection: **NO**
- Docker / CLI / PostgreSQL / service startup: **NO**
- Migration / backup / restore / fixtures: **NO**
- Credential / `.env` / `.temp` inspection: **NO**
- Source / firmware / config / test / tooling modification: **NO**
- Git operations: **NO**
- ZIP creation/modification: **NO**
- File modifications: only this report.

**STOP** — the handover was documented only; no technical action was performed or authorized by this round.
