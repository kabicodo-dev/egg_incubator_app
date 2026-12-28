# One-account implementation checkpoint — 2026-12-03

Local integration branch: `integration/octopus-20261202-sol`, building on
`efb06bf`. Original dirty checkout `C:\egg_incubator_app` is preserved.
This is partial implementation, not deployment or whole-backlog completion.

## Implemented in this slice

- D42: separate **Admin sign in** presentation in website and Android, same
  ordinary Supabase credentials, no second administrator store or signup role.
- Main-project pin in normal Android startup and website account entry. Historical
  test launcher is preserved; no hosted connection/configuration was enabled.
- Website exact workspace/session decoder, canonical decimal-string IDs,
  response-account checks, scoped same-client actions and persisted readback.
  Account changes/logout/close discard private views; uncertain writes clear
  stale data and never retry automatically.
- Android guarded read service and owned-incubation list. Opening existing access
  management rechecks server-reported ownership. Oversized IDs never round into
  legacy integer routes.
- Shared synthetic JSON fixture is decoded by both clients; it is never uploaded
  or presented as a genuine account/record.

## Fresh local verification

| Command | Result / boundary |
| --- | --- |
| `flutter test --no-pub --concurrency=2` | **663 passed**, before the final extra successful-RPC regression test; annotations/formatting followed |
| `flutter test --no-pub test/one_account_workspace_test.dart` | **8 passed**, including successful injected-client RPC and monitor admin denial, on the final client state |
| `dart analyze lib test` | **No issues found**, on the final client state |
| `node --test design-concepts/smarthatch/*.test.cjs` | **80 passed / 0 failed** |
| `python -B design-concepts/smarthatch/static-readiness.test.py` | **5 passed** |
| `node --test test/backend/shared_access_review_static_test.mjs` | **19 passed / 0 failed** |
| `node test/backend/shared_access_wasm_sql.mjs --run-disposable-local --runtime <verified temporary pglite package>` | PostgreSQL 17.5 sequential fixture/grants/RLS/behavior/workspace assertions **passed** |
| `git diff --check` | Passed; line-ending warnings only |

The initial full Flutter run stalled in an HTTP-backed widget fixture and was
stopped, not counted as a pass. The widget now uses the `SharedWorkspaceReader`
test seam; real injected-client RPC behavior is tested separately.

The prior loopback browser check found the visible Admin entry and its honest
missing-public-configuration message; no sign-in/signup request was sent.
This is not hosted/native acceptance or full visual/accessibility certification.

## Explicit remaining work

- Full exact-contract integration in ordinary Android record/detail screens,
  rather than only the owned-administration list.
- Durable access-history UI and complete owner-result review navigation across
  both clients; the current list/shared-access route does not complete this.
- Hosted signup/email verification and cross-device same-user/same-authorized-ID
  acceptance. Actual public website configuration remains null and CSP retains
  `connect-src 'none'`.
- Independently connected PostgreSQL concurrency, native/SDK behavior and release
  artifact acceptance. Sequential WASM SQL is not concurrency proof.
- Email-return/callback/recovery remains deferred. Hosted settings, ownership
  assignment, backups/cutover, cleanup, merge and deployment require separately
  reviewed authorization. No such operation was performed.
- Trusted source/session mapping and current Ally firmware package remain absent;
  no telemetry/control integration or hardware operation is claimed.

Generated plugin-registrant worktree changes were neither discarded nor included
in the focused implementation. No simulator data was deleted or promoted.
