# One-account integration acceptance matrix — 2026-12-05

Coordinator-owned acceptance checklist, not authorization for hosted operations.
Applies D41–D42: one main-project Supabase identity, separate Admin sign in
presentation, administration of owned incubations only. Independent device
sessions are expected; account identity does not imply copied sessions.

## Current local coding lanes

Base: `c1dac4f` on `integration/octopus-20261202-sol`. Dedicated worktrees isolate
Android workspace/review, backend access history, and website notification/review
work. Lane commits must be reviewed and integrated before joint acceptance.
The original checkout and generated plugin registrants remain preserved.

| Requirement | Local evidence needed | Later hosted/native evidence |
| --- | --- | --- |
| Same account | Both clients decode the exact account UUID and scoped contract; wrong-account replies discarded | Approved account created on one client, verified, then authenticated on the other with same UUID |
| Same authorized records | Actual disposable SQL envelopes consumed by client decoder; exact decimal-string IDs including >2^53 | Both clients show the same authorized IDs and persisted outcomes |
| No entry-based authority | Monitor/unassigned Admin entry renders no owner mutations; metadata/storage/signup cannot grant owner capabilities | Direct RPC attempts from monitor/unassigned accounts denied |
| Farmer screens preserved | Ordinary Home, Species, History and shared detail navigation tested | Android navigation, back handling, large text and accessibility on actual device |
| Provisional result | Monitor submission remains pending; owner receives navigable review item; validation/confirmation required | Saved result and pending state agree across devices after refresh |
| Owner review | Matching persisted approved/returned state required; cloud completion never implies hardware Stop | Review visible on both clients; stale/revoked/other-owner action denied |
| Access history | Owner-only durable scoped read, no generic audit payload leakage, no fabricated events | Approved attributable records readable only in the authorized owner scope |
| Invitations | Seven-day expiry and maximum five unexpired pending + active; explicit acceptance | Verify applicable delivery separately; a database invitation is not proof of an email |
| Revocation | Subsequent read denied; pending response not exposed after account change | Other device loses scope on next request; no claim of immediate offline cache erasure |
| Expiry/logout/switch | Private stacks/views and pending responses invalidated; uncertain write is not retried automatically | Real SDK refresh/expiry/resume/local logout behavior on each platform |
| Unavailable source data | Missing telemetry stays unavailable; saved settings are targets, not readings | No source/clock/hardware acceptance implied by account tests |
| Simulator preservation | No simulator choice in normal journey; local test artifacts/history retained separately | Never upload/convert simulator records during cutover |

## Executable integration probe

`test/backend/shared_workspace_browser_sql.mjs` uses the already reviewed temporary
PGlite 0.3.14 package and a fresh in-memory PostgreSQL 17 cluster. It executes the
actual local SQL drafts and passes their return values into the real website
decoder. It checks owner/monitor/unassigned scope, provisional submission and owner
approval, saved targets, exact bigint IDs, invitation/acceptance and revocation.

Run:

```text
node test/backend/shared_workspace_browser_sql.mjs --run-disposable-local --runtime <reviewed local PGlite package>
```

Initial coordinator run at base `c1dac4f` plus the new probe: **PASS**.
Repeat after lane integration. This is stronger than separate handwritten fixture
tests but remains sequential local SQL; it is not hosted Auth/JWT/PostgREST,
independent-connection concurrency, Android runtime, email or hardware evidence.

Coordinator rerun after backend `8306602` and website `0c78f51`: **PASS**.
The probe now drives the real website presentation port/controller from a
notification into the matching owner result, saves approval through the actual
local SQL RPC and verifies persisted readback and durable history. Monitor history
reads are denied. All identities remain synthetic local fixture identities.

Separate coordinator checks:

- Backend static **22/22 passed** and all **11** sequential SQL files passed.
- Website lane integration suite **116 passed** and Python static **5 passed**,
  before the coordinator's additional narrow-layout regression.
  Final coordinator website suite after that regression: **117 passed / 0 failed**.
- Loopback browser verified visible real Admin entry, missing-config refusal,
  and close behavior with no account request enabled.
- Initial 320 px owner-detail layout overflowed in Administration navigation.
  Scoped wrapping/minimum-size guards corrected it; all **six** owner-detail/
  notifications iframe checks at **320/768/1440 px** passed afterward.
  These used explicitly synthetic renderer inputs, not signed-in cloud records.
  Console error query returned no messages.
- Independent read-only backend and website reviews found no actionable defect.
  Source review does not verify hosted SDK event ordering or concurrent review.
- Coordinator reran the five existing mock/loopback boundary suites:
  `node --test test/backend/monitoring_boundary_test.mjs test/backend/bridge_sync_http_test.mjs test/backend/bridge_monitoring_test.mjs test/backend/architecture_alignment_test.mjs test/integration/int_imp_01.test.cjs`:
  **110 passed / 0 failed**. This remains local mock/loopback evidence.

## Hosted execution gate — not executed

Before any hosted test, obtain a separate reviewed plan covering:

1. Exact main-project backup, schema conflict handling and rollback evidence.
2. Exact reviewed draft-to-deploy manifest and migration order; drafts are not
   automatically executable migrations.
3. Attributed account-to-record mapping for existing unowned session 4, without
   public private identifiers or arbitrary ownership claims.
4. Approved Auth/email/return configuration. Callback/recovery remains deferred;
   do not choose a URL as an implementation convenience.
5. Synthetic hosted acceptance records/accounts, permitted operations, cleanup,
   privacy and the authorized operator.
6. Matching website/Android artifact revisions and public-config manifest.

No account provisioning, ownership assignment, hosted request, cleanup, deployment,
merge or hardware operation follows from this matrix. Anonymous-account deletion
remains approved but deferred under the hosted freeze, not newly executed.
