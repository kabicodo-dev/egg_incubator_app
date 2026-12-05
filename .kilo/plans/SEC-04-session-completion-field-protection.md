# SEC-04 — Verified-User Session Completion Plan

## Objective

Ensure `completeSession()` can only execute when the caller is a verified, registered, non-anonymous user, enforced both in Flutter and at the database level.

## 1. Current authentication-flow findings

| Item | Finding | Source |
|------|---------|--------|
| Supabase initialization | Uses anon key only (`publishableKey: config.normalizedAnonKey`) | `lib/main.dart:37-40` |
| `completeSession()` auth check | None — direct `.update()` with no user verification | `lib/services/supabase_service.dart:266-285` |
| `completeSession()` client role | Falls back to anon key when no user session | `lib/main.dart:37-40`, `lib/config/supabase_config.dart:10-26` |
| UI gate | `AuthGate` blocks navigation unless `status == signedIn` | `lib/screens/startup/auth_gate.dart:46-49` |
| `signedIn` definition | Non-anonymous, non-expired, `emailConfirmedAt` present | `lib/services/account_auth_service.dart:127-143` |
| Column-level UPDATE migration | Grants UPDATE(status, end_date, eggs_hatched) to `authenticated` only; `anon` gets none | `supabase/migrations/20261202000001_sec04_session_completion_column_privileges.sql` |
| RLS transition guard | `USING status='Active' WITH CHECK status='Completed'` — no user-claim check | `supabase/migrations/20261130100700_incubator_sessions_update_guard.sql` |

**Gap:** `completeSession()` executes regardless of auth state. If the column-privilege migration applies, `anon` has no UPDATE → completion fails. If called as `authenticated` (signed-in user), completion succeeds but with no verification that the user is registered/verified.

## 2. Files that need changes

| File | Change |
|------|--------|
| `lib/services/supabase_service.dart` | Add auth pre-check in `completeSession()`: reject if `Supabase.instance.client.auth.currentUser` is null, `isAnonymous`, `email_confirmed_at` null/empty, or session expired |
| `lib/screens/startup/auth_gate.dart` | No change — already gates UI navigation to `signedIn` |
| `lib/services/account_auth_service.dart` | No change — `status` already enforces verified, non-anonymous |
| `supabase/migrations/20261130100700_incubator_sessions_update_guard.sql` | Amend RLS policy `USING` clause to add `auth.jwt()` verified-user checks (or create a new migration amending it) |
| `supabase/migrations/20261202000001_sec04_session_completion_column_privileges.sql` | No change — already grants UPDATE to `authenticated` only |
| `test/session_ownership_audit_test.dart` | Add signed-out, anonymous, unverified, expired-session test cases |
| `test/active_batch_finish_test.dart` | Add auth-state test cases for completion dialog |

## 3. Proposed database enforcement design

### RLS policy amendment (amend existing migration or new migration)

**Current policy (pending):**
```sql
CREATE POLICY "Only complete active sessions" ON public.incubator_sessions
  FOR UPDATE
  USING (status = 'Active')
  WITH CHECK (status = 'Completed');
```

**Proposed amended policy:**
```sql
CREATE POLICY "Only verified users complete active sessions" ON public.incubator_sessions
  FOR UPDATE
  USING (
    status = 'Active'
    AND auth.jwt() ->> 'email_confirmed_at' IS NOT NULL
    AND (auth.jwt() ->> 'is_anonymous')::boolean = false
  )
  WITH CHECK (status = 'Completed');
```

**UNVERIFIED — requires read-only inspection of hosted Supabase:**
- Exact `auth.jwt()` claim names: `email_confirmed_at` and `is_anonymous` are assumed based on test fixtures (`test/account_auth_service_test.dart:27-36`) but must be confirmed against the live Supabase project's JWT payload.
- Whether `auth.jwt()` is available in RLS policies on the hosted project.

**Fallback if `auth.jwt()` unavailable:** Enforce verified-user check in Flutter `completeSession()` before the DB call, and rely on column-level UPDATE + RLS transition guard at the DB layer.

### Column-level UPDATE (already correct)
- `REVOKE UPDATE` from `anon, authenticated` on `incubator_sessions`
- `GRANT UPDATE (status, end_date, eggs_hatched)` to `authenticated` only
- `anon` gets no UPDATE on any column

