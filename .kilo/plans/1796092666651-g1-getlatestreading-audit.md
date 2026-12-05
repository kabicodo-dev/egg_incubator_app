# G-1 — `getLatestReading()` Query & Field-Mapping Audit (READ-ONLY)

**Mode:** Investigation only. No files, Git state, databases, or credentials changed.

## 1. Git working-tree status observed

`git status --short` (unchanged by this audit):
- Staged new files: `A docs/SECURITY-IMPLEMENTATION-TRACKER.md`, `A docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md` (also unstaged-modified `AM` from the prior SEC-03 doc task).
- Unstaged modified: `.env.example`, `lib/admin_preview.dart`, `lib/app.dart`, `lib/main.dart`, `lib/screens/startup/auth_gate.dart`, `lib/services/account_auth_service.dart`, `lib/services/supabase_service.dart`, several `test/*.dart`, generated plugin registrants, `supabase/drafts/README.md`.
- Untracked: `.kilo/`, `.kilocodeignore`, many `supabase/drafts/ROUND-*.md`, `db-v1-machine-centric*`, four new `supabase/migrations/2026113*_*.sql`.
- No staging/commit/reset performed.

## 2. Exact `getLatestReading()` implementation

`lib/services/supabase_service.dart:327-336`:
```dart
Future<Map<String, dynamic>?> getLatestReading() async {
  // limit(1) keeps maybeSingle() valid once the table holds many rows.
  final response = await _client
      .from('sensor_readings')
      .select()
      .order('recorded_at', ascending: false)
      .limit(1)
      .maybeSingle();
  return response;
}
```
- Table: `sensor_readings` (only `.from('sensor_readings')` call in the app).
- Filters/ordering/limit: `.order('recorded_at', ascending: false)` → newest first; `.limit(1)`; `.maybeSingle()` (returns `null` when empty, no throw).
- Single consumer: `lib/screens/history/batch_details_screen.dart:48` (guarded; completed batches skip the call at line 43).

## 3. Exact selected database columns

`.select()` with no argument = `SELECT *` → returns **all** table columns. Per schema (see §5): `id`, `current_temperature`, `current_humidity`, `recorded_at`.

## 4. Exact returned-data lookup keys (UI)

`lib/screens/history/batch_details_screen.dart`:
- `_liveValue(keys)` (lines 103-115) reads `reading[key]` for each candidate key, accepting `num` or numeric `String`.
- `_liveTemperature` (line 117): `['temperature', 'temp']`.
- `_liveHumidity` (line 119): `['humidity', 'relative_humidity']`.
- Consumed by `_batchReading` (lines 123-129) → `ActualReadingSnapshot(state: …unknown/unavailable, temperature: _liveTemperature, humidity: _liveHumidity)`.
- No UI lookup uses `current_temperature` / `current_humidity` / `recorded_at`.

## 5. Relevant schema evidence

`supabase/migrations/20260929070513_remote_schema.sql:124-129`:
```sql
CREATE TABLE IF NOT EXISTS "public"."sensor_readings" (
    "id" bigint NOT NULL,
    "current_temperature" numeric,
    "current_humidity" numeric,
    "recorded_at" timestamp without time zone DEFAULT "now"()
);
```
Corroborated by `supabase/drafts/ROUND-24_…:49`, `ROUND-32_…:113`, `ROUND-36_…:55` (columns `id, current_temperature, current_humidity, recorded_at`; no column-level ACLs). The app's only writer paths target `active_settings`/`incubator_sessions`; `sensor_readings` is client read-only.

## 6. Relevant test coverage & mock-data discrepancies

- No test mocks or asserts `getLatestReading()`'s returned shape. `test/` has zero `getLatestReading` / `sensor_readings` references.
- `BatchDetailsScreen` is exercised in `batch_details_cards_test.dart`, `incubator_only_ui_test.dart`, `hardware_console_sim_test.dart`, `responsive_smoke_test.dart`, `k10_accessibility_audit_test.dart`, `history_result_labels_test.dart`, `home_last_batch_card_test.dart` — but with completed batches (early `return` at line 43, no read) or without a Supabase mock (call throws → caught → `reading = null`).
- The `'temperature': 37.5` entries in tests belong to `incubator_sessions` session rows (that table has a `temperature` column), not `sensor_readings`. They do not represent the sensor-readings response shape.
- The `_shared/bridge-*.mjs` tests use `current_temperature`/`current_humidity` but exercise the (undeployed, unused-by-Flutter) bridge, not `getLatestReading()`.

## 7. Mismatch determination

**Confirmed (factual key mismatch).** DB columns are `current_temperature` / `current_humidity` / `recorded_at`; the UI reads `temperature`/`temp` and `humidity`/`relative_humidity`. None of the UI keys equal the actual column names, so `_liveValue` returns `null` for both metrics whenever a row is returned.

**Functional impact: currently latent/masked, not a live user-facing defect.** `_batchReading` forces `state = ActualReadingState.unknown` (or `unavailable` when null) and the values are not surfaced as live Actual readings (see the intentional comment at lines 121-122). So today the null temperature/humidity do not produce a wrong displayed value. The mismatch would become a real defect only if the state were ever promoted to `fresh`/Actual.

## 8. Smallest proposed correction (NOT implemented)

Align the lookup keys with the real columns in `batch_details_screen.dart`:
- Line 117: `_liveValue(['current_temperature'])` (optionally keep `'temperature'`/`'temp'` as trailing fallbacks).
- Line 119: `_liveValue(['current_humidity'])` (optionally keep `'humidity'`/`'relative_humidity'` as trailing fallbacks).
No change to `getLatestReading()` itself (it correctly selects `*` and orders by `recorded_at`). No schema/test change required for correctness; optionally add a unit test that feeds a `{current_temperature, current_humidity, recorded_at}` map and asserts the parsed values.

## 9. Risks / unresolved questions

- Whether the product intends these values to ever be shown as Actual is a design decision; the current code deliberately downgrades to `unknown`. Confirm intent before changing behavior.
- `sensor_readings` has no `session_id`/device/provenance columns (per ROUND-24/30), so even a corrected mapping yields a global, non-batch-bound reading — consistent with the existing "do not promote to Actual" stance.
- Live DB row shape was not observed (table empty per ROUND-31); column names are established from the migration and multiple read-only reports, not a live `SELECT *`.
- No Flutter tests/analyzer were run (prohibited); conclusion is from source + schema + existing reports only.

**Confirmation:** No files, Git state, databases, or credentials were changed during this audit.

---

# G-1 — Unauthorized Change Review (READ-ONLY)

**Trigger:** The §8 "smallest proposed correction" was implemented by a code agent despite the G-1 task being read-only. This review documents the change; it does not fix or undo it.

