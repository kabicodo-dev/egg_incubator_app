# Android shared-account recovery — 2026-12-06

Base: `c1dac4f`; lane `work/android-workspace-20261205`. The child stopped at a
provider usage limit with saved, uncommitted changes. The coordinator took over
without discarding those changes or editing concurrently with the child.
This is a local implementation record, not deployment/hardware authorization.

## Recovered implementation

- Normal Home/History and incubation routes use the exact shared workspace/session
  API through the same explicitly bound Auth client. Missing scope or failed exact
  reads do not enable legacy/global-table fallback.
- Canonical string session IDs survive models, History, invitations, notification
  links and details. Legacy integer-only monitor-management screens are explicitly
  unavailable above the safe conversion range, never opened with a rounded ID.
- Saved targets, timezone-less Start, cloud status and unavailable measurements
  remain distinct from physical evidence.
- Owner/monitor manual results, owner confirmation/disapproval, persistent
  notifications and owner-only sanitized access history are connected.
- Existing isolated legacy component tests explicitly inject their scoped mock
  service. Default production entry continues to require verified account scope.

## Coordinator findings and repairs

The interrupted full run reported **687 passes / 13 failures**. These are failure
evidence, not acceptance. Most failures were legacy fixture routes missing the new
explicit test binding; their coverage is retained through injected mock services.

Independent source review found four additional blockers:

1. Result readback discarded actors/timestamps. The exact decoder now retains
   them; successful submission requires the current actor and a new matching
   result ID. Review requires preserved original submission, current reviewer and
   recorded review time, plus matching result/cloud state.
2. Preflight and mutation were separately session-bound. A whole-action token,
   current-account and mounted/generation checks now fence every asynchronous
   boundary before dispatch/readback.
3. Confirmations could be entered twice. Confirmation/operation reservations now
   prevent duplicate dialogs and dispatch; cancellation releases the reservation.
4. Notification links ignored result identity. Result references are validated,
   passed to the detail view, and checked against the fresh scoped session before
   results/actions are exposed.

The coordinator also repaired a missing `currentUserId` argument that would have
caused owner monitor-management to fail its existing ownership check.

Focused regressions cover actor mismatch, wrong/missing matching results, changed
account or disposed screen during preflight, duplicate confirmation, lossless IDs,
history isolation, owner review/readback and ordinary farmer navigation.

Coordinator full run in this lane: `flutter test --no-pub --concurrency=2`:
**706 passed / 0 failed**. A final owner-submit reviewer-attribution check and
one additional regression followed; the final combined integration run remains
required. The second independent source review accepted the other repairs within
source-review limits and identified that final attribution check.

## Remaining acceptance gates

Coordinator follow-up on combined integration `b87ae4d`:
`flutter test --no-pub --concurrency=2` **707 passed / 0 failed**;
`dart analyze lib test` **No issues found**. This includes the final owner-submit
reviewer-attribution regression.

- Hosted Auth/JWT/PostgREST/SDK, cross-device same-account/readback and independent
  connection concurrency are not established by local tests.
- Website public config remains absent; reviewed SQL remains outside automatic
  migrations. Deployment needs a separately reviewed backup/preflight/manifest,
  account/record mapping and authorized bounded test plan.
- Hardware monitoring is not implemented by these account changes. Ally's matching
  current firmware/protocol/source package and real Android SPP driver remain
  separate gates. Do not connect/reset/reflash or send commands to the occupied
  incubator to make this account implementation appear integrated.
