# Octopus integration checkpoint — 2026-12-03

**Local tested implementation slice, not an all-backlog completion or release.**
Branch: `integration/octopus-20261202-sol`. Original dirty checkout untouched.
All new integration commits remain local; no merge, production deployment,
Supabase changes or hardware activity occurred during this pass.

## Integrated work

- Verified-account app entry and removal of anonymous startup (`2f0935f`).
- Invitations, account-scoped records and monitor/owner routes (`ad556fd`).
- Recovered direct-route/completion guards and scoped regression fixtures
  (`ea0371a`, source child commit `d906cf0`).
- Database draft quarantine, batch-linked settings/readings model, reserved
  invitation slots, owner-approved cloud completion and scoped inbox RPCs
  (`6897e0d`, `6f6e6d4`, `7102b9d`). Telemetry ingestion remains disabled.
- Website main real-account entry and preserved separate local preview
  (`c0b9235`), with checked local SDK and mobile-header wrap (`ba2b6bd`).
- Shared decisions/backlog and release audit; D39/D40 record the later approvals.

The old partial guard PR #68 was not blindly combined: its unconditional
singleton-index creation would collide with main's existing index and its broad
Completed-row freeze has correction/assignment consequences. Legacy direct
client writes/ingestion are denied by the reviewed draft instead.

## Fresh coordinator verification

| Boundary | Command/evidence | Result |
| --- | --- | --- |
| Flutter full integration | `flutter pub get --offline`, then `flutter test --no-pub --concurrency=2` | **642 passed**, 3m44s |
| Dart analysis | `dart analyze lib test` | **No issues** |
| Existing mock/loopback boundaries | Five existing Node suites listed in `BACKEND.md`, `--test-timeout=15000` | **110 passed** |
| Website | Six `node --test` files listed in website verification note | **60 passed** |
| Static website resources | `python -B design-concepts/smarthatch/static-readiness.test.py` | **5 passed** |
| Vendor integrity | `python -B design-concepts/smarthatch/vendor-sdk.py` | **10 files verified**, SRI matches |
| Backend source checks | `node --test test/backend/shared_access_review_static_test.mjs` | **17 passed** |
| Sequential SQL/RLS/behavior | Fresh in-memory PostgreSQL 17.5 / separately SHA-512-verified PGlite 0.3.14 tooling | **PASS**, seven fixture/draft/assertion stages |
| Website browser | Loopback main/preview, missing-config dialog, Escape/focus, local-only resources; six responsive iframe spot checks | **PASS**; no external resources observed or credentials submitted |

Logs remain local and are not committed as generated artifacts. Neither a
decoded fixture JWT nor synthetic `auth.users` proves hosted authentication.
PGlite's sequential backend does **not** prove multi-connection race isolation.

## Still blocked/deferred

- Independent-connection SQL/concurrency and restore rehearsal: native PostgreSQL
  portable download failed repeatedly; Docker unavailable.
- Approved account-to-record mapping and attributable assignment of legacy
  session 4; no owner guessed and no duplicate batch.
- Hosted backup/conflict/cutover plan and separate execution permission.
- Email sender, hosted Auth settings and deferred email-return/callback/recovery.
- Real website record sync/admin, batch-settings frontend activation and trusted
  telemetry source/session mapping.
- Completed-result corrections with immutable revision/readback/idempotency.
- Device-specific storage/outbox and protocol/source/time integration decisions.
- Current Ally artifact and separately authorized native/hardware evidence.
- Omitted artifact publication manifest, final APK and release verification.

See [the consolidated backlog](CONSOLIDATED_BACKLOG.md) for all 20 tracked areas.
No network/usage failure or passing local test closes these remaining gates.