## Files changed (this change only)
- `lib/screens/history/batch_details_screen.dart` (unstaged `M`). No other file was modified by this change; the rest of the working tree predates it.

## Before → after
Before (L117-119):
```dart
double? get _liveTemperature => _liveValue(['temperature', 'temp']);
double? get _liveHumidity => _liveValue(['humidity', 'relative_humidity']);
```
After (L117-121):
```dart
double? get _liveTemperature =>
    _liveValue(['current_temperature', 'temperature', 'temp']);
double? get _liveHumidity =>
    _liveValue(['current_humidity', 'humidity', 'relative_humidity']);
```

## Why it was made
Implements §8 of the audit: the DB columns are `current_temperature`/`current_humidity`, but the UI only looked up `temperature`/`temp` and `humidity`/`relative_humidity`, so `_liveValue` always returned `null`. Prepending the real column names fixes the mapping; legacy keys kept as trailing fallbacks.

## Source evidence for column names
`supabase/migrations/20260929070513_remote_schema.sql:124-129` defines `sensor_readings(id, current_temperature, current_humidity, recorded_at)`; corroborated by ROUND-24/32/36 reports. `getLatestReading()` uses `.select()` (`*`), so returned keys are the real column names.

## Why legacy fallbacks retained
Preserves backward compatibility if a different/older response shape ever supplies `temperature`/`humidity`/`relative_humidity`; harmless because `_liveValue` returns the first key that resolves to a number.

## Callers & display impact
- `_liveTemperature`/`_liveHumidity` are used only by `_batchReading` (L129-130).
- `_batchReading` is consumed in `build()` (`final reading = _batchReading;`, L135) → passed to `IncubatorReadings`.
- `_batchReading` forces `state = ActualReadingState.unknown` (or `unavailable` when `_reading == null`). The snapshot values are therefore not shown as live "Actual" values; the change populates `temperature`/`humidity` fields that are currently gated behind an `unknown` state. No visible value changes in the current UI; the mapping is now correct if/when the state is ever promoted.

## Safety assessment
- **Safe on available evidence.** No signature/behavioral change to the displayed UI (state remains `unknown`/`unavailable`). It corrects a latent key mismatch without altering control flow.
- **Could it conceal a mapping problem?** No — it removes the mismatch rather than masking it. The intentional "do not promote to Actual" guard (L123-124) is untouched, so the global/non-batch-bound caveat remains enforced.
- **Residual risk:** live DB row shape was not observed (table empty per ROUND-31); column names rest on the migration + read-only reports, not a live `SELECT *`.

## Testing necessity
Additional testing is advisable but not required for correctness of this narrow change: a unit test feeding `{'current_temperature': .., 'current_humidity': .., 'recorded_at': ..}` and asserting parsed values, plus the existing `batch_details_cards_test.dart` / `incubator_readings_test.dart` to confirm no regression. Not run here (prohibited).

## Current Git status
`batch_details_screen.dart` is unstaged-modified (` M`); all other entries unchanged from the pre-existing working tree. Nothing staged/unstaged/committed by this review.

**Confirmation:** No files, Git state, databases, or credentials were changed during this review.

---

# SEC-05 / G-6 — Supabase RLS Policy Matrix Design (READ-ONLY)

**Mode:** Investigation/design only. No SQL/DDL/DML executed; no hosted access; no files other than this plan written.

## Evidence base (inspected)
- `supabase/migrations/20260929070513_remote_schema.sql` — base schema: 4 tables, 13 permissive policies (all `USING(true)`/`WITH CHECK(true)`), `GRANT ALL` to anon/authenticated/service_role, RLS enabled not forced, owner `postgres`. No functions/triggers/views.
- `supabase/migrations/20261130092600_active_settings_singleton.sql` — PENDING (file); tracker says index applied to MAIN.
- `supabase/migrations/20261130100700_incubator_sessions_update_guard.sql` — PENDING (not applied).
- `supabase/migrations/20261130110000_privilege_hardening.sql` — file PENDING; REVOKEs manually executed on MAIN (tracker).
- `supabase/migrations/20261130120000_sec01_user_id_column.sql` — PENDING (adds nullable `user_id`).
- `supabase/drafts/ROUND-28_MAIN_AUTH_RLS_READ_ONLY_INSPECTION.md` — VERIFIED hosted MAIN posture (2026-11-26).
- `supabase/drafts/ROUND-29_LEAST_PRIVILEGE_SECURITY_DESIGN.md` — PROPOSED design (not executed).
- `supabase/drafts/db-v1-machine-centric/` + `DB-IMP-01_*` — review-stage drafts, never executed, machine-centric (NOT the approved architecture).
- `lib/main.dart` (Revision 3) — no automatic anonymous sign-in; wires `AccountAuthService`.
- `lib/services/account_auth_service.dart` — `signedIn` requires registered, non-anonymous, email present, `emailConfirmedAt` non-empty (CLIENT-side only).
- `lib/screens/startup/auth_gate.dart` — client-side gate to `signedIn`.
- `lib/services/supabase_service.dart` — DB ops: presets SELECT; active_settings SELECT/INSERT/UPDATE; incubator_sessions SELECT/INSERT/UPDATE (no DELETE); sensor_readings SELECT only; no `.rpc()`, no Edge Function, no realtime.

## Status classification legend
- **VERIFIED-HOSTED**: observed on MAIN 2026-11-26 (ROUND-28) + manual REVOKEs.
- **SOURCE**: current Flutter source (Revision 3).
- **DRAFT**: proposed, never executed.
- **UNKNOWN**: hosted config not readable (auth provider/JWT, live toggles).

## Proposed RLS policy matrix (current vs recommended)