### Composition
- `anon` → no UPDATE → permission error at privilege layer
- `authenticated` (unverified) → UPDATE privilege on 3 columns, but RLS `USING` blocks via `auth.jwt()` claims
- `authenticated` (verified) → UPDATE privilege + RLS pass → completion succeeds
- Completed rows → `USING status='Active'` blocks reactivation
- Protected fields (`egg_type`, `egg_quantity`, `start_date`, `temperature`) → column-level privilege blocks inclusion in SET

## 4. Flutter pre-check in `completeSession()`

Add immediately before the `.update()` call:

```dart
final user = _client.auth.currentUser;
if (user == null || user.isAnonymous) {
  throw SessionNotActiveException(sessionId); // or a dedicated auth exception
}
if (user.email == null || user.email!.trim().isEmpty) {
  throw SessionNotActiveException(sessionId);
}
if (user.emailConfirmedAt == null) {
  throw SessionNotActiveException(sessionId);
}
```

This rejects signed-out, anonymous, and unverified users before any DB write. Preserves the existing three-column UPDATE (`status`, `end_date`, `eggs_hatched`).

## 5. Test cases and expected outcomes

Add to `test/session_ownership_audit_test.dart` and/or `test/active_batch_finish_test.dart`:

| Test | Setup | Expected outcome |
|------|-------|------------------|
| Signed-out user completes session | `Supabase.instance.client.auth.currentUser = null` | `SessionNotActiveException` thrown, no PATCH request |
| Anonymous user completes session | `currentUser.isAnonymous == true` | `SessionNotActiveException` thrown, no PATCH request |
| Unverified email completes session | `currentUser.emailConfirmedAt == null` | `SessionNotActiveException` thrown, no PATCH request |
| Expired session completes session | `currentSession.expiresAt` in past | `SessionNotActiveException` thrown, no PATCH request |
| Verified user completes session | Valid signed-in, confirmed, non-anonymous session | PATCH succeeds, row transitions Active→Completed |
| Completed session cannot be re-completed | Row status already `Completed` | `SessionNotActiveException`, row untouched |
| Nonexistent session | `id` not in table | `SessionNotActiveException`, no PATCH request |

## 6. Migration ordering and compatibility risks

**Order (TEST first, then MAIN):**

1. `20261130100700_incubator_sessions_update_guard.sql` — RLS transition guard (amend with verified-user claims or add new migration)
2. `20261202000001_sec04_session_completion_column_privileges.sql` — column-level UPDATE to `authenticated` only
3. Flutter change to `completeSession()` — verified-user pre-check

**Compatibility risks:**
- `completeSession()` currently uses anon key → after migration, `anon` has no UPDATE → completion fails unless Flutter is updated to use user JWT
- `auth.jwt()` claim names unverified — RLS policy may fail if claim names differ
- Live Supabase behavior not verified — all DB-level enforcement untested against hosted projects

## 7. Explicitly unverified items

- `auth.jwt()` claim names (`email_confirmed_at`, `is_anonymous`) — not confirmed against live Supabase JWT payload
- Whether `auth.jwt()` is available in RLS policies on this Supabase project
- Live database behavior for both migrations against MAIN (`suopuhgtwyqkpupzvdng`) and TEST (`zbwntspdecngnicllwlw`)
- Whether `Supabase.instance.client.auth.currentUser.emailConfirmedAt` is populated in the Flutter client after sign-in

## Migration & rollback summary

| Migration | Action | Rollback effect |
|-----------|--------|-----------------|
| `20261130100700_incubator_sessions_update_guard.sql` | Drops permissive UPDATE policies, creates Active→Completed guard | Restores unrestricted UPDATE — weakens security |
| `20261202000001_sec04_session_completion_column_privileges.sql` | Revokes table-level UPDATE, grants column-level UPDATE to `authenticated` only | Restores table-level UPDATE to both roles — re-introduces field-rewrite gap |

## Recommendation

**NOT READY for implementation.** The following must be resolved first:

1. Verify `auth.jwt()` claim names against the live Supabase project (read-only dashboard inspection or test against TEST project).
2. Decide whether to enforce verified-user at DB layer (`auth.jwt()` in RLS) or Flutter layer only (or both — defense in depth recommended).
3. Flutter `completeSession()` must be updated to pass the user's JWT before the column-privilege migration applies, or completion will break.

**Do not mark SEC-04 complete. Do not update either project checklist or security tracker.**
