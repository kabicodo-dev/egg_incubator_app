# APK V2 — partial testing build

Preparation date: 7 December 2026.
Build: production package identity, debug signing, ARM64, version code 2.
Target: egg incubator (`suopuhgtwyqkpupzvdng`).
Local build and static artifact verification: PASS.
Artifact: `build/app/outputs/flutter-apk/app-debug.apk`, 90,912,986 bytes.
SHA-256: `e262b370c42734ce6a030bec00412120eed8e7094e58d0a7ea6a8cd6e104c1a6`.
Package `com.example.egg_incubator_app`, version `1.0.0`, version code `2`;
label remains `egg_incubator_app`. Android Debug signature verifies and matches
the v1 signer. Minimum SDK 24, target SDK 36. INTERNET permission present.
Exact configured production URL and public key found in compiled kernel; test
project absent; payload-pattern scan found no secret key or JWT credentials.
All five replacement launcher PNGs and adaptive-icon XML are packaged.
This does NOT establish successful install, native visual quality, account login,
hosted record access, ingest or hardware readiness.

## Included source changes

- SmartHatch logo replaces the default Android launcher icon, with adaptive
  icon resources.
- Visual polish for account access, onboarding, Home, History and Species.
- Shared decorative warm backdrop. Existing logic, navigation, validation,
  authorization and data calls remain unchanged. No Google login.
- Local source checks: 707 tests passed; `flutter analyze --no-pub lib test`
  reported no issues. Native visual/install verification remains NOT RUN.

## Not a working integrated incubator release

- Home/History still depend on a hosted workspace RPC not present in the last
  verified preflight. Fresh production inspection is pending; no backend
  changes are deployed by building or installing this APK.
- Missing backend errors are NOT fixed by visual polish. A successful login
  does not prove record access or ownership.
- Invite-monitor access, attributable record saves/readback and approved
  permissions need the reconciled backend and hosted verification.
- Start remains disabled. Saving a request does not establish acceptance,
  physical Start or current Running.
- Ally's exact supplied firmware matches the prior reviewed files. No working
  Start/settings receiver or completed automatic turning is established.
- The firmware upload path does not match Cha's candidate ingest contract.
  Real readings, batch/incubator association, acquisition time and reporting
  interruption warnings are NOT verified end to end.
- No fabricated measurements, running status, hardware acknowledgements or
  historical batches are introduced.
- Protected existing completed batch: id 5, Chicken, 6 eggs incubated,
  4 hatched, 26 October–18 November 2026. Deleted id 4 must not be recreated.
  Installing this APK assigns neither record ownership nor a new batch.

## Separate gates

The database plan must first reconcile fresh production evidence with Cha's
latest reviewed work and Ally's exact firmware, then receive actual shared
review before final SQL. Preparation does not authorize applying SQL.
Any production change or physical test needs its own authorization.

See outside-Git reports in
`C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-verify-20261207\`:
`V2_UI_RECOVERY_REPORT.md`, `V2_ALLY_CAPABILITY_REVIEW.md`, and the pending
`V2_CHA_BACKEND_COMPARISON.md`.