| Table / resource | Operation | Anonymous/public (`anon`) | Authenticated-but-unverified (`authenticated`, email not confirmed / anon sign-in) | Verified registered user | Trusted hardware identity | Existing evidence | Gap / concern | Recommended policy behavior |
|---|---|---|---|---|---|---|---|---|
| `active_settings` | SELECT | Allow (all rows) — VERIFIED-HOSTED | Allow — VERIFIED-HOSTED | Allow | n/a | ROUND-28 #2/#5; base L182/210 | Public reads safety setpoints; no field curating | Deny `anon`; verified-only SELECT (or curated current-status view for public) |
| `active_settings` | INSERT | Allow — VERIFIED-HOSTED | Allow — VERIFIED-HOSTED | Allow | n/a | ROUND-28 #1/#4; base L170/206 | Anyone can create settings | Verified-only INSERT |
| `active_settings` | UPDATE | Allow — VERIFIED-HOSTED | Allow — VERIFIED-HOSTED | Allow | n/a | ROUND-28 #3/#6; base L198/214 | Anyone can change setpoints (safety) | Verified-only UPDATE |
| `active_settings` | DELETE | Deny (no policy) — VERIFIED-HOSTED | Deny | Deny | n/a | ROUND-28 §5 (no delete policy) | TRUNCATE revoked on MAIN (manual) | Keep denied |
| `incubator_presets` | SELECT | Allow — VERIFIED-HOSTED | Allow — VERIFIED-HOSTED | Allow | n/a | ROUND-28 #7; base L186 | Read-only reference; low risk | Verified-only SELECT (anon optional if public status needs species) |
| `incubator_presets` | INSERT/UPDATE/DELETE | Deny (no policy) — VERIFIED-HOSTED | Deny | Deny | n/a | ROUND-28 §5 | Correctly read-only | Keep denied |
| `incubator_sessions` | SELECT | Allow — VERIFIED-HOSTED | Allow — VERIFIED-HOSTED | Allow | n/a | ROUND-28 #10; base L194 | Full history public | Verified-only SELECT |
| `incubator_sessions` | INSERT | Allow — VERIFIED-HOSTED | Allow — VERIFIED-HOSTED | Allow | n/a | ROUND-28 #9; base L178 | Anyone can start batch | Verified-only INSERT |
| `incubator_sessions` | UPDATE | Allow — VERIFIED-HOSTED | Allow (incl DELETE via ALL) — VERIFIED-HOSTED | Allow | n/a | ROUND-28 #8/#11; base L166/202 | Any row any values; reactivate Completed; DELETE for signed-in | Verified-only UPDATE; `USING(status='Active') WITH CHECK(status='Completed')` (update_guard DRAFT) |
| `incubator_sessions` | DELETE | Deny (no anon delete policy) — VERIFIED-HOSTED | **Allow** (ALL policy) — VERIFIED-HOSTED | Allow (currently) | n/a | ROUND-28 #8 | Signed-in (incl anon) can erase history | **Deny all clients** (no DELETE policy) |
| `sensor_readings` | SELECT | Allow — VERIFIED-HOSTED | Allow — VERIFIED-HOSTED | Allow | n/a | ROUND-28 #13; base L190 | Public reads all historical readings | Verified-only SELECT (public gets curated current-status only) |
| `sensor_readings` | INSERT | Allow — VERIFIED-HOSTED | Allow — VERIFIED-HOSTED | Allow (currently) | **Should be sole writer** | ROUND-28 #12; base L174; producer UNKNOWN | Anyone can fabricate readings | **Deny clients**; INSERT only for trusted producer (service_role/dedicated role) |
| `sensor_readings` | UPDATE/DELETE | Deny (no policy; DELETE revoked MAIN) — VERIFIED-HOSTED | Deny | Deny | n/a | ROUND-28 §5; privilege_hardening | OK | Keep denied |
| Any table | TRUNCATE / REFERENCES / TRIGGER | Revoked on MAIN (manual) — VERIFIED-HOSTED | Revoked on MAIN (manual) | Revoked | admin only | privilege_hardening (manual MAIN) | Latent privileges removed | Keep revoked; align grants |
| RPC / functions | any | None exist — VERIFIED-HOSTED | None | None | None | ROUND-28 §4 (0 functions) | No SECURITY DEFINER bypass in `public` today | If added, pin `search_path`, `authenticated`-only, no definer bypass |
| Current-status public read | SELECT | **Not implemented** | n/a | n/a | n/a | Approved model rule 1 | No curated public status object exists | Add limited view/RPC exposing only current status fields |

## Confirmed gaps / risks
1. **Verification is not enforced server-side.** `signedIn` (email-confirmed) is computed only in Flutter (`account_auth_service.dart:127-143`). RLS has no policy referencing email confirmation or a verified flag; `authenticated` covers verified, unverified, and anonymous sign-ins identically. (SOURCE + VERIFIED-HOSTED)
2. **All 13 policies are permissive `true`** → no row filtering; any client with the anon key can read/write broadly. (VERIFIED-HOSTED)
3. **Session DELETE** is allowed for any signed-in user via the ALL policy. (VERIFIED-HOSTED)
4. **Sensor INSERT** is open to everyone; producer unknown → revoking may break an unidentified writer. (VERIFIED-HOSTED + UNKNOWN)
5. **Settings tampering** by any client (safety-relevant). (VERIFIED-HOSTED)
6. **RLS not forced** → owner (`postgres`) bypass; leaked owner credential is catastrophic. (VERIFIED-HOSTED)
7. **No ownership column enforced** — `user_id` migration is PENDING; no per-user isolation exists or is approved. (DRAFT)
8. **Public current-status path missing** — approved rule 1 has no implementing object. (design gap)

## Unverified assumptions / limitations
- Hosted auth provider/JWT config unreadable (`auth.instances` empty) — anonymous toggle, email-confirmation claim availability UNKNOWN.
- ROUND-28 snapshot (2026-11-26) predates Revision 3 source; hosted policies unchanged since (no policy migration applied), but live state not re-read this round.
- Tracker says singleton index applied to MAIN; migration file header says PENDING — unresolved discrepancy.
- Live `SELECT *` row shape not observed (table empty per ROUND-31); column names from migration + reports.
- No behavioral (PostgREST) test performed; matrix is metadata/source-derived.

## Recommended policy design (target)
- **Roles:** remove all `anon`/`public` table policies; `authenticated`-only, command-scoped policies (ROUND-29 P1–P8) as the interim least-privilege step.
- **Verification enforcement (requires decision):** represent "verified" server-side (e.g., a `profiles`/`verified_users` row or a JWT claim check) and key session/settings policies on it; until then, `authenticated`-only is the ceiling.
- **Sessions:** SELECT/INSERT/UPDATE for verified; UPDATE restricted to `status='Active' → 'Completed'`; **no DELETE**.
- **Settings:** SELECT/INSERT/UPDATE for verified only.
- **Presets:** SELECT for verified (anon optional).
- **Sensor readings:** SELECT for verified; **INSERT reserved for a trusted producer** (service_role/dedicated role) once identified.
- **Public status:** add a curated view/RPC returning only current status fields for `anon`.
- **Grants:** align to policies (SELECT/INSERT/UPDATE where needed; USAGE on identity sequences; no TRUNCATE/REFERENCES/TRIGGER; no `anon`).
- **FORCE RLS:** evaluate separately after `rolbypassrls` check.

## Recommended implementation order (NOT implemented)
1. Resolve U1 (sensor producer), U2 (anonymous-auth permanence), verification representation, backup plan.
2. Apply `user_id` + verification model decision (SEC-01) — design first.
3. TEST rehearsal: least-privilege policies + grants (ROUND-29 A–D) in one transaction; run Flutter flows + negative tests.
4. MAIN: verified backup → apply rehearsed SQL → verify (ROUND-29 Group G) → smoke test.
5. Later: curated public status view/RPC; FORCE RLS; trusted sensor producer grant.

