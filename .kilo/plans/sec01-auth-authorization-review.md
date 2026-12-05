# SEC-01 — Authentication Authorization Review and Implementation Plan

**Mode:** Plan — read-only design verification
**Issue:** #48 — SEC-01 RLS hardening
**Issue:** #56 — SEC-01 architecture and authorization design
**Plan file:** `.kilo/plans/sec01-auth-authorization-review.md`

---

## 1. Current Authentication Flow (verified from source)

### App startup (`lib/main.dart:13-41`)

1. `WidgetsFlutterBinding.ensureInitialized()` — Flutter init.
2. `SupabaseConfig.fromEnvironment()` — loads URL and anon key from environment.
3. If config missing → `MissingConfigScreen` (app does not start).
4. `Supabase.initialize(url, publishableKey)` — initializes Supabase client.
5. **Anonymous sign-in by default**: `Supabase.instance.client.auth.currentSession` is checked; if `null`, `signInAnonymously()` is called at **line 37**.
6. `runApp(const SmartHatchApp())` — opens `LandingPage()` at `lib/app.dart:64`.

**Verified fact:** The application signs in anonymously by default. Every Flutter client connects to Supabase as the `anon` role with no user identity.

### AuthGate exists but is NOT wired (`lib/app.dart:64`, `lib/screens/startup/auth_gate.dart:12-48`)

- `AuthGate` widget exists at `lib/screens/startup/auth_gate.dart:12`.
- It wraps `AccountAccessScreen` (sign-in/sign-up UI) and only passes `widget.child` when `AccountAuthStatus.signedIn`.
- `lib/app.dart:64` uses `home: home ?? const LandingPage()` — **AuthGate is never instantiated in production**.
- `LandingPage` is the production entry point, bypassing AuthGate entirely.

### Account verification implementation (`lib/services/account_auth_service.dart:67-200`)

`AccountAuthService` implements `AccountAuthenticator` interface:

- `signUp(email, password)` — calls `_auth.signUp()`, returns `verificationRequired` if email not confirmed, `signedIn` if confirmed.
- `signIn(email, password)` — calls `_auth.signInWithPassword()`, throws `verificationRequired` if `status == verificationRequired`.
- `status` getter (lines 83-99):
  - Session null/expired/user null/`user.isAnonymous` → `signedOut`
  - `user.email == null` → `signedOut`
  - `user.emailConfirmedAt?.isNotEmpty == true` → `signedIn`
  - Otherwise → `verificationRequired`
- `signOut()` — calls `_auth.signOut()`.

### Account UI (`lib/screens/auth/account_access_screen.dart:17-329`)

- Email/password sign-in and sign-up UI.
- Explicitly **not wired into startup** (line 16 comment).
- Shows "Verify your email" notice when `verificationRequired`.
- Does not assign incubator records or start incubation.

### Database functions that distinguish verified users (drafts only, NOT applied)

The draft migration `supabase/drafts/db-v1-machine-centric/01_migration.sql` contains server-side functions using `auth.uid()` and checking `email_confirmed_at IS NOT NULL` / `is_anonymous = false`:
- `incubation_current_verified_email()` (line 481)
- `incubation_is_incubator_member()`, `incubation_is_incubator_owner()`, etc. (lines 394-473)

**Important:** These are **drafts only**, not applied migrations. The live applied migration `20260929070513_remote_schema.sql` has **no such functions** — all 13 RLS policies are permissive with `USING (true)`.

### Supabase JWT claims (verified behavior from Supabase auth model)

Supabase JWTs carry:
- `sub` — user UUID (NULL for anonymous)
- `role` — `anon` or `authenticated`
- `is_anonymous` — `true` for anonymous sign-in, `false` for verified users
- `email_confirmed_at` — timestamp if confirmed, null otherwise
- `email` — user email

`auth.uid()` in PostgreSQL RLS returns the `sub` claim (UUID for authenticated users, NULL for anonymous).

---

## 2. Anonymous Versus Registered-User Behavior

| Scenario | Current Behavior | Source |
|---|---|---|
| App starts, no session | Auto `signInAnonymously()` | `main.dart:35-38` |
| App connects to Supabase | Role = `anon`, `auth.uid()` = NULL | Supabase auth model |
| `completeSession()` called | UPDATE succeeds as `anon` (no `auth.uid()` check in RLS) | `supabase_service.dart:267-276` |
| `updateActiveSettings()` called | UPDATE succeeds as `anon` (no `auth.uid()` check in RLS) | `supabase_service.dart:79-115` |
| User signs up with email | `verificationRequired` until email confirmed | `account_auth_service.dart:123-125` |
| User signs in with unverified email | `verificationRequired` exception thrown | `account_auth_service.dart:155-158` |
| User signs in with verified email | `signedIn` — but AuthGate not wired, so no access control | `account_auth_service.dart:96-98` |
| `AuthGate` encountered | Blocks unless `signedIn` — but never reached in production | `auth_gate.dart:46`, `app.dart:64` |

---

## 3. Verified-Account Enforcement Gaps

### Gap 1: No database-level user identity enforcement

No RLS policy in the applied migration references `auth.uid()` or `auth.jwt()`. All policies on `active_settings` and `incubator_sessions` use `USING (true)` with no role or identity restriction. Anonymous users can perform any UPDATE that `authenticated` users can.

### Gap 2: AuthGate not wired into production flow

`lib/app.dart:64` uses `LandingPage()` directly. `AuthGate` exists but is never instantiated. Verified-user status computed by `AccountAuthService` has no effect on navigation.

### Gap 3: Anonymous sign-in is the default

