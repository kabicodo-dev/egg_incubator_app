# Next test readiness — 2026-12-06

User goal: test a working frontend/backend together with hardware. This goal is
not a claim that hosted deployment or physical integration is ready, and does not
silently lift the recorded hosted/hardware freeze.

## What has advanced locally

- Backend owner/monitor rules, exact workspace/session reads, provisional results,
  owner review, notifications and sanitized owner access history have local SQL
  implementations and sequential security/behavior checks.
- Website account/admin entry, exact records, notification-to-result review,
  persisted readback and history are integrated locally.
- Android recovery is integrated as `b87ae4d`: ordinary Home/History, exact session
  details, result review, invitations/notifications and history use the explicitly
  bound account client. Review found and repaired action-attribution, stale
  operation, duplicate-confirmation and result-targeting defects.
- Final combined tests: **707 Flutter passed**, clean analysis, **117 website
  passed**, **5 Python passed**, SQL-backed browser port/controller probe passed.
  No local pass is substituted for hosted/native/hardware evidence.

## Preflight — executed 2026-12-06

The **read-only main-project preflight ran** against
`https://suopuhgtwyqkpupzvdng.supabase.co` (dashboard-verified as *egg
incubator*, branch `main PRODUCTION`) with no mutation: three
`BEGIN TRANSACTION READ ONLY` … `ROLLBACK` statements covering catalog
metadata, aggregates and Auth helper/index confirmation. Full result:
[MAIN_PROJECT_PREFLIGHT_2026-12-06.md](MAIN_PROJECT_PREFLIGHT_2026-12-06.md).

It **confirmed** the December 2 inventory and every executable precondition of
the rollout candidate: 4 tables / 22 columns with the expected types,
`start_date` `timestamp without time zone`, zero public functions and triggers,
the valid partial unique `(status) WHERE status = 'Active'` index,
`auth.users.is_anonymous` present, migration ledger present with 0 rows, and
RLS enabled but permissive (12 open policies, 34 table + 148 column grants to
`anon`/`authenticated`). Exact counts: 1 settings row, 3 presets, **1 session
(id 4, Completed, unowned)**, 0 readings. Auth: signups on, anonymous sign-ins
on, confirm-email off, Email provider on.

No account rows, keys, policy expressions or function bodies were read or
published. No SQL, Auth setting, account or record was changed.

**Still excluded from that step, unchanged:** SQL application or deployment;
signup/provisioning, deletion or ownership assignment; callback/recovery/redirect
selection; hardware connection.

## Next: the hosted execution packet

Prepare an exact reviewable hosted execution packet: protected backup and
restore evidence, draft/schema conflict map, SQL/file hashes and order, narrow
grants, rollback constraints, client/public-config artifacts, synthetic acceptance
scope, privacy/cleanup and responsible operator. Existing drafts must not be
automatically replayed as migrations. Obtain separate execution approval.

## First real account test, after that gate

Use authorized test identities and records, not simulator uploads or an arbitrary
claim of session 4. Verify on website and Android:

1. Same verified account UUID, independent sessions and matching authorized IDs.
2. Owner/monitor/unassigned negative permissions, including direct RPC attempts.
3. Invitation acceptance/revocation, pending result, owner review and matching
   persisted readback across devices.
4. Account switch/logout/expiry with requests in flight; no automatic uncertain
   mutation retry.
5. Exact large IDs and unavailable telemetry/unknown Start evidence remain honest.

Real signup/email testing also needs approved Auth/sender scope. Callback/recovery
remains deferred. If legacy session 4 is included, its attributable ownership and
relationship to the physical batch must first be resolved—not inferred from the
existing confirmed account or prior reported batch.

## Separate hardware test gate

Account/record testing needs **no hardware connection**. Genuine remote monitoring
additionally requires Ally's exact current firmware/image and matching protocol,
source/session/clock evidence, HC-05/RTC/device inventory and a working Android
Classic SPP driver. `classic_spp_byte_transport.dart` is still a driver seam, not
an implemented receiver. These account changes do not close that gap.

Protect the reportedly occupied standalone incubator. No connection, attachment,
reset, reflash, power-cycle, duplicate batch, replayed Start or command experiment
is authorized by the desired test date. A qualified, separately approved
unoccupied/test setup and procedure are needed for integration experiments.

Therefore: **local software testing is available; hosted cross-device acceptance
and genuine hardware monitoring are not yet certified ready.**