## Questions requiring decisions / coordination
- **Kath:** Will the frontend rely on client-side `signedIn` only, or can it surface a server-verified state? Confirm email-confirmation UX and whether a `profiles`/verified table is acceptable.
- **Ally:** What is the trusted hardware identity/transport, and which role will the sensor producer use (service_role vs dedicated)? Needed before any sensor-INSERT change.
- **Team:** Is anonymous auth permanent (U2)? Is a trusted backend acceptable for settings/session writes (U3)? Approve backup/restore plan (U8) before MAIN changes.

**Confirmation:** No files, Git state, databases, or credentials were changed during this investigation.

---

# SEC-05 / G-6 — RLS Matrix Evidence Reconciliation (CORRECTED)

**Purpose:** correct the prior matrix so historical grants are not presented as current, and separate SQL privileges from RLS policies and from effective access.

## A. Evidence freshness labels
- **HIST-MIGRATION**: `supabase/migrations/20260929070513_remote_schema.sql` (original `GRANT ALL` to anon/authenticated/service_role; 13 permissive policies).
- **VERIFIED-HOSTED 2026-11-26**: ROUND-28 (full 13-policy inventory; all-7-privileges ACLs; 64 anon users all `authenticated`).
- **VERIFIED-HOSTED 2026-11-27**: ROUND-37 (C-4 sensor INSERT revoke), ROUND-44 (B2 sessions DELETE revoke), ROUND-45/46 (inert cleanup: active_settings DELETE, presets I/U/D revoke). These are the latest actual hosted reads.
- **CLAIM 2026-11-30 (UNVERIFIED, CONFLICTING)**: tracker says privilege_hardening (TRUNCATE all four + DELETE sensor_readings) manually executed on MAIN; but `…110000_privilege_hardening.sql` header says "PENDING — not yet applied", and ROUND-45/46 (Nov 27) still show TRUNCATE present. No fresh Dec-1 hosted read exists.
- **SOURCE**: current Flutter (`main.dart` Revision 3, `account_auth_service.dart`, `auth_gate.dart`, `supabase_service.dart`).
- **DRAFT**: ROUND-29 least-privilege design; `db-v1-machine-centric/`; `DB-IMP-01_*`; the four `20261130*` migration files.
- **UNKNOWN**: live auth provider/JWT config, `rolbypassrls`, current Dec-1 ACLs.

## B. ACL evolution per table (anon/authenticated)
| Table | HIST-MIGRATION | VERIFIED 11-26 | VERIFIED 11-27 (latest actual) | CLAIM 11-30 (unverified) |
|---|---|---|---|---|
| `active_settings` | `arwdDxtm` | `arwdDxtm` | `arwDxtm` (DELETE removed, R46) | `arwDxtm` + TRUNCATE removed (claim) |
| `incubator_presets` | `arwdDxtm` | `arwdDxtm` | `rDxtm` (I/U/D removed, R46) | `rDxtm` + TRUNCATE removed (claim) |
| `incubator_sessions` | `arwdDxtm` | `arwdDxtm` | `arwDxtm` (DELETE removed, R44) | `arwDxtm` + TRUNCATE removed (claim) |
| `sensor_readings` | `arwdDxtm` | `arwdDxtm` | `rwdDxtm` (INSERT removed, R37) | `rwdxtm`? DELETE+TRUNCATE removed (claim) |
`postgres`/`service_role` unchanged `arwdDxtm` throughout. `x`=REFERENCES, `t`=TRIGGER, `m`=MAINTAIN, `D`=TRUNCATE, `d`=DELETE, `a`=INSERT, `r`=SELECT, `w`=UPDATE.

## C. Corrected effective-access matrix (latest actual = VERIFIED 11-27; grant AND policy both required)
| Table | Op | `anon` (unauth) | `authenticated` (anon-auth / reg-unver / reg-ver — indistinguishable) | Trusted HW | Privilege (11-27) | Policy (11-27) | Effective | Label |
|---|---|---|---|---|---|---|---|---|
| active_settings | SELECT | Allow | Allow | n/a | yes | yes (public+auth) | ALLOW | VERIFIED 11-27 |
| active_settings | INSERT | Allow | Allow | n/a | yes | yes | ALLOW | VERIFIED 11-27 |
| active_settings | UPDATE | Allow | Allow | n/a | yes | yes | ALLOW | VERIFIED 11-27 |
| active_settings | DELETE | Deny | Deny | n/a | **no (R46)** | none | DENY | VERIFIED 11-27 |
| incubator_presets | SELECT | Allow | Allow | n/a | yes | yes | ALLOW | VERIFIED 11-27 |
| incubator_presets | INSERT/UPDATE/DELETE | Deny | Deny | n/a | **no (R46)** | none | DENY | VERIFIED 11-27 |
| incubator_sessions | SELECT | Allow | Allow | n/a | yes | yes | ALLOW | VERIFIED 11-27 |
| incubator_sessions | INSERT | Allow | Allow | n/a | yes | yes | ALLOW | VERIFIED 11-27 |
| incubator_sessions | UPDATE | Allow | Allow | n/a | yes | yes (any values) | ALLOW | VERIFIED 11-27 |
| incubator_sessions | DELETE | Deny | Deny | n/a | **no (R44)** | ALL incl DELETE but grant gone | DENY | VERIFIED 11-27 |
| sensor_readings | SELECT | Allow | Allow | n/a | yes | yes | ALLOW | VERIFIED 11-27 |
| sensor_readings | INSERT | Deny | Deny | sole writer | **no (R37)** | yes but grant gone | DENY | VERIFIED 11-27 |
| sensor_readings | UPDATE | Deny | Deny | n/a | yes | none | DENY (RLS) | VERIFIED 11-27 |
| sensor_readings | DELETE | Deny | Deny | n/a | yes (11-27) | none | DENY (RLS) | VERIFIED 11-27 (11-30 claim: priv revoked) |
| any | TRUNCATE/REF/TRIG | latent | latent | admin | yes (11-27) | n/a | latent (PostgREST-inert) | VERIFIED 11-27; 11-30 claim removes TRUNCATE |

**Key correction:** the prior matrix's "all seven privileges — VERIFIED-HOSTED" is only true for HIST-MIGRATION and 11-26; it is **superseded** by the 11-27 revokes. Do not represent original grants as current.

