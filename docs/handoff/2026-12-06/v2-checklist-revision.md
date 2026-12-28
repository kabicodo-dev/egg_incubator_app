# SmartHatch V2 checklist revision — PARTIAL TESTING

Scope: Kath's filled checklist supplied 7 December 2026. Source implementation
and local tests are complete; revised artifact build/static verification PASS.
Package stays `com.example.egg_incubator_app`; intended version code is 3,
newer than the first V2 testing build (2). Debug signing and production public
client configuration remain unchanged.

Artifact size: 90,912,990 bytes.
SHA-256: `5602db4eab033b56f037c1537edaecac9fa9f0e767b9d42a4f00b55b3c582e9c`.
`aapt` verifies package/version code 3 and launcher label SmartHatch.
`apksigner verify` succeeds, with the same Android Debug signer as prior builds.
Compiled-kernel inspection finds the exact configured production URL/public
client key, no test-project reference, and no secret-key/JWT credential payload
patterns. These are static checks, not an on-device/hosted integration result.

## Requested revisions implemented

- Normal installed launcher name is now SmartHatch; logo and test-build
  branding are preserved.
- Removed ordinary account-access AppBar title "Account"; retained Back
  navigation and the separate Admin entry identification.
- Removed the requested bottom sign-in disclaimer. Authorization, validation
  and meaningful failure messages are unchanged.
- Added an independent accessible confirmation-password visibility toggle,
  disabled during submission.
- Moved the existing Sign out widget to the bottom of Profile after Privacy
  Policy, preserving its confirmation, failure and session-clearing behavior.

## Local checks

- Full `flutter test --no-pub`: 714 passed, exit 0.
- `flutter analyze --no-pub lib test`: no issues, exit 0.
- Focused auth lane: 48 tests passed.
- Focused profile lane: 12 tests passed, including 320px/2x text.
- No new phone installation or visual acceptance result yet.

## End-to-end evidence boundary

Kath reported the previous partial build installed, displayed its logo, signed
in and navigated successfully on her Infinix Smart 8; all 21 checklist checks
were marked passed, alongside the three requested revisions. That is evidence
for that prior binary on that phone, NOT a test of this revised binary, hosted
record ownership, an invitation flow, a database save or hardware integration.

This remains a PARTIAL TESTING build:

- No backend changes are applied by this APK. Record-loading errors remain
  unresolved pending verified current production inventory and a coordinated
  reviewed backend plan.
- No admin/owner assignment to Kath's account has run.
- Existing completed batch 5 (Chicken, 6 eggs / 4 hatched, 26 October–18 November
  2026) stays untouched. Deleted batch 4 is not recreated.
- Start stays disabled. Request saved, accepted, controller-started and current
  Running remain different evidence claims.
- Supplied Uno/ESP32 firmware is not proof of installed-image matching,
  completed turning, safe fault handling, a Start/settings receiver or working
  batch-scoped cloud sensor uploads.
- Real readings, clock/freshness, warnings, device credentials, atomic ingest
  and physical-incubator exclusion require coordinated implementation and
  separately authorized end-to-end tests.
- Cha's attached design is review input, not approved SQL/contract or an
  accepted credential/safety risk. The old rollout packet remains withdrawn.

No hosted change, account provisioning, deployment, firmware operation or
physical test is authorized or executed by this local revision.
