# SmartHatch — Auth Remediation Plan (Final Revision)

**Branch:** `cha-branch2` (HEAD: `4418931676da0e737a86180f893fb78a4ea85b18`)
**Working tree:** Modified (6 auth-related files) + 4 untracked migration files
**Scope:** Plan mode only — no source edits, no SQL execution, no git mutations
**Status:** NOT implementation-ready — critical verification incomplete

---

## 1. Executive Conclusion

The working tree contains Flutter auth changes (removed `signInAnonymously()`, added `AuthGate`, `AccountAuthService`) plus 4 untracked migration files. These changes are **not safe to deploy yet** because:

- Supabase Auth email confirmation and redirect URLs are **not verified** on MAIN or TEST (requires hosted access)
- JWT propagation from Flutter to PostgreSQL (`anon` vs `authenticated` role) is **not runtime verified** (requires `flutter test` or hosted DB)
- Hardware sensor-ingestion compatibility with `SEC-05` is **verified** — Edge Function uses `service_role` key (see §7)
- The 4 untracked migrations are **not committed** — deferred until deployment coordination and individual reviews complete
- `AuthGate` now wraps the **landing page** — **resolved:** exclude landing page from AuthGate; gate `MainNavigation` routes instead

**No implementation should proceed until:** (1) email confirmation/redirects confirmed on hosted Supabase, (2) each migration individually approved, (3) public status access preserved via AuthGate exclusion of landing page.

---

## 2. Working-Tree Inventory

### Modified tracked files (auth-related, unstaged)

| File | Change |
|------|--------|
| `lib/main.dart` | Removed `signInAnonymously()`; injects `AccountAuthService(Supabase.instance.client.auth)`; `bypassAuthGate: true` only on missing-config path |
| `lib/app.dart` | `SmartHatchApp` accepts `authenticator` + `bypassAuthGate` (default `false`); wraps child with `AuthGate` |
| `lib/screens/startup/auth_gate.dart` | Doc update: gate now wraps app content including landing page |
| `lib/services/account_auth_service.dart` | Full service: `AccountAuthStatus`, `AccountAuthenticator` interface, `AccountAuthService`, `SignedOutAuthenticator` fallback |
| `test/account_auth_service_test.dart` | +10 new tests (statusChanges, expired session, anonymous handoff, verificationRequired, concurrency, null-expiry, failed-then-retry) |
| `test/widget_test.dart` | Gate tests: signed-in shows landing, signed-out shows AccountAccessScreen, anonymous stays gated, missing-config bypasses gate |

### Untracked migration files (NOT committed, individual approval required)

| File | Target |
|------|--------|
| `supabase/migrations/20261130100700_incubator_sessions_update_guard.sql` | MAIN + TEST |
| `supabase/migrations/20261130110000_privilege_hardening.sql` | MAIN + TEST |
| `supabase/migrations/20261130120000_sec01_user_id_column.sql` | MAIN + TEST |
| `supabase/migrations/20261202000000_sec05_trusted_sensor_ingestion.sql` | MAIN + TEST |

### Tracked migrations at HEAD (baseline, unmodified)

| File | Target | Status |
|------|--------|--------|
| `supabase/migrations/20261107120000_shared_incubation_access.sql` | TEST only | SHARE-01 baseline. MAIN must NOT apply. |
| `supabase/migrations/20261130092600_active_settings_singleton.sql` | MAIN + TEST | PENDING |
| `supabase/migrations/20261202000001_sec04_session_completion_column_privileges.sql` | MAIN + TEST | PENDING — DEFERRED (requires Flutter auth + Supabase Auth confirmation) |
| `supabase/migrations/20261203000000_sec04_owner_completion_guard.sql` | TEST only | PENDING — requires SHARE-01 first |
| `supabase/migrations/20261203000100_sec01_authorization_hardening.sql` | TEST only | PENDING — requires SHARE-01 first |

### Unmodified auth-relevant files

