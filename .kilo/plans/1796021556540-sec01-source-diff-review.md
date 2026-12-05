# SEC-01 — Authentication Findings Resolution Plan

**Mode:** Plan (read-only). No source edits, tests, SQL, DB, Git, or secret inspection performed.
**Decision (confirmed):** Priority 1 = explicit local sign-out of an anonymous session before an explicit sign-in/up.
**Must not modify:** `.env.example`, `lib/services/supabase_service.dart`, `test/session_ownership_audit_test.dart`.
**Not yet approved for implementation.**

---

## 1. Recommended technical solution

Replace the single `_hasValidSession` guard with two precise predicates and a one-time anonymous-session handoff:

- `_hasValidRegisteredSession` — present, `expiresAt != null`, not expired, has a user, and `!user.isAnonymous`. Only this blocks sign-in/up (protects valid registered sessions).
- `_hasAnonymousSession` — present, not expired, `user.isAnonymous == true`. On an explicit auth attempt, clear it locally with `await _auth.signOut(scope: SignOutScope.local)` (does not revoke or delete the server-side anonymous account), then continue.
- Missing, expired, and null-expiry sessions are treated as “not valid” (consistent with `status`), so they never block.
- `_requestPending` is checked first and rejects with no side effects.

Consequences: anonymous accounts are never deleted, converted, or data-transferred; valid registered sessions remain protected; a failed attempt leaves the app signed-out and retryable.

## 2. Files that would need modification

- `lib/services/account_auth_service.dart` — replace `_hasValidSession` (`:80-83`) with the two predicates; update `signUp` guard (`:119`) and `signIn` guard (`:156`).
- `test/account_auth_service_test.dart` — add the Priority 4 cases.
- `test/auth_gate_test.dart` — optional: anonymous→signed-in transition at the gate (only if not covered at service level).
- **No change** to `lib/screens/startup/auth_gate.dart` (Priority 3) or `test/widget_test.dart` (anonymous restriction already covered).

## 3. Proposed code-level changes

In `account_auth_service.dart`, replace `_hasValidSession` with:

```dart
Session? get _session => _auth.currentSession;

bool get _hasValidRegisteredSession {
  final s = _session;
  return s != null &&
      s.expiresAt != null &&
      !s.isExpired &&
      s.user != null &&
      !s.user!.isAnonymous;
}

bool get _hasAnonymousSession {
  final s = _session;
  return s != null && !s.isExpired && s.user?.isAnonymous == true;
}

Future<void> _prepareForExplicitAuth() async {
  if (_requestPending) {
    throw const AccountAuthException(AccountAuthFailure.rejected);
  }
  if (_hasValidRegisteredSession) {
    throw const AccountAuthException(AccountAuthFailure.rejected);
  }
  if (_hasAnonymousSession) {
    await _auth.signOut(scope: SignOutScope.local);
  }
}
```

Then in both `signUp` and `signIn`, replace the current guard block with:

```dart
await _prepareForExplicitAuth();
_requestPending = true;
```

Notes: `SignOutScope` comes from `supabase_flutter` (gotrue 2.27.2 supports `local`/`global`/`others`). Keep `_safeFailure` unchanged.

## 4. Proposed test cases (`account_auth_service_test.dart`)

1. Valid registered session blocks `signIn` and `signUp` (extend existing replacement test).
2. Anonymous session + explicit `signIn` → local sign-out then `signedIn` (seed via `auth.setSession` with `_session(anonymous: true)`).
3. Anonymous session + explicit `signUp` → local sign-out then `verificationRequired`/`signedIn`.
4. Expired session → `signIn` succeeds (exists) and add `signUp` succeeds.
5. Missing session (fresh client) → `signIn`/`signUp` succeed (exists).
6. Null-expiry session (JWT without `exp`) → does not block; `status == signedOut`.
7. Failed auth after anonymous handoff → state is signed-out and a retry succeeds (recoverable).
8. Unverified account restrictions (existing) remain green.
9. Anonymous protected-screen restriction (widget, already present) remains green.

## 5. Security implications

- Anonymous accounts are only locally signed out (`SignOutScope.local`); no server-side deletion, conversion, or data transfer.
- Valid registered-user sessions cannot be silently replaced.
- Null/expired/missing sessions fail closed to the account screen.
- No new secrets, network scope, or DB/RLS changes.

## 6. Potential regressions

- A failed sign-in/up after the anonymous handoff leaves the user signed-out (recoverable; anonymous account intact server-side).
- If `SignOutScope.local` is unavailable in the pinned gotrue version, it is a compile error (verify at implementation).
- Tests that assumed “any existing session blocks” must use a registered session (the anonymous case now transitions).

## 7. Implementation sequence

1. Add the two predicates + `_prepareForExplicitAuth`; wire into `signUp`/`signIn`.
2. Update/add the Priority 4 tests.
3. `flutter analyze` on `lib/services/account_auth_service.dart`.
4. `flutter test test/account_auth_service_test.dart test/auth_gate_test.dart test/widget_test.dart` (separate approval).
5. Manual matrix: valid registered blocks; anonymous transitions; expired/missing/null-expiry proceed; failure retryable.

## 8. Verification requirements

- Static: `flutter analyze` clean.
- Unit/widget: all listed tests pass.
- Real-Supabase (test project only, separate approval): confirm `is_anonymous` claim, `SignOutScope.local` behavior, email confirmation, and that anonymous accounts persist server-side.
- Explicit distinction: current tests are mocked; real-Supabase behavior is unverified until the test-project run.

## Out of scope
- No DB/RLS/migration work (SEC-05). No production sign-out UI in this change (record as deferred). No edits to the three protected files.
- Do not implement until this plan is explicitly approved.