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

## Smallest next authorized step

Request a **read-only main-project preflight** against
`https://suopuhgtwyqkpupzvdng.supabase.co`, with an identified operator and no
mutations. The December 2 inventory is dated evidence, not proof of today's state.
Inspect only the metadata/aggregates necessary to reconcile schema, grants, RLS,
functions/triggers, constraints, ownership/membership compatibility and Auth
settings. Protect credentials and account fields; publish no private inventory.

This step is **not yet authorized/executed**. It must not include:

- SQL application, schema/RLS/RPC/Auth changes or deployment;
- signup/provisioning, account deletion, ownership assignment or record changes;
- selecting callback/recovery/redirect destinations;
- testing by connecting to the incubator.

Then prepare an exact reviewable hosted execution packet: protected backup and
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