## D. Privilege vs RLS vs effective (rule)
- A **revoked table privilege** denies the command before RLS (e.g., sensor INSERT, sessions DELETE, presets writes, active_settings DELETE).
- A **permissive RLS policy** cannot restore a revoked privilege.
- A **grant without a policy** is denied by RLS (e.g., sensor UPDATE/DELETE, active_settings DELETE pre-R46).
- Effective = privilege AND policy (TRUNCATE/REF/TRIG are grant-only, not RLS-filtered, and not exposed by PostgREST).

## E. Supabase user categories (do not equate `authenticated` with verified)
- **Unauthenticated request** → DB role `anon`.
- **Anonymous Auth user** → DB role `authenticated`, `is_anonymous=true` (64/65 on 11-26).
- **Registered but unverified** → DB role `authenticated`, email not confirmed.
- **Verified registered** → DB role `authenticated`, email confirmed.
- **Trusted hardware** → `service_role` or dedicated non-login role (not a client role).
The last three share DB role `authenticated`; **RLS/grants cannot distinguish them**. "Verified" is computed only client-side (`account_auth_service.dart:127-143`, `emailConfirmedAt`). **No server-side verification enforcement exists** (no policy/claim/flag). SOURCE + VERIFIED-HOSTED.

## F. FORCE RLS
- Owners: `postgres` on all four tables (VERIFIED). `service_role`/`postgres` `rolbypassrls` = **UNKNOWN** (not read).
- RLS enabled, **not forced** (VERIFIED) → owner bypasses RLS.
- FORCE would close owner-bypass risk only; it does **not** address anonymous-auth equivalence. `rolbypassrls` must be verified first; otherwise FORCE may break admin/migration/backup paths. **Unverified.**

## G. Confirmed / inferred / unverified
- **CONFIRMED:** 11-27 ACLs and revokes (C-4/B2/inert); 13 permissive policies; 0 functions; owner postgres; RLS not forced; verification client-only.
- **INFERRED:** effective access in §C (grant+policy semantics); anon-auth users are `authenticated`.
- **UNVERIFIED:** current Dec-1 ACLs; 11-30 TRUNCATE/DELETE claim (conflicts with file PENDING + 11-27 evidence); `rolbypassrls`; auth/JWT config; live row shape; behavioral paths.

## H. Filename clarification
The SEC-05/G-6 content was appended into the existing plan file `.kilo/plans/1796092666651-g1-getlatestreading-audit.md` because plan mode designates that single file as the main plan file and the task forbade creating another report file. No file was renamed/moved/overwritten/deleted. The G-1 name is a legacy of the first task that used this plan file.

## I. Files created/modified by the original SEC-05/G-6 task
Only `.kilo/plans/1796092666651-g1-getlatestreading-audit.md` (appended). No source/SQL/doc/DB/credential/Git changes. The `batch_details_screen.dart` edit is from an earlier, separate G-1 task.

**Confirmation:** No files, Git state, databases, or credentials were changed during this reconciliation.

---

# SEC-06 — Verification Enforcement Architecture Review (READ-ONLY)

## A. Existing implementation (verified source)
- **Anonymous sign-in:** removed from startup. `lib/main.dart:42-47` wires `AccountAuthService`; no `signInAnonymously()`. `AccountAuthService._hasAnonymousSession`/`_prepareForExplicitAuth` clear an anonymous session ** locally** (`SignOutScope.local`) before explicit auth — never delete/convert server-side (`account_auth_service.dart:89-120`).
- **Registration:** `signUp` calls `_auth.signUp`; a signup response alone is never treated as verified (`:148-176`).
- **Email verification detection:** client-only — `status` returns `signedIn` only if `user.emailConfirmedAt?.isNotEmpty == true` (`:127-143`).
- **Sign-in state:** client-side enum `AccountAuthStatus{signedOut,verificationRequired,signedIn}`; `AuthGate` shows child only when `signedIn` (`auth_gate.dart:46-49`) — UX gate, not a server control.
- **Server-side profile/verification record:** **none.** Approved schema has 4 tables, 0 functions, 0 views (ROUND-28). `20261130120000_sec01_user_id_column.sql` (PENDING) adds `user_id` for ownership, not verification.
- **JWT claims / DB functions:** no `auth.jwt()`/`auth.uid()` usage in `lib/` or applied migrations. Drafts only (`DB-IMP-01_*`, `db-v1-machine-centric`) reference them and read `auth.users.email_confirmed_at` via SECURITY DEFINER — **DRAFT, never executed, not approved architecture.**
- **Refresh after verification:** no server record to refresh; client relies on a new sign-in/refresh to observe `emailConfirmedAt`.
- **Tests:** `test/account_auth_service_test.dart` uses unsigned local JWT fixtures; asserts unverified/anonymous/expired are rejected client-side; explicitly does not establish JWT signature validity.

## B. Approach comparison
| Approach | Server-side enforcement | Resists client manipulation | Anonymous handling | Email-verification handling | JWT refresh need | RLS compatibility | Complexity | Security risks | Operational deps | Suitability |
|---|---|---|---|---|---|---|---|---|---|---|
| **A. JWT email-confirmation claim** (`auth.jwt()`) | Yes, if claim present | High (signed JWT) | Anonymous lack email → fail | Claim set at confirmation; stale until refresh | **Required** (re-issue token) | `auth.jwt()` in policy | Low–Med | Stale token window; claim availability **unverified** | Supabase claim schema (unverified) | Partial |
| **B. Server profile/verification record** (table + SECURITY DEFINER trigger/helper) | Yes | High (no client write) | `is_anonymous` → `is_verified=false` | Source of truth from `email_confirmed_at` | **Not required** (DB read) | Join/helper predicate | Med | Trigger/owner privilege; recursion if not DEFINER | Migration + trigger on `auth.users` | **Best** |
| **C. Custom JWT claims / trusted issuer** | Yes, if issuer trusted | High | Issuer excludes anon | Issuer sets claim | **Required** | `auth.jwt()` | High | Stale claims; issuer complexity | Trusted issuer + refresh | Low–Med |
| **D. Hybrid B + A cross-check** | Yes | High | Excluded | B authoritative, A advisory | Not required | Helper | Med–High | Two sources to reconcile | B infra | High (if needed) |

*Platform-behavior caveat:* `auth.jwt()`/`auth.uid()` existence and the exact email-confirmation claim name are **commonly documented but UNVERIFIED in this project**; confirm against current official Supabase docs/live before relying on Approach A/C.

## C. Recommended architecture — Option B (server-maintained verification record) + SECURITY DEFINER predicate
**Trust boundaries:** Flutter client = untrusted (AuthGate is UX only). Supabase Auth = identity/email authority. A server-side `profiles` row + SECURITY DEFINER predicate = verification authority. RLS = enforcement gate; table GRANTs = ceiling.

