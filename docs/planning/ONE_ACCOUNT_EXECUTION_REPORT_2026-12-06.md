# One-account execution report — 2026-12-06

## Outcome and limits

Website, backend and recovered Android account/data work are now on the same local
integration branch through `b87ae4d`. Nothing was pushed, merged, deployed,
assigned to a hosted account or connected to hardware. The original dirty
`C:\egg_incubator_app` checkout remains preserved.

This advances the local account/data slice. It does **not** complete the entire
consolidated backlog or establish hosted/native/hardware readiness.

## Delivered

- One explicitly bound main-project account client; separate Admin sign in is
  navigation intent, not a second account store or privilege grant.
- Server-derived own-incubation administration; monitor/unassigned accounts do not
  gain owner tools from the chosen entry, metadata or local storage.
- Exact workspace/session models and ordinary Android Home/History/detail routing,
  including canonical string IDs and no legacy/global fallback after exact-read
  failure. Existing farmer UI and explicit legacy component test coverage remain.
- Provisional manual results and owner approval/disapproval with confirmation,
  matching persisted readback, submitter/reviewer attribution and whole-operation
  account/disposal fencing. Duplicate confirmations/dispatch are reserved.
- Notification-to-matching-result navigation, invitations/acceptance and persistent
  recipient-scoped notifications.
- Owner-only durable access history via a sanitized versioned read contract; no
  raw audit payload/email leakage or invented historical/physical events.
- Website privacy/notification/history isolation and narrow-layout corrections.
  Simulator accounts/history remain separate testing artifacts, never uploaded.

## Coordination and recovery

Backend commit `8cdd234` integrated as `8306602`; website `6f29fdd` as `0c78f51`.
Coordinator integration probes/layout repair are `1fd0f4f`, `c9101f2`, `0c6821e`.
The Android child stopped at the AI provider usage limit; its saved edits were
recovered, reviewed and repaired by the coordinator, committed as `76048c4` and
integrated as `b87ae4d`.

The interrupted Android full run had 687 passes and 13 failures. A coordinator
recovery run later passed 706 tests; one final reviewer-attribution guard and
regression were then added. Neither failed/partial run is reported as final
acceptance. See the final combined evidence below.

Independent read-only reviewers identified four Android safety blockers and the
last owner-submit attribution gap; these were repaired, not dismissed to make
tests pass. Backend/website reviews found no additional actionable defects within
their source-review limits.

## Verification

| Check | Exact boundary / result |
| --- | --- |
| `flutter test --no-pub --concurrency=2` on combined tree `b87ae4d` | **707 passed / 0 failed** |
| `dart analyze lib test` on combined tree | **No issues found** |
| `node --test design-concepts/smarthatch/*.test.cjs` on combined tree | **117 passed / 0 failed** |
| `python -B design-concepts/smarthatch/static-readiness.test.py` on combined tree | **5 passed** |
| Backend static suite | **22 passed / 0 failed**, coordinator rerun after backend integration |
| Disposable PostgreSQL/WASM runner | All **11 SQL files passed**, coordinator rerun; sequential only |
| SQL → actual browser presentation port/controller probe | **Passed again on combined tree**: owner/monitor scope, notification review/readback, sanitized history, exact IDs, targets and invitation/revocation |
| Five existing mock/loopback boundary suites | **110 passed / 0 failed**, coordinator rerun |
| Loopback browser layout | Six synthetic owner-detail/notification iframe checks at 320/768/1440 px passed after fixing 320 px navigation overflow; no console errors |

The local browser still refuses real account access because public config is null
and CSP denies backend connections. A failed initial browser connection attempt
recovered later; it was not a hosted request or security bypass.

## Still not ready to certify

- Hosted backup/schema reconciliation, reviewed execution manifest, approved Auth/
  email settings and public configuration; actual same-account cross-device
  acceptance. Callback/recovery remains deferred.
- Attributable handling of unowned session 4, if that record is included in later
  tests. No ownership is inferred or assigned.
- Native/device/APK behavior and independently connected PostgreSQL concurrency.
- Inviting/removing monitors through legacy integer-only Android management UI for
  IDs beyond the safe conversion range remains explicitly unavailable; IDs are
  preserved exactly for reads/results/history instead of rounded.
- Matching current Ally firmware/protocol/source package, actual Android SPP driver,
  trusted source/session/time mapping and separately authorized safe hardware
  procedure. The occupied standalone incubator was not disturbed.

Next reviewable gate: [next test readiness](NEXT_TEST_READINESS_2026-12-06.md).
Do not convert the desired test date into deployment or physical-operation consent.
