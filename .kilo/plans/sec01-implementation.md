# SEC-01 — Implementation Plan: Verified-Account Authentication Wiring

**Mode:** Plan — implementation-ready  
**Issue:** #48 — SEC-01 RLS hardening  
**Issue:** #56 — SEC-01 architecture and authorization design  
**Plan file:** `.kilo\plans\sec01-implementation.md`

---

## Completed Changes (applied, source-reviewed only)

| File | Change |
|---|---|
| `lib/app.dart` | `AuthGate` wired as root widget; `SmartHatchApp` accepts optional `authenticator`; `_FallbackAuthenticator` added |
| `lib/main.dart` | `signInAnonymously()` removed; `AccountAuthService` wired; `_nullAuthenticator` for missing config |
| `supabase/migrations/20261130120000_sec01_user_id_column.sql` | New file — adds nullable `user_id uuid` to `public.incubator_sessions` |

### Not changed (reviewed, correct as-is)
- `lib/services/account_auth_service.dart` — blocks anonymous via `user.isAnonymous` (line 90), unverified via `emailConfirmedAt` check (lines 96-98)
- `lib/screens/startup/auth_gate.dart` — gates on `AccountAuthStatus.signedIn`
- `lib/services/supabase_service.dart` — `completeSession()` and `updateActiveSettings()` already row-filtered

### Code quality issue (cleanup, not blocking)

`main.dart` defines `_nullAuthenticator` and `app.dart` defines `_FallbackAuthenticator` — both are essentially identical fallback classes that always return `signedOut`. Consider consolidating into a single shared class when refactoring.

---

## Critical Design Decisions

### D1: Anonymous user DB identity — UNRESOLVED

Supabase anonymous sign-in behavior needs verification before applying DB policies:

| Claim | Status | Action |
|---|---|---|
| Anonymous users have non-null `auth.uid()` | UNVERIFIED | Check Supabase docs / target version |
| Anonymous users use `authenticated` DB role | UNVERIFIED | Check Supabase docs / target version |
| JWT contains `is_anonymous = true` | UNVERIFIED | Check Supabase docs / target version |
| `auth.jwt()` is available in RLS context | UNVERIFIED | Verify before applying DB policy |

**If anonymous users have null `auth.uid()` and `anon` role:** `auth.uid() IS NOT NULL` alone blocks them at DB level — simpler condition.

**If anonymous users have non-null `auth.uid()` and `authenticated` role:** `auth.uid() IS NOT NULL` does NOT block them — must also check `auth.jwt() ->> 'is_anonymous' = 'false'`.

### D2: Email confirmation is NOT available in Supabase JWT

`email_confirmed_at` is stored in `auth.users` table, not in JWT claims. RLS policies cannot check email confirmation directly. The app-level `AccountAuthService.status` is the enforcement point for verified vs unverified users.

### D3: `user_id` column is nullable, backfill deferred

`ADD COLUMN user_id uuid` without NOT NULL — existing rows get NULL. Ownership assignment is a separate step.

### D4: Sequencing — removing anonymous sign-in creates a chicken-and-egg problem

After removing `signInAnonymously()`:
- No users can access protected content until someone registers
- Registration requires hosted email confirmation to be configured first
- Until a verified user exists, `auth.uid() IS NOT NULL` policies block everyone
- **Hosted email confirmation must be verified on scratch target before production** (referenced in `account_auth_service.dart:65`)

---

## Open Questions (blocking — resolve before Task 4)

| Question | Status | Recommended Answer |
|---|---|---|
| Does `auth.jwt()` work in Supabase RLS for `is_anonymous` claim? | **BLOCKING** | Verify against target Supabase version before applying any DB policy |
| Does TEST's `incubator_sessions` already have `user_id`? | **BLOCKING for TEST** | Run pre-check query against TEST before applying migration |
| How are existing sessions assigned to owners? | Deferred | Single incubator / single active batch — likely one owner or NULL |
| Is hosted email verification configured on scratch target? | **BLOCKING** | Verify before removing anonymous sign-in in production |

---

## Ordered Task List

### Task 1: Fix `test/widget_test.dart` regression (no DB change)

**File:** `test/widget_test.dart:8`

**Problem:** `const SmartHatchApp()` gets `_FallbackAuthenticator` (always `signedOut`), so `AuthGate` shows `AccountAccessScreen` instead of `LandingPage`. Test expects landing page text — **will fail**.

**Fix:** Pass a mock `AccountAuthenticator` returning `signedIn` to `SmartHatchApp`, OR update test to verify `AuthGate` blocks landing page when signed out.

### Task 2: Verify anonymous user DB identity and `auth.jwt()` availability

**Action:** Check Supabase documentation / target version for:
- Whether anonymous users have null or non-null `auth.uid()`
- Whether anonymous users use `anon` or `authenticated` DB role
- Whether `auth.jwt()` is available in RLS context

**Blocking:** Do not proceed to Task 4 until D1 is resolved.

### Task 3: Apply `user_id` column migration to MAIN/TEST

**File:** `supabase/migrations/20261130120000_sec01_user_id_column.sql`

**Pre-check:** `SELECT column_name FROM information_schema.columns WHERE table_name='incubator_sessions' AND column_name='user_id'` — must return empty on both MAIN and TEST.

**Action:** Run pre-checks, then apply migration. Database authorization required.

### Task 4: Tighten UPDATE policies with verified-user condition

**Tables:** `active_settings` and `incubator_sessions`

**Condition depends on D1 resolution:**
- If anonymous `auth.uid()` is NULL: `auth.uid() IS NOT NULL`
- If anonymous `auth.uid()` is non-null: `auth.uid() IS NOT NULL AND (auth.jwt() ->> 'is_anonymous') IS DISTINCT FROM 'true'`

**Risk:** Applying before app wiring is complete breaks all current anonymous users. **Do this only after Task 1 and after verifying the app works with verified users in TEST.**

**G5 migration note:** MAIN already has G5 applied manually — do not reapply. TEST must NOT receive G5 (owner-specific policies preserved).

### Task 5: Verify hosted email confirmation on scratch target

**Action:** Confirm hosted email confirmation is configured and working before production deployment. Referenced in `account_auth_service.dart:65`.

### Task 6: Add `user_id` ownership backfill / NOT NULL enforcement

**After** column exists and ownership is assigned. **Deferred** — separate migration.

### Task 7: Coordinate with SEC-05

**Trusted hardware identity** for `sensor_readings` ingestion — separate from user authentication.

---

## Validation Steps

1. `flutter analyze` passes on `lib/app.dart`, `lib/main.dart` (not run — Flutter/Dart not available in this environment)
2. `test/widget_test.dart` passes (updated for AuthGate)
3. Pre-check queries return expected results on MAIN and TEST
4. Post-check queries confirm `user_id` column exists on both
5. Anonymous user DB identity confirmed (D1 resolved)
6. `auth.jwt()` verified available in target Supabase version (if needed)

---

## Rollback Path

- **App changes:** Revert `lib/app.dart` and `lib/main.dart` (restore `signInAnonymously()`, remove AuthGate wrapping)
- **Migration:** `ALTER TABLE public.incubator_sessions DROP COLUMN user_id` — data written to `user_id` after applying will be lost
- **DB policies:** Revert to permissive policies if verified-user condition breaks app flow

---
