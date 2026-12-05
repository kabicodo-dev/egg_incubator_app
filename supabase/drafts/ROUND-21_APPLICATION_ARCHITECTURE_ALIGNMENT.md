# ROUND-21 — Application-to-Database Architecture Alignment Assessment
## Read-only local assessment of app, backend contracts, and firmware vs. the Round-20 schemas

Date: 2026-11-26 · Round: 21 · Type: local read-only assessment (no Supabase access, no SQL, no hardware)

---

## 1. Executive verdict

**APPLICATION REQUIRES HYBRID OR REVISED ARCHITECTURE.**

The current application implements the **legacy global single-active model**: one physical incubator → one active batch across the whole project, **anonymous peer access, and no ownership or membership anywhere** (`lib/services/supabase_service.dart` makes 13 `.from()` calls against the 4 legacy tables only; no `.rpc()`, no `functions.invoke()`, no `incubator_id`, no `owner_user_id`, no `membership`).

The approved decisions (`docs/BE-01-session-ownership-audit.md` D1/D2) explicitly chose this **global** model and explicitly **deferred** machine ownership: *"the physical incubator owns the session conceptually; **no** machine-ownership column is added now, and the existing global model stands."*

Consequently the app **does not use** either of the two live non-legacy schemas:
- It does **not** use the test database's per-session additions (`owner_user_id`, per-owner index, session-keyed `incubation_memberships`, 23 functions, 9 triggers).
- It does **not** use the machine-centric package's additions (`incubators` table, `incubator_id` membership, owner/monitor roles).

To adopt **any** of the three options (per-session, machine-centric, or hybrid), the application — and its auth model — must be revised to add verified-identity ownership/membership that it currently does not have. The app is therefore aligned with the legacy/MAIN baseline, conceptually machine-centric (one machine), but not with either the per-session or the machine-centric *as-implemented* schemas.

---

## 2. Exact files inspected

- `lib/services/supabase_service.dart` (full) — the only Supabase I/O path.
- `lib/main.dart` (auth init, Start/Finish handlers — via prior audit refs).
- `lib/controllers/arduino_controller.dart`, `lib/controllers/incubator_controller.dart`, `lib/services/arduino_protocol.dart` (firmware/serial layer, via grep + prior audit).
- `docs/BE-01-session-ownership-audit.md` (the ownership/architecture decision record).
- `docs/SECURITY-TASKS.md` (referenced), `docs/backend-handover/14-MINIMUM-REQUIRED-TRANSFER-SET.md`, `docs/C03-provisional-ingestion-security-plan.md`, `docs/contract-review/UI-CONTRACT-03_*`.
- `docs/backend-handover/13-HANDOVER-FILE-AND-PATCH-MANIFEST.md` (confirms firmware interface docs are absent from this checkout).

---

## 3. Actual application behavior (with references)

1. **Authentication** — `signInAnonymously()` before `runApp` (`lib/main.dart:37`). Every install gets its own anonymous auth user; no verified e-mail, no owner identity.
2. **Session start** — `createSession()` inserts `egg_type`, `start_date`, `egg_quantity`, `temperature`, `status='Active'` (`supabase_service.dart:146–156`). **No owner/user ID and no incubator ID** are sent or stored.
3. **Owner/user ID** — none. `updateDisplayName()` writes only auth `userMetadata` (`:40–52`); no DB column stores an owner.
4. **Incubator association** — none. No `incubator_id` anywhere in `lib/`.
5. **Multiple users monitoring** — not implemented. No membership/monitor concept; the app is single-user anonymous (`BE-01` §3.1: "Nobody … no `auth.uid()` predicate in any policy").
6. **Multiple simultaneous active sessions** — prevented by the **global** single-active index (partial unique on `status='Active'`); the app enforces this with a service pre-check + `23505` catch (`supabase_service.dart:139–166`). The model is **one active batch globally**, not per-owner.
7. **Ownership/membership in code** — none; `BE-01` §3.4 lists gaps G1–G6 (global one-active, unscoped settings, no sensor `session_id`, cross-device history leakage, any client can complete any batch).
8. **Use of the 5 `incubation_*` tables** — none. No reference to `incubation_*` in `lib/`.
9. **Use of the 23 functions** — none. No `.rpc()` / `functions.invoke()` (`BE-01` §3.4 line 160–162).
10. **Database triggers** — the app does not depend on any; it relies on the single-active **index** and the anonymous **policies** of the legacy schema.

---

## 4. Backend contract findings

- **`BE-01-session-ownership-audit.md` (the authoritative decision record):**
  - §3.1 (line 117): "**Nobody.** There is no `user_id`, `device_id`, `owner_id`, no `auth.uid()` predicate in any policy."
  - §3.2 (line 124): "Exactly one `status='Active'` row … **global across every user, device and tab**."
  - **D1** (line 195): "M1 (global) … one physical incubator ⇒ one active batch across the whole project. M2 (per machine) deferred until multiple incubators are supported."
  - **D2** (line 196): "The physical incubator owns the session **conceptually**; **no** machine-ownership column is added now, and the existing global model stands."
  - **D3** (line 155): multiple installations share the project as peers and all see the same active batch.