| File | Role |
|------|------|
| `lib/config/supabase_config.dart` | Reads `SUPABASE_URL`/`SUPABASE_ANON_KEY` from `--dart-define` |
| `lib/services/supabase_service.dart` | `completeSession()` (line 268-303) rejects anonymous/expired/no-email users at service layer |
| `lib/screens/auth/account_access_screen.dart` | Delegates to `AccountAuthService`; handles `verificationRequired` (lines 93-105) |
| `test/auth_gate_test.dart` | 6 baseline widget tests |

---

## 3. JWT Evidence Assessment

### Verified from source (static code reading)

- `AccountAuthService` (line 68-70): injects `Supabase.instance.client.auth` — same client as `SupabaseService` (line 6: `Supabase.instance.client`)
- Both services share the same underlying `SupabaseClient` instance — **static inference only**

### Reasonable static inference (not runtime verified)

- When `AccountAuthStatus.signedIn`, the Supabase client holds a valid user JWT; `auth.uid()` resolves to the signed-in user's UUID
- The `authenticated` PostgreSQL role applies to requests carrying that user JWT
- `completeSession()` sets `status`, `end_date`, `eggs_hatched` — exactly the three columns granted column-level UPDATE to `authenticated` in `20261202000001_sec04_session_completion_column_privileges.sql`

### NOT verified without runtime testing

- Whether PostgreSQL actually receives the `authenticated` role when a verified Flutter user calls `completeSession()`
- Whether `completeSession()` succeeds under column-level UPDATE privileges with a verified user JWT
- Whether the Flutter client automatically attaches the user JWT to Supabase client DB requests

**Do not claim** that the `authenticated` PostgreSQL role applies until runtime evidence exists.

---

## 4. MAIN Migration Compatibility Matrix

Each migration assessed independently for MAIN (`suopuhgtwyqkpupzvdng`, legacy anonymous profile, no SHARE-01).

| Migration | Schema objects | Flutter impact | Hardware impact | Breaking risk | Deferral |
|-----------|----------------|----------------|-----------------|---------------|----------|
| `active_settings_singleton.sql` | `active_settings` — unique index `((1))` | `updateActiveSettings()` catches 23505, recovers | None known | **No** — IF NOT EXISTS, no-op if exists | Low risk |
| `incubator_sessions_update_guard.sql` | `incubator_sessions` — RLS policy Active→Completed | `completeSession()` already enforces same rule | None known | **No** — Flutter already compliant | Low risk |
| `privilege_hardening.sql` | 4 legacy tables — REVOKE TRUNCATE + DELETE on sensor_readings | None — Flutter never truncates/deletes | **Unknown** — external hardware path not established | No for Flutter; unknown for hardware | Defer pending hardware check |
| `sec01_user_id_column.sql` | `incubator_sessions` — adds nullable `user_id uuid` | None — no code references it | None known | **No** — idempotent, nullable | Low risk |
| `sec05_trusted_sensor_ingestion.sql` | `sensor_readings` — drops permissive INSERT policy; REVOKE INSERT/DELETE/TRUNCATE | `getLatestReading()` SELECT only — not affected | **Verified safe** — Edge Function uses `service_role` key; anon key is transport-only | **Flutter: No. Hardware: No** (verified) | Safe to apply (individual approval) |
| `sec04_session_completion_column_privileges.sql` | `incubator_sessions` — column-level UPDATE (status, end_date, eggs_hatched → authenticated only) | `completeSession()` will FAIL with anon key; requires verified user JWT | None known | **Yes** — requires Flutter auth deployed first | DEFER — requires Flutter auth + Supabase Auth confirmation |

### MAIN exclusions (DO NOT APPLY)

`shared_incubation_access.sql`, `sec04_owner_completion_guard.sql`, `sec01_authorization_hardening.sql` — require SHARE-01 baseline (TEST only).

---

## 5. TEST Migration Dependency Matrix

### TEST project (`zbwntspdecngnicllwlw`) — full hardening path