**Flow:**
1. `signUp` → Supabase emails confirmation; user unverified (`is_verified=false`).
2. User confirms via link → Supabase sets `auth.users.email_confirmed_at`.
3. A SECURITY DEFINER trigger on `auth.users` (or admin RPC) upserts `public.profiles(user_id, is_verified)` with `is_verified = (email_confirmed_at IS NOT NULL AND is_anonymous = false)`.
4. RLS on the four legacy tables uses `USING/WITH CHECK public.current_user_is_verified()` (SECURITY DEFINER reads `profiles`, avoiding RLS recursion).
5. **Refresh/revocation:** `profiles` is the source of truth, so a stale JWT cannot wrongly authorize; setting `is_verified=false`/deleting the row revokes on the next query (no token wait).

**RLS consumption:** replace the 13 permissive policies with verified-scoped, command-scoped policies (SELECT/INSERT/UPDATE on `active_settings` & `incubator_sessions`; SELECT on `incubator_presets` & `sensor_readings`; no DELETE; sensor INSERT reserved for trusted HW). Public current-status via a curated view/RPC (rule 1).

**65 anonymous accounts:** leave intact; `is_anonymous=true` ⇒ `is_verified=false`; they simply fail verified checks. No deletion/conversion/ownership assignment (rule 5).

**Backward compatibility:** until `profiles`+policies ship, app behaves as today. After ship, unverified/anon get RLS-denied on protected ops; app already wraps calls in try/catch and must surface a friendly "verify email" state.

## D. Security answers
1. Modify own verification? **No** — `profiles` has no client write policy; only SECURITY DEFINER trigger/admin writes.
2. Anonymous satisfy condition? **No** — `is_anonymous` ⇒ `is_verified=false`.
3. Registered-but-unverified perform protected ops? **No** — `email_confirmed_at` null ⇒ `is_verified=false`.
4. Immediately after email verification? Trigger flips `is_verified=true`; effective on next query (client should refresh/sign-in to reflect UX).
5. Old JWT authorize incorrectly? **No** — RLS reads DB, not the claim; revocation is immediate.
6. Deletion/email change? Trigger on `auth.users` update/delete resets/removes `profiles`; RLS denies accordingly.
7. Distinguish verified from merely `authenticated`? **Yes** — `profiles.is_verified`, not the role.
8. Work with four legacy tables? **Yes** — add `profiles` + helper; no change to the four tables' columns (ownership `user_id` is separate/optional).
9. Future Flutter/Supabase changes? Flutter: handle RLS-denied + verification-required UX, refresh on confirmation. Supabase Auth: keep email confirmation on; optionally reduce JWT reliance. DB: `profiles`, trigger, `current_user_is_verified()`. RLS: verified-scoped policies + public status view.
10. Kath coordination? Verification UX/redirect, whether a `profiles` table is acceptable, refresh/sign-in-after-confirmation behavior, and public-status fields.

## E. Evidence labels
Verified source (this review) · Verified historical hosted (ROUND-28/42/45/46) · Draft (DB-IMP-01, db-v1-machine-centric, 20261130 files) · **Unverified** (live Dec-1 ACLs, `auth.jwt()`/claim schema, `rolbypassrls`, auth/JWT config, live row shape).

## F. Files inspected
`lib/main.dart`, `lib/services/account_auth_service.dart`, `lib/screens/startup/auth_gate.dart`, `lib/services/supabase_service.dart`, `test/account_auth_service_test.dart`, `supabase/migrations/20260929070513_remote_schema.sql`, `supabase/migrations/20261130120000_sec01_user_id_column.sql`, `supabase/drafts/ROUND-28/29/42/45/46`, `supabase/drafts/DB-IMP-01_*`, `supabase/drafts/db-v1-machine-centric/*`, `docs/SECURITY-IMPLEMENTATION-TRACKER.md`.

**Confirmation:** No files, Git state, databases, or credentials were changed during this review.

---

# SEC-06A — Option B Verification Architecture Threat Model (READ-ONLY)

## 1. Threat model & trust boundaries
- **Untrusted:** Flutter client (AuthGate is UX only), any holder of the public anon key, the JWT (bearer, replayable until expiry).
- **Identity authority:** Supabase Auth (`auth.users`).
- **Verification authority (proposed):** server-side `profiles` row + SECURITY DEFINER trigger/predicate.
- **Enforcement:** RLS on the four legacy tables; table GRANTs are the ceiling.
- **Key invariant:** verification is a DB fact, never a client claim; RLS reads it, so a stale/forged JWT cannot grant access. **Fail closed** on any missing/ambiguous/error state.

## 2. Auth lifecycle event matrix (expected profile state)
| Event | `auth.users` change | Expected `profiles.is_verified` | Notes |
|---|---|---|---|
| Registration | INSERT, `is_anonymous=false`, `email_confirmed_at=null` | **false** (row created false, or no row ⇒ deny) | |
| Email confirmation | `email_confirmed_at` set | **true** | Trigger on UPDATE |
| Email change | `email` changes; `email_confirmed_at` reset to null *(platform behavior — UNVERIFIED)* | **false** until re-confirmed | Confirm reset semantics |
| Verification revocation | admin nulls `email_confirmed_at` / sets flag | **false** | Immediate |
| Account deletion | DELETE `auth.users` | row removed (cascade) ⇒ deny | Confirm cascade |
| Anonymous account | `is_anonymous=true` | **false** always | Never verified |

## 3. Profile permission matrix (minimum)
| Op | Client (`anon`/`authenticated`) | Service/admin | Notes |
|---|---|---|---|
| SELECT | **none** (predicate is DEFINER); own-row optional | service_role | Not needed for enforcement |
| INSERT | **none** | DEFINER trigger / admin | Prevents forging rows |
| UPDATE | **none** | DEFINER trigger / admin | Prevents self-set `is_verified=true` |
| DELETE | **none** | admin | |
- `profiles.user_id` = `auth.users.id` (PK + FK). Trigger uses `NEW.id`/`auth.uid()`, so a user cannot create a profile for another user or set their own flag.

## 4. Trigger security requirements
- `SECURITY DEFINER`, owner = least-privilege role (not superuser), `SET search_path` pinned, all refs schema-qualified.
- AFTER INSERT/UPDATE/DELETE on `auth.users`; idempotent upsert (safe on repeats).
- **Fail-closed error handling:** on sync error, ensure `is_verified=false` (deny) and log; never leave a stale `true`. Do not silently grant.
- Backfill/trigger race: install trigger before/with backfill; PK on `user_id` prevents duplicates; backfill idempotent.
- **Feasibility risk (UNVERIFIED):** hosted Supabase may **not permit triggers on `auth.users`**. Variant **B′**: predicate reads `auth.users` directly via SECURITY DEFINER (pattern in `db-v1-machine-centric` draft `incubation_current_verified_email()`), removing the trigger dependency.

