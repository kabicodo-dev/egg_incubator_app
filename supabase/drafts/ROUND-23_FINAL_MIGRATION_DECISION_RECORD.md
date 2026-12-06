# ROUND-23 — Final Migration Decision Record
## Consolidated, evidence-based migration disposition for the SmartHatch prototype

Date: 2026-11-26 · Round: 23 · Type: documentation-only decision record (no execution) · Formal approval recorded 2026-11-26 (see §1A)

---

## 1. Decision summary

**Recommended disposition (pending the user's final review):**

1. **Retain MAIN's existing four-table global single-active architecture.**
2. **Do not promote** the five TEST-only `incubation_*` tables.
3. **Do not promote** TEST's ownership/membership policies, functions, triggers, or per-owner active-session model.
4. **Do not execute** the existing machine-centric migration package.
5. **Defer** the optional CHECK-constraint changes unless separately justified and approved.

**Status: `RECOMMENDED — AWAITING USER REVIEW`.** This is a recommendation based on the evidence in Rounds 18–22 and `docs/BE-01-session-ownership-audit.md`; **no formal approval is recorded**, and no technical operation was or will be performed by this round.

> **Update (2026-11-26):** This recommendation was subsequently **formally approved** by the user — see **§1A**. The recommendation text above is preserved exactly as originally recorded; the approval is documented separately so the historical evidence is not rewritten as if approval had existed earlier.

---

## 1A. Formal approval record (recorded 2026-11-26)

**Approval status: `APPROVED — ARCHITECTURE ONLY (NO EXECUTION AUTHORIZATION)`**

On **November 26, 2026**, the user formally approved the recommendation recorded in §1. The user's approval statement:

> "I approve the recommended migration decision: retain the four MAIN tables, do not migrate the five additional TEST tables, and preserve TEST as a future reference."

### Approved scope

1. **MAIN — retain these four tables (unchanged):**
   - `active_settings`
   - `incubator_presets`
   - `incubator_sessions`
   - `sensor_readings`
2. **TEST — do not migrate these five additional tables into MAIN:**
   - `incubation_access_audit`
   - `incubation_memberships`
   - `incubation_notifications`
   - `incubation_ownership`
   - `incubation_results`
3. **Preserve the TEST architecture** — including its related functions, triggers, policies, and schema definitions — as a reference for possible future development.
4. **Do not execute** the existing machine-centric migration package.
5. **Do not introduce** the optional CHECK constraints as part of this approval.
6. **Any new MAIN tables** must undergo a separate requirements and compatibility assessment.
7. **Future ownership, membership, and multi-incubator functionality** require separate review and authorization.

### Supporting evidence

- The original recommendation in §1–§7 (Rounds 18–22 evidence chain), preserved unchanged.
- **Round-26** independent reassessment — `ROUND-26_APPLICATION_DATABASE_ARCHITECTURE_REASSESSMENT.md` — independently re-verified the current application against source and concluded **RETAIN FOUR MAIN TABLES**, confirming this decision with fresh evidence rather than inherited conclusion.

### What this approval does and does not authorize

| Item | Status |
|---|---|
| Architectural decision (retain four tables, no TEST migration) | **APPROVED** |
| Authorization to execute SQL, migrations, or database changes | **NOT GRANTED** |
| Authorization to connect to or inspect TEST/MAIN | **NOT GRANTED** |
| Authorization to modify application source, config, or credentials | **NOT GRANTED** |
| Authorization to run the machine-centric migration package | **NOT GRANTED** |
| Authorization to add new MAIN tables | **NOT GRANTED** (requires separate assessment) |

The approval is **architectural only**. No SQL, migration, database modification, or hosted-project operation is authorized by it.

---

## 2. Current architecture

- **Authentication:** the Flutter app uses **anonymous** auth — `signInAnonymously()` before `runApp` (`lib/main.dart:37`). No verified e-mail, no owner identity.
- **Data access:** the app reads/writes the **four legacy tables only** — `active_settings`, `incubator_presets`, `incubator_sessions`, `sensor_readings` — via 13 `.from()` calls in `lib/services/supabase_service.dart`; **no `.rpc()`, no `functions.invoke()`, no `incubator_id`, no `owner_user_id`, no `membership`** (`BE-01` §3.4 line 160–162).
- **Ownership/membership/multi-incubator:** **not implemented.** `createSession()` sends no owner/user/incubator ID (`supabase_service.dart:146–156`).
- **Single-active behavior:** MAIN retains the **global** single-active index — `incubator_sessions_single_active` (partial unique on `status WHERE status='Active'`), matching the app's "one globally active batch" assumption (`supabase_service.dart:139–166`).
- **Firmware:** architecture-neutral per Round-21 — the Arduino firmware has no network stack, identifies neither incubator nor session, and receives only individual actuator commands; exact firmware contract docs are not in this checkout.

---

## 3. Evidence and decision rationale

### Decisive findings (Rounds 18–22)

- **Round-18 (live, read-only, rolled back):** TEST (`zbwntspdecngnicllwlw`) has **9 tables, 18 policies, 23 functions, 9 triggers** — a per-session/per-owner schema; no `supabase_migrations`.
- **Round-20 (live, read-only, rolled back):** TEST = 9 tables / 62 columns / 29 constraints / 19 indexes / 18 policies / 23 functions / 9 triggers; **MAIN** (`suopuhgtwyqkpupzvdng`) = **4 tables / 22 columns / 4 constraints / 5 indexes / 13 policies / 0 functions / 0 triggers**, with `supabase_migrations` present and the **global** single-active index.
- **Round-21 (local app audit):** the app aligns with the legacy global model; it uses neither the TEST per-session additions nor the machine-centric package's membership.
- **Round-22 (synthesis):** nothing needs to be promoted from TEST to MAIN for the current prototype.

### Key TEST-vs-MAIN differences

| Dimension | MAIN (legacy) | TEST (per-session) |
|---|---|---|
| Table count | 4 | 9 (+5 `incubation_*`) |
| `incubator_sessions` active index | **global** (`…_single_active` on `status`) | **per-owner** (`…_single_active_per_owner` on `owner_user_id`) |
| Ownership columns | none | `incubator_sessions.owner_user_id`; `incubation_ownership.session_id→owner_user_id` |
| Policies | 13 permissive ("Anyone can…", "Allow all for authenticated") | 18; `incubator_sessions` replaced by owner-scoped `*_insert/select/update_owner/delete_owner`; +5 scoped `incubation_*` |
| Functions / triggers | 0 / 0 | 23 / 9 (invite/revoke, result approval, owner assignment/lock) |
| Membership | none | `incubation_memberships` keyed to `session_id`, `role CHECK (role='monitor')` |

### Why wholesale promotion would break the app

Promoting TEST to MAIN would introduce the **per-owner** single-active index (allowing one active batch *per owner* instead of one globally), **owner-scoped** update/delete policies, and **owner-assignment triggers** (`incubation_sessions_assign_owner`, `incubator_sessions_lock_owner`). The app's `getActiveSession()` (no owner filter) and `completeSession()` (update by `id` only) assume the global permissive model; under the TEST schema, cross-device completion and the "peers share one batch" behavior (BE-01 D3) would change or fail. None of this ownership functionality is currently used or required.

---

## 4. Migration package disposition

`supabase/drafts/db-v1-machine-centric_review9_2026-11-26.zip` (SHA `630EFAF52F62FE95C6D1C6E1B3F135A4C62CBA5AAFFDE782F97830BD0D29C350`) **must remain paused and must not be used as-is.**

| Aspect | Design | vs. current reality |
|---|---|---|
| Package intent | machine-centric: `incubators` table + `incubator_id`-keyed membership + owner/monitor roles | matches **neither** live schema; exceeds approved D1/D2 |
| App implementation | (assumed owner/member) | app is anonymous, no membership |
| Live MAIN | 4 legacy tables, global index | package's `incubators`/membership absent |
| Live TEST | per-session, `session_id` membership | package's `incubator_id` membership differs; guard B would abort on TEST |

The only app-compatible *portions* are the package's additive CHECK/unique constraints (`incubator_sessions_hatch_bounds`, `incubator_sessions_status_valid`, `incubator_sessions_end_after_start`, `active_settings_singleton`; `01_migration.sql:232–255`), which are optional and **not** required.

---

## 5. Deferred scope

Remain **future scope** (all require separate explicit approval):

- User ownership and membership.
- Multiple incubators.
- Per-owner concurrent sessions.
- Ownership-related functions, policies, and triggers (the 23 TEST functions, 9 triggers, and scoped policies).
- Any app/firmware changes to support the above.

**Unresolved roadmap question (recorded, not resolved):** whether multi-user ownership/membership will **ever** be required. `BE-01` D1/D2 defer it; the app is single-user anonymous. This decision is the sole determinant of whether any future promotion is needed.

---

## 6. Risk and validation boundaries

**Confirmed (evidence-based):**
- Read-only live catalog findings — Rounds 18 and 20 (both `transaction_read_only = "on"`, rolled back).
- Local application architecture — Round 21.
- Local compatibility / promotion-scope assessments — Rounds 19 and 22.
- Approved architecture decisions — `BE-01` D1/D2/D3.

**Not performed (and not claimed):**
- Production backup.
- Migration rehearsal.
- Migration execution.
- Restore validation.
- Independent production security audit.
- Hardware or firmware validation.

Schema comparison alone does **not** establish production readiness or security.

---

## 7. Final recommendation and approval status

**Recommendation:** keep MAIN unchanged; defer all TEST-only additions; do not run the machine-centric package; treat the optional CHECK constraints as a separate, non-required future item.

**Status: `RECOMMENDED — AWAITING USER REVIEW`.** No technical operation was performed.

> **Approval recorded (2026-11-26):** The recommendation above was **formally approved** by the user on 2026-11-26. Current status: **`APPROVED — ARCHITECTURE ONLY (NO EXECUTION AUTHORIZATION)`** (see §1A). The original `RECOMMENDED — AWAITING USER REVIEW` status line is preserved above as the historical state of this round.

---

## 8. Next steps

**Documentation and handover:**
- This record (Round-23) is the consolidated decision artifact; Rounds 18–22 remain the evidence chain.
- **Round-26** (`ROUND-26_APPLICATION_DATABASE_ARCHITECTURE_REASSESSMENT.md`) is the independent reassessment that re-confirmed this decision against current source; it is supporting evidence, not a replacement for this record.
- No changes to any package, config, or source are proposed.

**Approval status (recorded 2026-11-26):**
- The architecture in §1A is **approved** (retain four MAIN tables; do not migrate the five TEST tables; preserve TEST as reference).
- Execution authorization is **not** granted by that approval.

**Explicit future authorization requirements (none granted):**
- Any TEST→MAIN schema change, even a single additive constraint, requires separate explicit authorization.
- Any live inspection or write against either hosted project requires separate authorization.
- Any execution of the machine-centric package or a revised migration requires separate authorization.
- Any new MAIN table requires a separate requirements and compatibility assessment.

**Deferred ownership/membership roadmap:**
- Resolve the roadmap question (is multi-user ownership ever needed?) before any ownership/membership design work.

---

## Operation-boundary confirmation (all avoided)

- Supabase access / SQL / DB inspection: **NO**
- Docker / CLI / PostgreSQL / service startup: **NO**
- Migration / backup / restore / fixtures: **NO**
- Credential / `.env` / `.temp` inspection: **NO**
- Source / config / firmware / test / tooling modification: **NO**
- Git operations: **NO**
- ZIP creation/modification: **NO**
- File modifications: only this report.

**STOP** — awaiting user review. The recommendation was documented only; no migration or technical operation was executed or authorized by this round.

---

## Documentation amendment record

**2026-11-26 — formal approval recorded.** This record was amended to add **§1A (formal approval record)** and to note the approved status in §1, §7, and §8, following the user's explicit approval of the architecture. **Round-26** is cited as supporting independent reassessment evidence. All original findings, recommendations, and the historical `RECOMMENDED — AWAITING USER REVIEW` status lines are preserved unchanged, so the historical evidence is not rewritten as if approval had existed earlier.

- Architectural approval: **RECORDED (2026-11-26)**.
- Execution authorization (SQL / migration / hosted operation / app or credential changes): **NOT GRANTED**.
- File modified by the amendment: this report only.
- No database, hosted-project, or application change occurred.

---

## Documentation amendment record — 2026-12-06 (supersede)

**Status: `SUPERSEDED — SHARED-ACCESS / PER-BATCH MODEL ADOPTED`**

The 2026-11-26 architecture-only approval (retain four MAIN tables; do not
promote the five TEST `incubation_*` tables; defer ownership/membership) is
formally superseded for the fields below. The historical recommendation and
approval text above are preserved unchanged so the evidence chain is not
rewritten.

**What changed and why**

1. Kath's updated feature inventory requires shared access (owner + invited
   monitors), per-batch ownership, and per-batch settings.