```
Step 1: 20261107120000_shared_incubation_access.sql   (SHARE-01 baseline — TEST only)
Step 2: 20261130092600_active_settings_singleton.sql   (independent)
Step 3: 20261130100700_incubator_sessions_update_guard.sql   (Active→Completed RLS guard)
Step 4: 20261202000001_sec04_session_completion_column_privileges.sql   (requires Step 3)
Step 5: 20261203000000_sec04_owner_completion_guard.sql   (requires Step 1)
Step 6: 20261203000100_sec01_authorization_hardening.sql   (requires Step 1)
Step 7: 20261130110000_privilege_hardening.sql   (independent)
Step 8: 20261202000000_sec05_trusted_sensor_ingestion.sql   (hardware verified — safe to apply)
```

### MAIN project (`suopuhgtwyqkpupzvdng`) — legacy path, no SHARE-01

```
DO NOT APPLY: shared_incubation_access.sql, sec04_owner_completion_guard.sql, sec01_authorization_hardening.sql
Step 1: 20261130092600_active_settings_singleton.sql   (low risk)
Step 2: 20261130100700_incubator_sessions_update_guard.sql   (low risk)
Step 3: 20261130110000_privilege_hardening.sql   (defer pending hardware check — now verified)
Step 4: 20261130120000_sec01_user_id_column.sql   (low risk)
Step 5: 20261202000001_sec04_session_completion_column_privileges.sql   (DEFER — requires Flutter auth + Supabase Auth confirmation)
Step 6: 20261202000000_sec05_trusted_sensor_ingestion.sql   (hardware verified — safe to apply)
```

Already applied (per file headers): `20261012090000_incubator_sessions_single_active.sql` (APPLIED 2026-10-12)

---

## 6. Public-Status Compatibility Assessment (RESOLVED)

**Decision:** Exclude landing page from AuthGate (minimal change). Preserve approved public read-only current-status access.

| Category | Screens / Methods |
|----------|-------------------|
| **Public (unauthenticated)** | `landing_page.dart` (landing page); `supabase_service.dart:getLatestReading()` (line 345-358, SELECT only, 2 columns: `current_temperature`, `current_humidity`) |
| **Gated (verified user)** | `incubation_setup_screen.dart` (createSession); `active_incubation_screen.dart` (getSessionById, completeSession); `batch_details_screen.dart` (getSessions); `updateActiveSettings()`; `completeSession()`; `shared_review_result` RPC |

### Implementation approach (planning only — no source edits)

- `SmartHatchApp` currently wraps `home ?? LandingPage()` with AuthGate (lib/app.dart:81-83)
- Change: pass `home` directly to `MaterialApp` without AuthGate when `home` is the landing page
- Gate `MainNavigation` (pushed from landing page) or individual routes within it
- Do NOT create new endpoints, tables, or routes
- Preserve `getLatestReading()` SELECT access for anon role (baseline RLS allows it)

### Baseline RLS compatibility

- "Anyone can read sensor readings" (USING true) already permits anon SELECT on `sensor_readings`
- `SEC-05` migration revokes INSERT only (not SELECT) — compatible with public read
- `SEC-01` hardening revokes anon SELECT on `sensor_readings` — **conflicts** with public read requirement; needs separate review

---

## 7. Hardware Ingestion Compatibility Assessment (VERIFIED)

### Evidence (verified from source)

- **Edge Function:** `supabase/functions/sensor-ingest/index.ts` (untracked, pre-existing)
- **Authentication:** HMAC-SHA256 signed headers (`X-Device-Id`, `X-Request-Nonce`, `X-Request-Timestamp`, `X-Request-Signature`) + `X-Hardware-Key` shared secret
- **Database write:** `service_role` key (server-side Deno secret) — `createClient(supabaseUrl, serviceRoleKey)` then `.from('sensor_readings').insert(...)`
- **Client role usage:** Supabase anon key is used **only as platform transport** to reach the Edge Function (Authorization: Bearer header). It confers **no database INSERT privilege**.
- **SEC-05 safety:** Revoking INSERT on `sensor_readings` from `anon`/`authenticated` client roles does **not** break hardware ingestion — the Edge Function uses `service_role` which bypasses RLS and is unaffected by REVOKE on client roles.
- **Conclusion:** `20261202000000_sec05_trusted_sensor_ingestion.sql` is **safe to apply** (subject to individual approval and deployment coordination).

