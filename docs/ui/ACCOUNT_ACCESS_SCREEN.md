# Account access screen — sign in and sign up

Recorded 2026-11-06. Implemented, locally tested, **not wired into startup**.

## What exists now

| File | Purpose |
| --- | --- |
| `lib/services/account_auth_service.dart` | Approved email/password flow; narrow `AccountAuthenticator` port added so the UI is testable without a provider client |
| `lib/screens/auth/account_access_screen.dart` | Sign-in / create-account form with honest outcome messages |
| `test/account_access_screen_test.dart` | 7 widget tests, local fake authenticator only |
| `test/account_auth_service_test.dart` | Existing service tests, unchanged in scope |

The screen:
- Signs in with email and password; sign-up asks for the password twice.
- Shows **Verify your email** when the provider requires confirmation, and does
  not treat a sign-up response as a signed-in session.
- States that records appear only after the team assigns them, and that signing
  in does not start incubation, send commands or connect to the incubator.
- Reuses `FarmerNoticeCard`, theme tokens and pill primary button.
- Keeps one primary action, a text-style mode switch and a scrollable layout that
  survives 320 px width at 2× text scale.

## Deliberate boundaries

- **Not referenced by `lib/main.dart`, navigation or any route.** Startup still
  performs its existing environment/Supabase bootstrap and anonymous sign-in.
  Switching startup to this screen needs a separate decision plus verified hosted
  email/redirect behaviour.
- No role selector, no assignment action, no admin capability, no hardware or
  record access is implied by signing in.
- No hosted Supabase, Auth, RLS, SMTP or Android callback configuration was
  inspected or changed; no account was created.

## Verification

```
flutter analyze --no-pub lib/screens/auth lib/services/account_auth_service.dart \
  test/account_access_screen_test.dart test/account_auth_service_test.dart
→ No issues found (41.1 s)

flutter test --no-pub test/account_access_screen_test.dart test/account_auth_service_test.dart
→ 28/28 passed
```

Full-suite result is recorded separately in
`docs/handoff/2026-11-06/account_access_full_tests.txt`:

```
flutter test --no-pub --reporter compact
→ 509 passed, 1 failed
```

The single failure is `test/admin_preview_test.dart` — “assignment requires
confirmation; removal preserves demo record”. It imports only
`lib/admin_preview.dart` and fails because `tap()` finds no `ElevatedButton`
ancestor of “Remove demo access” (the widget is a different button type and/or
off-screen). It is separate admin-preview work, not caused by this screen, and
was left unchanged rather than edited while that feature is in progress.

## Next decisions before this screen can ship

1. Hosted email delivery and the confirmation redirect for Android.
2. Whether startup requires sign-in or keeps a guest mode.
3. How an account is assigned to existing incubator records (server-enforced).
