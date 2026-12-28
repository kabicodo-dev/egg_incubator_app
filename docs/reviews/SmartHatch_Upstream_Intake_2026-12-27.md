# SmartHatch upstream intake and readiness review

## Scope and evidence

- User requests: read `J-Akiru5/SmartHatch`, bring its updates into the local
  `kabicodo-dev/egg_incubator_app` repository, and identify remaining firmware
  and software gaps.
- User clarification, 2026-12-27: this effort uses **smarthatch-test** only;
  the main **egg incubator** database has not been touched for this effort.
  This clarification is not permission to deploy migrations or operate hardware.
- No hosted database access, writes, deployment, device connection, flashing,
  reset, actuator commands, commit or push was performed in this review.
- Upstream inspected revision: `46351aaad89eaccd13917c247b272334b0d1c817`.
  Its README labels itself a 2026-12-28 snapshot, later than this session's
  environment date. Treat that as the author's snapshot label, not independently
  established chronology.
- Original local branch: `feature/kath-k03a-species-details`, HEAD `dc83744`.
  Extensive modified/untracked local work must be preserved.

## README contents

The README covers the Flutter app, TEST Supabase schema/functions, Uno/ESP32
firmware variants, Windows toolchain, local secret/configuration handling,
TEST APK builds, provisioning, a laptop-based telemetry bridge, UART/API
contracts, hardware constraints, collaboration rules and proprietary licensing.

It reports TEST `sensor-ingest` v2 and `device-settings` deployments, TEST batch
13, ESP32 provisioning, stable Uno firmware, newer settings screens, UTC date
parsing and cloud-card refresh. These are upstream-reported hosted/physical facts;
this intake does not independently reproduce them.

It also reports a non-working Uno-to-ESP32 receive path (`lines=0`), reliance on
a USB/laptop bench bridge, no deployed `shared_get_workspace`/`shared_get_session`
on TEST, and a disabled app Start action.

## Source-confirmed firmware findings

Paths below refer to the pinned upstream revision, not the old local Arduino
directories or an independently identified physical image.

### Critical: sensor-failure behavior

- `docs/firmware/arduino-v20-stable/src/main.cpp`, `readTemperature()`:
  failed DHT22 reads explicitly energize the bulb relay and set
  `incubatorBulbIsON = true`. The header says sensor error turns it OFF;
  actual executable code contradicts that comment.
- `docs/firmware/arduino-smarthatch/src/main.cpp:67,71` sets
  `FAULT_KEEP_BULB_HUMIDIFIER_ON = true` and
  `FORCE_HUMIDIFIER_FAN_ON = true`, despite comments describing disabled
  bench overrides. `enterSensorFault()` energizes loads under those flags,
  and `setup()` energizes them at boot.
- These are TEST firmware findings, not claims about the production database.
  They still block treating the source as safe for unattended powered operation.
  Require owner-reviewed fail-safe behavior, regression checks and independent
  overtemperature protection before separately authorized physical verification.

### Stable Uno functionality is incomplete

- Servo initialization/helper exists, but no automatic turning schedule.
- `CHICKEN D1/21` is a literal LCD label, not a calculated live incubation day.
  A TEST database batch can legitimately be Chicken/Day 1, but this literal will
  not advance by itself.
- Stable control uses fixed temperature thresholds (37.0/39.0 in actual constants)
  and timed humidification, not application-selected species settings and
  humidity feedback. Comments contain different thresholds.
- Stable UART accepts RTC messages but does not implement the advanced CFG
  settings/acknowledgment path.
- The advanced variant contains CFG validation, persistence and turning logic:
  these features are not wholly absent from the repository, but are not the
  README-reported final flashed variant and have unsafe override defaults above.

### ESP32 reliability limitations

- The README-reported UART failure requires physical diagnosis, not merely adding
  Flutter code. Do not change wiring or open ports under this source review.
- `docs/firmware/esp32-smarthatch-v2/src/ingest.cpp` documents a bounded,
  RAM-only sample queue; overflow drops the oldest sample and reset loses pending
  samples. Durable buffering is needed if lossless offline history is required.