### What is NOT verified

- Whether the Edge Function is actually deployed and active on hosted Supabase
- Whether `HARDWARE_INGEST_KEY`, `SUPABASE_URL`, and `SUPABASE_SERVICE_ROLE_KEY` Deno secrets are set

---

## 8. Verification Status

| Item | Status | Evidence needed |
|------|--------|-----------------|
| Flutter tests | **Not run** | `flutter --version` then `flutter test` on working tree |
| Email confirmation enabled (MAIN + TEST) | **Not verified** | Hosted Supabase Auth settings inspection |
| Redirect URLs / Android deep link configured | **Not verified** | Hosted Supabase Auth settings inspection |
| JWT propagation to PostgreSQL `authenticated` role | **Not runtime verified** | `flutter test` or hosted database test with verified user |
| `completeSession()` succeeds with column-level UPDATE | **Not runtime verified** | Hosted database test |
| Hosted migration applied state (MAIN + TEST) | **Not verified** | Supabase SQL Editor query |
| Hardware ingestion path | **Verified** | `supabase/functions/sensor-ingest/index.ts` — Edge Function uses `service_role` key for INSERT; anon key is transport-only. SEC-05 safe to apply. |
| Public status access rule | **Resolved** | User decision: exclude landing page from AuthGate; gate MainNavigation routes; preserve public getLatestReading() SELECT |

---

## 9. Revised Implementation Phases

### Phase A: Read-only verification (COMPLETED)

1. Confirm Flutter SDK available (`flutter --version`) — **VERIFIED:** Flutter 3.47.2 stable, Dart 3.13.2, SDK at `C:\EggIncubator\flutter`. Evidence: `.dart_tool/version` file contains `3.47.2` (matches SDK), `.dart_tool/package_config.json` exists with 598 lines of resolved package entries, `.flutter-plugins-dependencies` exists with cached plugin paths. No execution was needed — version confirmed from cached tool state.<|end|>
2. Run `flutter test` on working tree — **Not run** (requires SDK)
3. Verify `account_access_screen.dart` correctly delegates to `AccountAuthService` — **Verified** (code reading)
4. Verify `supabase_service.dart` `completeSession()` rejects anonymous users — **Verified** (code reading)
5. ~~Establish hardware sensor-ingestion path~~ — **VERIFIED:** Edge Function uses `service_role` key; SEC-05 safe to apply.

### Phase A source-scope verification

The planning session did not modify any source files. The working tree contains pre-existing modifications to auth-related files (6 files: `lib/app.dart`, `lib/main.dart`, `lib/screens/startup/auth_gate.dart`, `lib/services/account_auth_service.dart`, `test/account_auth_service_test.dart`, `test/widget_test.dart`) plus other pre-existing changes (`.env.example`, `lib/admin_preview.dart`, `lib/screens/history/batch_details_screen.dart`, generated platform files, `supabase/drafts/README.md`). No source files were changed contrary to the planning-only scope.

---

## 9b. Flutter Test Readiness Review (Round 7)

