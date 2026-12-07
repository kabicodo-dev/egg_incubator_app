# Flutter account/shared-access integration — local verification

Recovered the interrupted shared-routing lane's uncommitted work on
`sol/flutter-combined-tests-20261202`, based on integrated `ad556fd`.
Original checkout and unrelated generated registrants are untouched.

## Changes

- Direct Active/History entry points resolve account scope before exposing owner
  completion controls. A monitor cannot obtain owner controls by constructing a
  screen or calling the finish dialog directly.
- Completion uses the shared result RPC with bounds/state validation and matching
  stored readback, not a legacy session PATCH. The dialog stays beneath AuthGate's
  private navigator so session loss removes it.
- Unlinked global settings and telemetry fail closed. This does not implement
  the new batch-settings draft or source-authorized readings ingestion.
- Legacy REST fixtures now supply explicit verified owner identities and known
  owned IDs. Negative tests still check stranger/monitor denial, scoped requests,
  no global telemetry fallback and no direct completion writes. Fixture JWTs are
  not cryptographically verified identities or hosted RLS evidence.
- Accessibility completion-form fixtures now wait for scoped ownership lookup;
  the filter action is scrolled into view rather than ignoring missed taps.

## Results

- Interrupted full run: 639 passed, 3 failed (completion accessibility fixtures).
- Focused rerun:
  `flutter test --no-pub test/k10_accessibility_audit_test.dart --plain-name 'record completion-form'`
  — **3 passed**.
- Full rerun: `flutter test --no-pub --concurrency=2`
  — **642 passed, 0 failed** (`combined-pass2-test.log`, 4m50s).
- Final `dart analyze lib test` — **No issues found**
  (`combined-final-analyze.log`), after two brace-style corrections.

Logs are local execution evidence, not committed artifacts. Final coordinator
tree acceptance remains separate from this tested worktree; no production merge
or deployment is implied. Hosted email/Auth/RLS, native devices, physical hardware
and independently connected cloud behavior are **NOT RUN**.