- **Conclusion:** the documented, approved intended architecture is **global single-active with conceptual (not implemented) machine ownership** — i.e., the legacy/MAIN model. There is no approved per-session or machine-centric *membership* requirement. The machine-centric package and the per-session test schema both go **beyond** these approved decisions.

---

## 5. Firmware assumptions

- The firmware (Arduino Uno, with Ally; `.ino` source **not in this checkout**) has **no network stack** (`BE-01` §3.4 line 177). It receives individual **actuator** commands over USB serial (`arduino_protocol.dart` encodes `type, id, actuator, state` — not batch-level START/STOP).
- **Incubator vs session identity:** the firmware identifies **neither** an incubator nor a session; it is a dumb actuator/telemetry device. Session identity is entirely app/backend-owned (server-generated `bigint`).
- **Start/stop/resume/sync:** represented as actuator commands + telemetry; `IncubatorController.toSyncPayload()` is dead code (`BE-01` §3.4 line 184–185) — no working sync path exists.
- **Multi-incubator/multi-owner:** not supported by the firmware or the app; the design is one physical machine.
- **Missing docs:** `docs/oct26_a02_firmware_interface.md`, `oct26_a03_…`, `oct26_a04_final_ndjson_format_decision.md` are **unavailable in this checkout** (`backend-handover/13` lines 1504–1507), so exact firmware contract details cannot be verified locally.

**Firmware impact:** the firmware is architecture-neutral (no incubator/session identity); it neither requires nor precludes any of the three DB options. The binding constraint is the **app + approved D1/D2 decisions**, which currently specify a global single-machine model.

---

## 6. Three-option comparison

| Criterion | A — Per-session | B — Machine-centric | C — Hybrid |
|---|---|---|---|
| App compatibility | **Low** — app has no owner/membership/function calls | **Low** — app has no verified auth or membership | **Low** — app has neither |
| Backend compatibility | Matches TEST's live schema | Matches package design; exceeds approved D1/D2 (adds `incubators` + membership) | New design required |
| Firmware compatibility | Neutral (no identity) | Neutral (one machine fits) | Neutral |
| Security implications | Adds per-owner scoping + 23 functions | Adds incubator-level membership + owner/monitor | Combines both |
| Migration complexity | High (replay test schema + functions onto MAIN) | High (transform membership, drop per-owner index) | Highest (new schema) |
| Data-preservation risk | Medium (per-session rows) | High (session→incubator membership remap) | Medium–high |
| Work before Nov 30 | Large app + backend rewrite | Large app + backend rewrite | Largest |

None of the three is currently supported by the app; **all three require app changes** (verified auth + ownership/membership) that the app does not have.

---

## 7. Recommended architecture (recommendation only, not a selection)

Based on the **approved D1/D2 decisions and the current app**, the smallest, safest direction is to **keep the global single-active model (the current MAIN schema)** — which the app already implements — and treat ownership/membership as a **separate, explicitly-approved future scope**, not part of a Nov-30 test-to-main promotion.

The "machine-centric" concept in D2 ("the physical incubator owns the session conceptually") is already satisfied by the existing global single-active index. The machine-centric **package** and the per-session **test schema** both introduce ownership/membership that is **not yet required or approved** and that the app cannot consume today.

---

## 8. Migration implications

- The current machine-centric package should **remain paused** — it implements a membership model that neither the app nor the approved D1/D2 decisions require, and it does not reproduce either live schema.
- "Test-to-main promotion" as the user framed it is **not** a simple copy: the test DB evolved a per-session schema the app does not use, while MAIN still holds the legacy schema the app *does* use. Promoting the test schema to MAIN would **break** the app's global single-active assumption (per-owner index + owner-scoped policies + owner-assignment triggers).
- Any ownership/membership feature is a **separate** app+backend+firmware+DB effort, not achievable by Nov 30 and not needed for the current single-machine prototype.

---

## 9. Remaining blockers

1. **Firmware contract docs unavailable** in checkout (`oct26_a02/a03/a04`) — exact NDJSON/command contract cannot be verified locally.
2. **No verified-owner/membership requirement** has been approved; D2 explicitly deferred machine ownership. Until the team decides whether multi-user ownership is needed, the architecture question is unresolved by design.
3. **Architecture decision (A/B/C) is still unmade** — this assessment shows none is currently implemented by the app.
4. **Any future live inspection/write** against either hosted project remains separately authorized.

---

## 10. Prohibited-operation confirmation (all avoided)

- Supabase hosted access / SQL: **NO**
- Docker / CLI / PostgreSQL startup: **NO**
- Migration / backup / restore / fixtures: **NO**
- Credential / secret / `.env` / `.temp` inspection: **NO**
- Source / config / test / tooling modification: **NO**
- Firmware flashing / hardware operation: **NO**
- Git operations: **NO**
- ZIP creation: **NO**
- File modifications: only this report.

**STOP** — awaiting review. No architecture decision was made on the user's behalf, and no technical or database operation was performed or authorized by this round.