- Keep sensor fault/unavailable states explicit and do not substitute target
  values or receipt timestamps for actual measurements.

## Software and integration gaps

1. Preserve and reconcile this checkout's uncommitted work before making the
   imported snapshot the normal development checkout.
2. Complete an explicitly authorized app-to-controller lifecycle path if app
   species selection/Start/settings are required. A cloud Start RPC or settings
   save is not proof the controller started or applied settings. Retain disabled
   Start until matching authorization, identity, acknowledgments and observed
   controller state are implemented and verified.
3. Verify settings end-to-end against one selected Uno image. ESP32 settings
   polling and app settings UI do not make stable Uno accept CFG.
4. Verify the intended shared-access backend on TEST. Upstream contains frontend
   and migration work, but its README reports missing workspace/session RPCs on
   TEST and legacy fallback. Owner/monitor isolation and result approval need
   executable server-side authorization tests, not just hidden UI controls.
5. Verify notification delivery and condition/error policy end-to-end; a
   Notifications screen is not proof of device-fault alerts or background delivery.
6. Produce a reproducible Android build. Upstream documents dependency-cache
   patches and AGP compatibility workarounds; a clean machine should not depend
   on undocumented local package-cache edits.
7. Run integration checks on TEST for genuine sensor acquisition, batch-scoped
   ingest, correct freshness/time handling, app refresh, account isolation,
   settings application, turning/lockdown and recovery. Separately authorize
   physical tests. No production rollout is part of this request.

## Local verification

- Original checkout: `dart analyze lib test` — PASS, no issues found.
- Original checkout: focused Flutter test invocation:
  `flutter test --no-pub test/account_auth_service_test.dart test/current_batch_overview_test.dart test/shared_incubation_access_service_test.dart`.
  PASS: 76 tests.
- Upstream firmware builds, upstream Flutter tests, hosted backend verification,
  Android device tests and physical tests: NOT RUN at initial report creation.

## Completed local import

- Fetched upstream `main` into `refs/remotes/smarthatch/main`.
- Created local branch `integration/smarthatch-snapshot-20261227` at
  `46351aaad89eaccd13917c247b272334b0d1c817`.
- Checked out all 1,344 tracked snapshot files in the linked worktree
  `C:\egg_incubator_app-smarthatch-update`.
- Verified the worktree is clean and its `origin` remains
  `https://github.com/kabicodo-dev/egg_incubator_app.git`.
- `git merge-base dc83744 46351aa` finds no shared ancestor. Upstream is a
  single initial snapshot, not a normal fast-forward update of this repository.
  The imported branch preserves that upstream snapshot; it does **not** yet
  contain or reconcile the original branch history/uncommitted work.
- Original working folder and branch were not switched or overwritten. This
  report is the only intentional source-tree addition made there by this review.
- No commit was created and no branch was pushed. A reviewed integration of
  overlapping local changes is still required before replacing the normal
  checkout or publishing an update to GitHub.

## Follow-up: applied directly to the requested working folder

The user subsequently requested just applying the updates in the original
folder, leaving hardware trials to the team.

- Applied the pinned upstream snapshot to `C:\egg_incubator_app` as a
  working-tree overlay. All 1,344 upstream tracked files were verified
  byte-for-byte against the clean imported worktree.
- Replaced 186 existing files, with verified backups of their previous bytes;
  added 984 files. Other upstream files already matched.
- Backup directory:
  `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-before-update-20261227-212343`.
  Includes replaced files, original status, index/working-tree patches and a
  manifest identifying added/replaced paths.
- Extra local files and ignored local configuration were preserved. This is
  not a deletion-based mirror or a merge of unrelated Git histories.
- Original branch and index remain unchanged. Changes are local/uncommitted;
  nothing was pushed to either GitHub repository.
- No database or hardware operation was performed. No functional modifications
  were made to the upstream code, including its unsafe firmware defaults.
- Verification is source-copy integrity only. The earlier analysis/76-test PASS
  describes the pre-update checkout, not the newly applied snapshot.

## GitHub publication preparation