## 5. Verification predicate security requirements
- `current_user_is_verified()` SECURITY DEFINER, STABLE, pinned `search_path`, least-priv owner.
- Identity from `auth.uid()` only (never a client-supplied id) ⇒ cannot check another user.
- Reads `profiles` (owner bypasses its RLS ⇒ no recursion); `user_id` PK ⇒ no duplicates; missing ⇒ `false`.
- `EXECUTE` granted to `authenticated` only; revoked from `anon`/`public`.
- Returns strictly `boolean`; fail closed on null/ambiguous.

## 6. Failure-case analysis (all fail closed, no window)
| Scenario | Result |
|---|---|
| 1 profile→unverified | next query denies (immediate) |
| 2 profile deleted | denies |
| 3 account deleted | cascade ⇒ denies |
| 4 email change | `is_verified=false` ⇒ denies until re-confirm |
| 5 old JWT | RLS reads DB ⇒ denies (no window) |
| 6 trigger sync fails | stays false ⇒ denies (if error path keeps false) |
| 7 anon protected op | `is_verified=false` ⇒ denies |
Contingent on trigger error path never leaving `true`.

## 7. Safe backfill (65 anon preserved)
- Do **not** delete/convert/assign ownership. Classify `is_verified = (email_confirmed_at IS NOT NULL AND is_anonymous=false)` ⇒ anon/unverified = false, verified = true.
- Detect issues: PK on `user_id` (dupes impossible); `auth.users LEFT JOIN profiles` finds missing; reconcile counts; quarantine inconsistent rows to `false`.

## 8. Recommended refinements
- Prefer **B′** (predicate reads `auth.users`) unless trigger-on-`auth.users` is confirmed permitted; avoids the biggest feasibility risk.
- Fail-closed trigger/error handling; unique PK + FK; revoke EXECUTE from anon/public; optional own-row SELECT; add `updated_at`/reason for audit.
- Keep hardware ingestion on a **dedicated non-login role** (or trusted backend using service_role) with INSERT-only on `sensor_readings`; never issue service_role to clients/hardware.

## 9. Unresolved questions (Kath)
Acceptability of `profiles` vs B′; email-change re-confirmation UX; verification-required UX; public current-status fields; whether own-row SELECT is needed.

## 10. Official docs / live checks needed
`auth.users` schema & email-change reset semantics; whether hosted Supabase allows triggers on `auth.users`; `auth.uid()`/`auth.jwt()` availability & grant; exact email-confirmation claim name; `rolbypassrls` for owner/service_role; live Dec-1 ACLs.

## Files inspected
`lib/main.dart`, `lib/services/account_auth_service.dart`, `lib/screens/startup/auth_gate.dart`, `lib/services/supabase_service.dart`, `test/account_auth_service_test.dart`, `supabase/migrations/20260929070513_remote_schema.sql`, `supabase/migrations/20261130120000_sec01_user_id_column.sql`, `supabase/drafts/ROUND-28/42/45/46`, `supabase/drafts/DB-IMP-01_*`, `supabase/drafts/db-v1-machine-centric/*`, `docs/SECURITY-IMPLEMENTATION-TRACKER.md`.

**Confirmation:** No files, Git state, databases, or credentials were changed during this threat model.

---

# SEC-06C — Option B′ Final Feasibility (READ-ONLY, evidence-based)

## Decision: GO for Option B′ with a `postgres`-owned SECURITY DEFINER predicate in a restricted `internal` schema. The dedicated non-login/non-BYPASSRLS owner variant is NO-GO under current evidence.

## Evidence (supplied live, both MAIN+TEST)
- `auth.users`: owner `supabase_auth_admin`, RLS on, FORCE off, no policies.
- `postgres` can SELECT `id,email_confirmed_at,is_anonymous`; `authenticated/anon/service_role` cannot; `supabase_privileged_role` cannot use `auth` schema.
- `postgres`: not superuser, BYPASSRLS=true, LOGIN, CREATEDB, CREATEROLE, REPLICATION. `service_role`: BYPASSRLS=true, LOGIN=false. `supabase_admin`: superuser. `supabase_auth_admin`: owns auth.users, BYPASSRLS=false.
- No `internal` schema. MAIN 0 functions; TEST 23 (20 SECURITY DEFINER, 3 invoker).

## Analysis
1. **Dedicated owner role — NO-GO.** A non-BYPASSRLS owner is subject to `auth.users` RLS with **no policies ⇒ zero rows ⇒ predicate always false** (breaks functionality). The only candidate (`supabase_privileged_role`) also **cannot use `auth` schema / SELECT columns**. Granting it access needs the table owner (`supabase_auth_admin`) or grant option; `postgres` (not owner) likely **cannot re-grant** — unverified/likely blocked. So a dedicated least-priv owner is not viable now.
2. **Official vs theoretical.** Supabase **documents** `postgres`-owned SECURITY DEFINER functions accessing `auth` (trigger/user-management pattern). A dedicated non-login role owning an `auth.users`-reading function is **theoretical PostgreSQL**, not documented for `auth.users`.
3. **RLS/FORCE/no-policies.** Owner/BYPASSRLS roles bypass; others get nothing. Hence the function owner **must** be BYPASSRLS (`postgres`, documented; or `service_role`).
4. **`postgres` owner acceptability.** Broad role, but the **function body is the boundary**: no args, `auth.uid()` only, boolean only, pinned `search_path=''`, schema-qualified. Acceptable and documented; not strict least privilege.
5. **Restricted schema.** Create `internal` (not API-exposed by PostgREST); function there; `REVOKE EXECUTE ... FROM public, anon`; `GRANT EXECUTE ... TO authenticated` (RLS policies run as the querying role).
6. **Predicate.** `select coalesce((select email_confirmed_at is not null and is_anonymous = false from auth.users where id = auth.uid()), false)` — boolean, no PII, no id arg.
7. **Fail-closed.** missing user ⇒ false; anon ⇒ false; unverified ⇒ false.
8. **Lifecycle.** email change / anon linking semantics unverified; B′ reads live `auth.users` so it auto-reflects (no trigger/backfill).
9. **Fallback.** B (profiles + AFTER trigger on `auth.users`, `postgres` owner, backfill) remains viable if direct `auth.users` read is disallowed; more complex.

## Unknowns/risks
Email-change reset semantics; anon-linking; whether `postgres` can create `internal`/function (CREATEDB/CREATEROLE yes); PostgREST schema exposure config; performance (negligible at SmartHatch scale).

## Go/No-Go
**GO** for B′ (postgres owner, `internal` schema, fail-closed, auth.uid-only, boolean). **NO-GO** for dedicated non-BYPASSRLS owner. Implementation requires separate approval.