2. The TEST baseline already contains the five `incubation_*` tables, the
   ownership model, and the eight `shared_*` RPCs; the Flutter shared-access
   screens/service were merged from the preserved branch.
3. A global single settings row cannot serve two verified owners, so
   `active_settings` becomes one row per batch (`session_id`).

**Superseded fields**

- "Do not promote the five TEST-only `incubation_*` tables" → **superseded**.
  The ownership/membership model is adopted; the tables are part of the
  forward TEST→MAIN chain.
- "Do not promote TEST's ownership/membership policies, functions, triggers, or
  per-owner active-session model" → **superseded** for the same scope.
- "Future ownership, membership, and multi-incubator functionality require
  separate review and authorization" → **satisfied** by the approved shared
  access feature inventory.
- "No new MAIN tables without a separate assessment" → **satisfied** by the
  shared-access agreement and the TEST baseline replay evidence.

**Preserved fields**

- The machine-centric migration package is still **not** executed.
- No optional CHECK constraints are introduced by this supersede alone.
- Any actual TEST/MAIN application, Auth setting change, deployment, backup or
  rollback still requires separate explicit execution authorization.

**Implementation state**

- Candidate migration:
  `supabase/migrations/20261205000000_per_batch_settings_and_start_incubation.sql`.
- Not applied to TEST or MAIN. No hosted operation was performed by this
  amendment.
- MAIN remains on the legacy permissive profile until the forward chain is
  applied and verified.