The user explicitly requested a PR and merge so teammates can pull the updates.

- Prepared branch `sync/smarthatch-upstream-20261227` from current
  `origin/main` (`1703c02`), preserving this repository's commit ancestry.
  The snapshot's unrelated initial commit is not force-merged or force-pushed.
- Included upstream source and this intake review, not unrelated uncommitted
  media, alternate design concepts, local configuration or extra draft migrations
  in the original working folder.
- Preserved existing `main`-only files. Preserved the full existing backend
  working guide with an additive current-route/TEST-only precedence note,
  rather than replacing it with upstream's shortened draft.
- Added a prominent README warning about both Uno variants' unsafe defaults.
  Firmware functionality is unchanged by publication preparation.
- Reviewed both Actions workflows: CI analyzes/tests app code; Pages deployment
  remains manual (`workflow_dispatch`). No automatic database deployment exists
  in these workflows.
- Scanned 1,344 upstream files and 6 ZIP archives for private-key markers,
  GitHub/Supabase secret-token patterns, credential literals and embedded
  Supabase anon/service-role JWTs: no matches. This is a scoped pattern scan,
  not a comprehensive security certification. No upstream file exceeded 50 MB.
- PR worktree: `flutter pub get` — PASS.
- PR worktree: `dart analyze lib test` — PASS, no issues.
- PR worktree:
  `node --test --test-timeout=15000 test/integration/int_imp_01.test.cjs test/backend/bridge_sync_http_test.mjs test/backend/bridge_monitoring_test.mjs test/backend/architecture_alignment_test.mjs test/backend/monitoring_boundary_test.mjs`
  — PASS, 110 tests; local fixtures/loopback only.
- PR worktree: `flutter test --no-pub --reporter expanded` — the initial invocation
  hit its 120-second process limit (89 tests passed before termination; no full
  suite PASS). Restarted with a 30-minute process limit: **986 passed, 2 failed**.
  Both failures were in `direct_incubation_access_test.dart`: monitor/unassigned
  direct routes requested `shared_get_batch_settings` before owner access was
  confirmed. The integration fix defers that settings read until the scoped
  session explicitly resolves to owner.
- Post-fix focused run:
  `flutter test --no-pub test/incubation_settings_card_test.dart test/incubation_settings_screen_test.dart test/cloud_monitoring_readings_test.dart test/active_batch_finish_test.dart`
  — PASS, 58 tests.
- Post-fix delegated regression run:
  `flutter test --no-pub test/direct_incubation_access_test.dart`
  — PASS, 6 tests, including a new delayed-owner-confirmation case. Monitor and
  unassigned routes still reject settings reads; only exact owner-scoped read RPCs
  are permitted by the owner regression. Final-head full GitHub CI remains the
  merge gate; no new complete local-suite PASS is claimed by focused reruns.
- Kath explicitly requested parallel coding and clarified current responsibility:
  Kath and Cha handle all coding including firmware/hardware. Maintained guidance
  records OWN-20261227, preserving historical attribution. Cha's update and
  TEST-only handoff is `docs/handoff/2026-12-27/cha-update-and-test-handoff.md`.
- Android builds, firmware compiles, hosted TEST verification and physical tests:
  NOT RUN for this publication. Neither hosted database was accessed.
- `git diff --cached --check` reports inherited whitespace in imported historical
  records and CRLF warnings on all lines of
  `20261107120000_shared_incubation_access.sql`. Upstream explicitly marks that
  migration `-text` in `.gitattributes` to preserve its supplied bytes; historical
  files/migration were not rewritten merely to silence whitespace warnings.
- Published PR [#89](https://github.com/kabicodo-dev/egg_incubator_app/pull/89).
  GitHub checks revealed a separate Vercel integration, beyond the two Actions
  workflows; it automatically created a preview. After being asked about the
  live-site side effect, the user explicitly chose **Allow website update**.
  The existing integration may therefore update the website on merge after CI
  passes. No manual deployment command was run. Database/hardware scope is
  unchanged. This authorization is also recorded as PUB-20261227 in the decision
  register; deployment success must be verified separately.