**Confirmation:** No files, Git state, databases, or credentials were changed during this assessment.

---

# SEC-06C — Corrections (READ-ONLY)

## 1. ACL interpretation (corrected)
`auth.users` ACL `postgres=ar*wdDxtm/supabase_auth_admin`: `r*` = **SELECT WITH GRANT OPTION**. So `postgres` **can re-grant SELECT** on `auth.users` to another role. Prior "no grant option confirmed" is **withdrawn**. Distinctions:
- **Table/column privilege** = `r*` (SELECT + grant option) — a GRANT can convey SELECT.
- **RLS row visibility** = `auth.users` RLS **on**, FORCE **off**, **no policies** ⇒ non-owner/non-BYPASSRLS roles see **zero rows** regardless of SELECT.
- **BYPASSRLS** = `postgres`/`service_role` bypass RLS.
**Granting SELECT alone does NOT overcome RLS** — a dedicated non-BYPASSRLS owner would still read zero rows.

## 2. Dedicated-owner (narrowed)
The inspected non-BYPASSRLS role (`supabase_privileged_role`) cannot read the rows — that is the only established fact. A **dedicated BYPASSRLS owner is technically possible** (`postgres` has CREATEROLE + SELECT grant option to convey access). New risks: a dedicated BYPASSRLS role is a **broad, high-value credential** (reads all RLS-protected tables); leakage/over-grant is a serious risk; it is **not documented** Supabase practice for `auth.users`. Not created/configured.

## 3. `internal` schema (corrected to UNVERIFIED)
Absence of `internal` in the DB does **not** establish PostgREST exposed-schema config. **UNVERIFIED.** Required read-only check: Dashboard → Project Settings → API → **Exposed Schemas** (and `db-schemas` config) to confirm `internal` can be excluded. Do not assume.

## 4. Auth lifecycle (documented vs app-test)
- **Documented:** `email_confirmed_at` null ⇒ unconfirmed; unverified cannot sign in by default; deleting a user cascades sessions but JWT valid till `exp`.
- **Requires application test (security-relevant, not non-blocking):** email-change → `email_confirmed_at` reset/reconfirmation; anonymous→permanent linking (`linkIdentity`/`updateUser`) effects on `is_anonymous`; behavior when `auth.users` row is missing mid-session. These remain **open** until tested; not labeled non-blocking.

## 5. Recommendation (separate statuses)
- **PostgreSQL technical feasibility:** FEASIBLE.
- **Supabase platform support:** PARTIAL — `postgres`-owned SECURITY DEFINER documented; dedicated-role owner not documented.
- **Least-privilege acceptability:** NOT satisfied (`postgres` broad; dedicated BYPASSRLS also broad).
- **API exposure verification:** UNVERIFIED.
- **Implementation approval:** NOT GRANTED.
A technical GO is **not** approval to implement.

## 6. File-change reporting (corrected)
- **Planning-document change:** `.kilo/plans/1796092666651-g1-getlatestreading-audit.md` — **modified (appended)** across these planning tasks.
- **Project source/configuration changes:** **None.**

**Confirmation:** No project source, SQL, migration, configuration, Auth, database, credential, or Git state was changed; only the planning document was appended.

---

# SEC-06C — Correction 2: Dedicated BYPASSRLS Role (READ-ONLY)

## 1. BYPASSRLS explanation (corrected)
`BYPASSRLS` bypasses **row-level security only**; it does **not** grant table privileges. A role granted SELECT **only** on `auth.users` gains **no** automatic access to other tables. It could bypass RLS on any *additional* table for which it is *later* granted privileges. (Prior "reads all RLS-protected tables" is corrected.)

## 2. Dedicated-role technical feasibility (reassessed)
Observed `postgres` attributes: `CREATEROLE=true`, `BYPASSRLS=true`, SELECT WITH GRANT OPTION on `auth.users`, plus `auth` schema access and column-level SELECT. PostgreSQL docs: a role with `BYPASSRLS` (or superuser) may specify `BYPASSRLS` when creating another role. ⇒ **Technically possible** design:
- `NOLOGIN`, `NOSUPERUSER`, `BYPASSRLS` dedicated role.
- SELECT granted **only** on the required `auth.users` columns.
- Owns a narrowly scoped `SECURITY DEFINER` predicate, **if** PostgreSQL and Supabase permit the ownership/execution arrangement.
This is **not** claimed as Supabase-supported; managed compatibility/supportability/operational impact remain **UNVERIFIED** absent authoritative evidence.
**Version (read-only evidence only):** `MAINTAIN` ACL flag ⇒ PostgreSQL **15+** (`supabase/drafts/ROUND-33...md:67`); exact major **UNVERIFIED** (no SQL executed; `psql 17` references are client tooling, not server version).

## 3. Function-owner comparison (no choice made)
- **A. `postgres`-owned SECURITY DEFINER:** technically feasible; broad existing privileges; requires strict function-body scope, fixed `search_path`, restricted EXECUTE grants, careful review.
- **B. Dedicated BYPASSRLS owner role:** technically possible under observed role attributes, subject to actual project version and managed-platform constraints; potentially narrower table privileges than `postgres`; still holds powerful `BYPASSRLS`; must be evaluated for Supabase supportability and safe function ownership.
Neither design is chosen; no implementation recommended.

## 4. Unresolved (explicitly preserved, not non-blocking)
- Whether `internal` is excluded from the project's exposed API schemas.
- Whether Supabase supports the dedicated-role ownership arrangement in these projects.
- Email-change verification/reset behavior.
- Anonymous-to-permanent linking and `is_anonymous` behavior.
- Missing Auth row / changed verification state during an existing session.

## 5. Statuses
1. PostgreSQL technical feasibility: **FEASIBLE** (both A and B possible in principle).
2. Supabase managed-platform compatibility: **UNVERIFIED** (esp. B).
3. Least-privilege comparison: B potentially narrower table privileges but retains BYPASSRLS; A broad owner. **No winner declared.**
4. API exposure: **UNVERIFIED.**
5. Auth lifecycle behavior: **UNVERIFIED / requires application tests.**
6. Implementation authorization: **NOT GRANTED.**

## 6. Change & evidence reporting
- Edited: `.kilo/plans/1796092666651-g1-getlatestreading-audit.md` (appended this Correction-2 section only).
- Other files changed: **None.** Master checklist and security tracker **not** modified.
- Tests/SQL/analyzers run: **None** (read-only; only `git status` and file reads/grep).
- Pre-existing staged/unstaged/untracked Git work: **preserved.**

**Confirmation:** Read-only correction only; no source, SQL, migration, DB, Auth, config, or Git state changed; implementation remains NOT AUTHORIZED.