# ROUND-22 — MAIN-Compatible Promotion Scope Assessment
## Documentation-only · what (if anything) to promote from TEST to MAIN

Date: 2026-11-26 · Round: 22 · Type: local read-only assessment (no Supabase access, no SQL, no DB operation)

---

## 1. Executive summary

**Nothing needs to be promoted from TEST to MAIN for the current prototype.** MAIN already contains the exact four legacy tables and the **global single-active** model that the Flutter app uses. Every TEST-only addition (5 `incubation_*` tables, 23 functions, 9 triggers, `owner_user_id`, the per-owner index, and the owner-scoped policies) is **future ownership/membership scope** — not used by the app, not required by the approved decisions (`BE-01` D1/D2), and in several cases **incompatible** with the app's anonymous global single-active behavior.

The recommended strategy is **Approach A: keep MAIN unchanged and defer all TEST-only additions.** A narrow, optional **Approach B** (the migration package's purely *additive* data-integrity CHECK constraints) is noted as app-compatible but **not required**.

---

## 2. Confirmed architecture constraints (from approved source)

From `docs/BE-01-session-ownership-audit.md` (the decision record) and the app source:

- **D1** (line 195): "M1 (global) … one physical incubator ⇒ one active batch across the whole project."
- **D2** (line 196): "The physical incubator owns the session **conceptually**; **no** machine-ownership column is added now, and the existing global model stands."
- **D3** (line 155): multiple installations share the project as peers and all see the same active batch.
- App auth is `signInAnonymously()` (`lib/main.dart:37`); `createSession()` sends **no owner/user/incubator ID** (`lib/services/supabase_service.dart:146–156`).
- The app makes 13 `.from()` calls against the **four legacy tables only** — no `.rpc()`, no `functions.invoke()` (`BE-01` §3.4 line 160–162).

These constraints are consistent across BE-01, the app, and Round-21. No contradictory source was found.

---

## 3. Complete object inventory and classifications

Classification key: **REQ** = required for current prototype · **OPT** = optional/not used · **FUT** = future ownership/multi-user scope · **INCOMP** = incompatible with current architecture · **EV** = insufficient evidence.

### 3.1 Tables (TEST has 9)

| Table | App uses? | Classification | Rationale |
|---|---|---|---|
| `active_settings` | Yes (`supabase_service.dart:73,80,85,89`) | **REQ** | Legacy table; identical in MAIN |
| `incubator_presets` | Yes (`:58`) | **REQ** | Legacy; identical in MAIN |
| `incubator_sessions` | Yes (`:147,193,206,221,238,251,259,268`) | **REQ** — but TEST's variant is partly **INCOMP** | Legacy; TEST added `owner_user_id`, per-owner index, owner-scoped policies, owner-assignment triggers (see §4) |
| `sensor_readings` | Yes (`:290`) | **REQ** | Legacy; identical in MAIN |
| `incubation_access_audit` | No | **FUT** | Ownership/audit scope |
| `incubation_memberships` | No | **FUT** | Session-keyed monitor-only membership; `role CHECK (role='monitor')` |
| `incubation_notifications` | No | **FUT** | Recipient notifications |
| `incubation_ownership` | No | **FUT** | Session→owner provenance |
| `incubation_results` | No | **FUT** | Hatch-result approval |

### 3.2 Policies (TEST has 18)

| Policy group | Count | Classification | Rationale |
|---|---|---|---|
| `active_settings` (6: 3 "Anyone can…" + 3 "Authenticated…") | 6 | **REQ** | App's permissive settings access; present in MAIN |
| `incubator_presets` (1: "Anyone can read presets") | 1 | **REQ** | App reads presets; present in MAIN |
| `sensor_readings` (2: "Anyone can insert/read") | 2 | **REQ** | Present in MAIN |
| `incubator_sessions` (4: `*_delete_owner`, `*_insert`, `*_select`, `*_update_owner`, authenticated) | 4 | **INCOMP** | Owner-scoped; breaks the app's peer/global model (MAIN uses permissive "Anyone can…"/"Allow all for authenticated") |
| `incubation_*` scoped (5: `…_select_owner/_or_member/_recipient/_owner`) | 5 | **FUT** | Membership/ownership read-scoping |

### 3.3 Functions (TEST has 23) and triggers (TEST has 9)

| Object | Classification | Rationale |
|---|---|---|
| 23 functions (`incubation_*`, `shared_*`, `rls_auto_enable`) | **FUT** | App calls **none** of them (no `.rpc()`/`functions.invoke()`). They implement invitation/acceptance/revocation, result approval, ownership checks, notifications — all ownership/membership scope. |
| 9 triggers (`incubation_memberships_*`, `incubation_results_apply_approval`, `incubation_sessions_assign_owner/register_owner`, `incubator_sessions_lock_owner`) | **FUT** (2 are **INCOMP** for the app) | `incubation_sessions_assign_owner` sets `owner_user_id = auth.uid()` on insert and `incubator_sessions_lock_owner` blocks owner change — both implement ownership that the app neither expects nor needs. |

---

## 4. Four-table compatibility assessment (TEST vs MAIN)

The four legacy tables are **identical** in TEST and MAIN **except `incubator_sessions`**:

| Aspect | MAIN (legacy) | TEST (per-session) | App-compatible? |
|---|---|---|---|
| Columns | 8 (`id`…`temperature`) | 9 (+ `owner_user_id uuid`) | MAIN ✓ · TEST adds an unused column |
| Single-active index | **global** `incubator_sessions_single_active (status)` | **per-owner** `incubator_sessions_single_active_per_owner (owner_user_id)` | MAIN ✓ (app's global assumption) · TEST ✗ (allows one active *per owner*) |
| Policies | permissive: "Anyone can insert/read/update sessions" + "Allow all for authenticated users" | owner-scoped: `*_insert/select/update_owner/delete_owner` (authenticated) | MAIN ✓ · TEST ✗ (owner-scoped update/delete breaks peer completion) |
| Triggers | none | `assign_owner`, `register_owner`, `lock_owner` | MAIN ✓ · TEST ✗ (owner assignment/lock changes behavior) |
| Constraints | PK only | PK + `owner_user_id` FK | MAIN ✓ · TEST adds an unused FK |

**`incubators` references:** none in either live schema — `incubators` exists only in the migration package.

**Minimum changes to keep MAIN app-compatible:** **none** — MAIN's legacy `incubator_sessions` already matches the app (global single-active, permissive, anonymous). The global single-active rule is preserved.

---

## 5. TEST-only additions assessment

- **REQUIRED FOR CURRENT PROTOTYPE:** none of the TEST-only additions. The app's required schema is entirely within the 4 legacy tables, which MAIN already has.
- **OPTIONAL / NOT CURRENTLY USED:** the migration package's *additive* data-integrity constraints (see §6) are candidates, but not part of the TEST schema.
- **FUTURE OWNERSHIP OR MULTI-USER SCOPE:** all 5 `incubation_*` tables, all 23 functions, the ownership/membership triggers, and the 5 scoped `incubation_*` policies.
- **INCOMPATIBLE WITH CURRENT ARCHITECTURE:** `incubator_sessions`' per-owner index, owner-scoped update/delete policies, and `assign_owner`/`lock_owner` triggers.
- **INSUFFICIENT EVIDENCE:** none — Round-20 captured full catalog metadata for both projects.

---

## 6. Existing migration package assessment

The package (`db-v1-machine-centric_review9_2026-11-26.zip`, SHA `630EFAF5…C350`) is **not useful as a whole** for the MAIN-compatible scope:

- **Compatible portions:** the `incubator_sessions` **global** single-active index is *preserved* (guards D/D2 reject the per-owner index), and its additive CHECK constraints — `incubator_sessions_hatch_bounds`, `incubator_sessions_status_valid`, `incubator_sessions_end_after_start`, and the `active_settings_singleton` unique index (`01_migration.sql:232–255`) — are data-integrity improvements that do **not** introduce ownership/membership and are compatible with the app.
- **Incompatible / future scope:** `incubators` table + `incubator_id` FK, `incubation_memberships` keyed to `incubator_id`, `owner`+`monitor` roles, `incubation_ownership`/`results`/`audit`/`notifications`, and the 23 functions/triggers — all ownership/membership features the app does not use and D1/D2 do not require.

**Do not use the package as-is.** At most, its additive CHECK constraints could be extracted into a minimal, separately reviewed, app-compatible migration — but that is **not required** for the current prototype.

---

## 7. Approach comparison (A / B / C / D)

| Criterion | A — Keep MAIN unchanged, defer all TEST additions | B — Promote selected app-compatible changes only | C — Adopt TEST per-session ownership | D — Other |
|---|---|---|---|---|
| App compatibility | **Full** (MAIN already matches) | Full (additive constraints only) | **Breaks** (per-owner + scoped + triggers) | n/a |
| Data-preservation risk | None | Low | High | n/a |
| Security implications | Unchanged (prototype-grade) | Slightly stronger (CHECKs) | Stronger ownership, but changes behavior | n/a |
| Migration complexity | None | Minimal (optional) | High | n/a |
| Needed for prototype? | Yes (already satisfied) | No | No | n/a |
| Realistic before Nov 30? | Yes (nothing to do) | Yes (if chosen) | No | n/a |

---

## 8. Recommended promotion scope

**Recommendation: Approach A — keep MAIN unchanged; defer all TEST-only additions.** MAIN's legacy schema already satisfies the app and the approved D1/D2 decisions. Promoting the TEST per-session schema to MAIN would **break** the app's global single-active behavior and introduce unapproved ownership/membership.

**Optional (only if the team later wants incremental integrity hardening):** Approach B — a minimal, separately reviewed migration applying only the additive CHECK/unique constraints listed in §6. This is **not** required and is **not** selected here.

Approach C (adopt per-session) and the machine-centric package are **not** recommended for the current prototype.

---

## 9. Outstanding questions and evidence gaps

1. **Is multi-user ownership/membership actually required** for the product roadmap? D1/D2 defer it; the app is anonymous single-user. This decision determines whether any promotion is ever needed.
2. **Firmware contract docs** (`oct26_a02/a03/a04`) remain unavailable in this checkout — but they are architecture-neutral (no incubator/session identity), so they do not block the "keep MAIN" recommendation.
3. **Main-project current state** was verified (Round-20): 4 tables, global index, no functions/triggers — no change observed since October.

---

## 10. Explicit next steps

**Documentation (already complete):** this report is the assessment; no doc change is required to MAIN or the package.

**Authorization (future, none granted here):** none needed if Approach A is chosen (nothing to promote). If Approach B or a future ownership feature is ever chosen, each would require separate explicit authorization.

**Technical execution:** **none.** Do not promote, migrate, or modify either hosted project; do not run the machine-centric package.

---

## Operation-boundary confirmation (all avoided)

- Supabase access / SQL / DB inspection: **NO**
- Docker / CLI / PostgreSQL / service startup: **NO**
- Migration / backup / restore / fixtures: **NO**
- Credentials / `.env` / `.temp` inspection: **NO**
- App source / firmware / config / test / tooling modification: **NO**
- Migration-package modification: **NO**
- Git operations: **NO**
- ZIP creation/modification: **NO**
- File modifications: only this report.

**STOP** — awaiting review. No architecture decision was made on the user's behalf, and no database or technical operation was performed or authorized by this round.