`lib/main.dart:37` calls `signInAnonymously()` unconditionally when no session exists. There is no path that requires email verification before accessing incubator records.

### Gap 4: Registered but unverified users can bypass client-side checks

Even if AuthGate were wired, `AccountAuthService.signIn()` throws `verificationRequired` for unverified users — but this is client-side only. The database has no concept of verification state. A malicious client could bypass the Flutter app entirely and call Supabase REST directly as `anon`.

### Gap 5: No ownership mapping on `incubator_sessions`

The table has no `user_id` column (schema lines 98-107 of `20260929070513_remote_schema.sql`). Even with `auth.uid()` in RLS, there is no row ownership to enforce — any verified user could complete any session.

---

## 4. Recommended Database Authorization Approach

### Immediate (does not require SEC-01 app wiring)

**Do NOT add `auth.uid() IS NOT NULL` to UPDATE policies yet.** The app signs in anonymously by default; adding this would break `completeSession()` and `updateActiveSettings()` for all current users.

### After SEC-01 app wiring is complete

1. **Add `user_id` column to `incubator_sessions`** — required to enforce row ownership at the database level. Without it, `auth.uid()` can only distinguish anonymous vs. verified, not which user owns which session.

2. **Replace permissive UPDATE policies with verified-user policies**:
   - `active_settings`: `FOR UPDATE TO authenticated USING (auth.uid() IS NOT NULL)` — or more narrowly, scope to specific verified users.
   - `incubator_sessions`: `FOR UPDATE TO authenticated USING (auth.uid() IS NOT NULL AND <ownership condition>)` — requires `user_id` column first.

3. **Keep G5 status-based guard** (`USING (status = 'Active') WITH CHECK (status = 'Completed')`) as an additional layer on `incubator_sessions` UPDATE.

4. **Maintain service_role bypass** — acceptable for server-side operations only.

---

## 5. Recommended Application Changes

### Step 1: Wire AuthGate into production (`lib/app.dart`)

Replace `home: home ?? const LandingPage()` with `AuthGate` as the root, passing `AccountAuthService` as the authenticator and the incubator experience as the child. `LandingPage` remains the public landing (outside the gate).

### Step 2: Remove automatic anonymous sign-in (`lib/main.dart:35-38`)

Replace the unconditional `signInAnonymously()` with logic that:
- If a verified session exists → proceed.
- If no session → show landing page (public), allow user to sign in via `AccountAccessScreen`.
- Do NOT auto-sign-in anonymously.

### Step 3: Integrate `AccountAuthService` into startup

Inject `Supabase.instance.client.auth` into `AccountAuthService` and wire it through `AuthGate` → `AccountAccessScreen`.

### Step 4: Preserve `completeSession()` and `updateActiveSettings()` behavior

Both functions already use row-specific filters (`.eq('id', ...)` and `.eq('status', 'Active')`). These remain correct after RLS is tightened — they just need to run as a verified `authenticated` role instead of `anon`.

---

## 6. Migration Dependencies and Compatibility Issues

| Dependency | Status | Impact |
|---|---|---|
| G5 migration (`20261130100700_incubator_sessions_update_guard.sql`) | Created, not applied | Must be applied before or alongside SEC-01 RLS changes |
| `user_id` column on `incubator_sessions` | Does not exist | Required for row ownership; must be added via new migration |
| Verified-user UPDATE policies | Do not exist | Must be created via new migration after app wiring |
| AuthGate wiring | Not wired | Must be done before `auth.uid() IS NOT NULL` is added to DB policies |
| Anonymous sign-in removal | Not done | Must be done before verified-user DB policies take effect |
| `service_role` bypass | Acceptable | No change needed; server-side only |

### Compatibility Issues

1. **Breaking change for anonymous users**: Adding `auth.uid() IS NOT NULL` to UPDATE policies before wiring AuthGate breaks all current users (who are all anonymous). Must coordinate: wire app first, then tighten DB.

2. **No ownership column**: Without `user_id` on `incubator_sessions`, verified-user RLS can only enforce "any verified user can update any session" — not "only the owner can update their session." This is a design limitation of the current shared-global-batch architecture (one incubator, one active batch at a time).

3. **G5 + verified-user policy interaction**: The G5 status-based guard (`USING status='Active' WITH CHECK status='Completed'`) and a verified-user condition (`auth.uid() IS NOT NULL`) can coexist on the same policy via AND. This is safe and provides defense-in-depth.

---

## 7. Implementation-Ready Task List

1. Wire `AuthGate` into `lib/app.dart` as the root widget, passing `AccountAuthService`.
2. Remove automatic `signInAnonymously()` from `lib/main.dart`; show `LandingPage()` for unauthenticated users.
3. Inject `Supabase.instance.client.auth` into `AccountAuthService` at startup.
4. Apply G5 migration to MAIN/TEST (restricts `incubator_sessions` UPDATE to Active→Completed).
5. Add `user_id` column to `incubator_sessions` via new migration.
6. Replace permissive UPDATE policies with verified-user policies (`auth.uid() IS NOT NULL`) on `active_settings` and `incubator_sessions`.
7. Coordinate with SEC-05 on trusted hardware identity for `sensor_readings` ingestion.

---

**Plan status:** Design verified. Ready for implementation by an implementation-capable agent.

**Open questions requiring team coordination:**
- Whether to add `user_id` column to `incubator_sessions` (requires schema migration + data backfill consideration).
- Exact scope of verified-user UPDATE policy on `active_settings` (all verified users, or specific owners only).
- Timing of G5 migration application relative to SEC-01 app wiring.

---