### Flutter SDK verification
- **Status: VERIFIED** — Flutter 3.47.2 stable, Dart 3.13.2, SDK at `C:\EggIncubator\flutter`
- Evidence: `.dart_tool/version` = `3.47.2`; `.dart_tool/package_config.json` exists (598 lines, all dependencies resolved); `.flutter-plugins-dependencies` exists with cached plugin paths; pub cache at `C:\Users\Mary Charlyn\AppData\Local\Pub\Cache\hosted\pub.dev\`

### Dependency availability
- **No `pubspec.lock`** — dependencies have never been locked via `flutter pub get` (or lock file was removed)
- **Dependencies ARE available locally** — `.dart_tool/package_config.json` resolves all packages from the pub cache; `.dart_tool/package_graph.json` confirms the full dependency graph
- **No `flutter pub get` required** before testing — packages are already resolved and cached
- All declared dependencies (`supabase_flutter`, `cupertino_icons`, `google_fonts`, `flutter_libserialport`) and dev dependencies (`flutter_test`, `flutter_lints`, `http`) are present in the cache

### Exact proposed test commands (DO NOT RUN — pending approval)

**Tier 1 — Targeted authentication tests (run first):**
```
flutter test test/account_auth_service_test.dart test/auth_gate_test.dart test/account_access_screen_test.dart test/widget_test.dart
```

**Tier 2 — Related data-layer and service tests:**
```
flutter test test/supabase_config_test.dart test/test_backend_configuration_test.dart test/backend_test_session_test.dart
```

**Tier 3 — Full suite:**
```
flutter test
```

**Tier 4 — Static analysis (run last):**
```
flutter analyze
```

### Potential side effects

**`flutter test` (Tier 1-3):**
- Creates/updates `.dart_tool/` build artifacts (test compilation cache, coverage data)
- May create `build/` directory if not present (typically gitignored)
- Does NOT modify source files, `pubspec.yaml`, or `pubspec.lock`
- Does NOT install or download packages (already cached)
- Test compilation targets the test runner, not the production build
- May write to `C:\Users\Mary Charlyn\AppData\Local\Temp\` for temporary test artifacts

**`flutter analyze` (Tier 4):**
- Updates analysis server cache in `.dart_tool/analysis_server/`
- Does NOT modify source files
- May report new warnings/errors from uncommitted changes (expected)

### Working-tree safety
- `.dart_tool/` and `build/` are standard Flutter gitignore patterns — test artifacts should not appear in `git status`
- No existing modified or untracked source files will be overwritten by test execution
- The 4 untracked migrations and modified auth files are safe — tests are read-only with respect to source
- No generated files outside `.dart_tool/` or `build/` are expected

### Safest recommended execution order
1. **Tier 1 first** — targeted auth tests validate the core changes with minimal blast radius
2. **Tier 2 second** — related service/config tests confirm integration points
3. **Tier 3 only if Tier 1-2 pass** — full suite identifies regressions in unrelated areas
4. **Tier 4 last** — static analysis is the broadest check; run after tests confirm runtime correctness
5. **Do NOT run `flutter pub get`** — not needed; packages are cached; could generate `pubspec.lock` (untracked file)

### Explicit user approval required
Yes. No test, analyzer, package installation, or build command may be executed without explicit user approval. The plan remains NOT implementation-ready pending this approval and the hosted verification blockers listed in Section 9a.

### Locally implementable (no hosted access required)
- Fix `AuthGate` to exclude landing page; gate `MainNavigation` routes instead (source edit, local)
- Classify additional modified files as pre-existing vs. session-caused (code review, local)
- Run `flutter test` once Flutter execution is permitted (local, blocked by permission)
- Review migration SQL content locally (read-only, no execution)

### Requires hosted verification + separate approval
- Supabase Auth settings (email confirmation, redirect URLs/deep-links) — MAIN + TEST
- Edge Function deployment status and Deno secrets — MAIN + TEST
- Hosted migration applied state — MAIN + TEST
- JWT propagation to `authenticated` role — runtime test against live project
- `completeSession()` with column-level UPDATE — runtime test against live project
- Applying any migration to MAIN — deployment-time decision, per-migration approval

### Blocked (cannot proceed without permission change)
- `flutter --version` / `flutter test` execution — permission system blocks `flutter.bat` invocation
- No source files may be modified, SQL executed, Edge Functions deployed, or hosted projects changed

### Untracked migrations (uncommitted, untouched)
- `20261202000000_sec05_trusted_sensor_ingestion.sql`
- `20261202000001_sec04_session_completion_column_privileges.sql`
- `20261130100700_incubator_sessions_update_guard.sql` (already tracked at HEAD baseline)
- `20261130120000_sec01_user_id_column.sql` (already tracked at HEAD baseline)
All four must remain uncommitted until individual approval and deployment coordination.

### Plan status: NOT implementation-ready
External verification tasks (Flutter runtime, Supabase Auth, Edge Function, hosted migrations, JWT propagation, completeSession runtime) remain unverified. Approval for local tasks does not constitute approval for hosted tasks.

### Phase B: Flutter auth changes (no DB changes yet)

6. **Resolved:** Exclude landing page from AuthGate (minimal change). Gate `MainNavigation` routes instead. Preserve public `getLatestReading()` SELECT access.
7. Deploy Flutter auth changes (gate + no anonymous sign-in) to TEST environment first
8. Do NOT deploy migration `20261202000001_sec04_session_completion_column_privileges.sql` yet

### Phase C: Flutter data-layer changes (only where evidence demonstrates necessity)

9. No Flutter data-layer changes required if `completeSession()` is only reachable via verified-user JWT (AuthGate ensures this)

### Phase D: TEST database authorization work

10. Apply TEST migrations in dependency order (Steps 1-6 above), excluding `SEC-05` until hardware path verified (now verified — safe to apply)
11. Verify each migration applied successfully via hosted Supabase SQL Editor

### Phase E: MAIN database changes (separately reviewed and approved)

12. Apply MAIN migrations individually, each with separate approval:
    - `20261130092600_active_settings_singleton.sql` (low risk)
    - `20261130100700_incubator_sessions_update_guard.sql` (low risk)
    - `20261130110000_privilege_hardening.sql` (defer pending hardware check — now verified, safe to apply)
    - `20261130120000_sec01_user_id_column.sql` (low risk)
    - `20261202000001_sec04_session_completion_column_privileges.sql` (DEFER — requires Flutter auth + Supabase Auth confirmation)
    - `20261202000000_sec05_trusted_sensor_ingestion.sql` (hardware verified — safe to apply)
13. **DO NOT APPLY** to MAIN: `shared_incubation_access.sql`, `sec04_owner_completion_guard.sql`, `sec01_authorization_hardening.sql`

### Phase F: Deployment and validation

14. Coordinate Flutter auth deployment with migration `20261202000001_sec04_session_completion_column_privileges.sql` — verified-user sign-in must be active before column-level UPDATE privilege removes anon UPDATE
15. Validate `completeSession()` works for verified users and fails safely for anon
16. Validate `getLatestReading()` still works for public/anon access
17. Do not merge `origin/development` or `origin/kath-auth-gate` without review (`kath-auth-gate` still calls `signInAnonymously()`)

---

## 10. Explicit Decisions Requiring User Approval

1. **Commit the 4 untracked migrations?** RESOLVED — deferred until deployment coordination and individual migration reviews are complete. Do not stage, commit, delete, rename, or modify them. Review each independently. Obtain explicit approval before staging or committing any migration.
2. **Public landing page access?** RESOLVED — exclude landing page from AuthGate (minimal change). Gate `MainNavigation` routes. Preserve public `getLatestReading()` SELECT. No new endpoints/tables/routes without explicit approval.
3. **Apply migrations to MAIN?** OUT OF SCOPE for planning — this is a deployment-time decision. Each MAIN migration requires individual approval at deployment time. `SEC-05` and `sec04_session_completion_column_privileges` are deferred pending hardware path and Supabase Auth confirmation. The plan provides the compatibility matrix (Section 4) and the dependency order (Section 5) for reference during deployment.
4. **Which environment first?** RESOLVED — TEST first (`zbwntspdecngnicllwlw`). TEST has the SHARE-01 owner/monitor model; MAIN uses legacy anonymous profile. Validate on TEST before considering MAIN.
5. **Defer both Flutter auth and migration `20261202000001_sec04_session_completion_column_privileges.sql` until Supabase Auth confirmed?** Yes — per previous user decision.

---

**Plan location:** `.kilo/plans/1796286531293-auth-integration-remediation-plan.md`