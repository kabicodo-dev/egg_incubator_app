# Cha — update and test handoff (2026-12-27)

**Later source update:** PR #89 is merged. The source-fix follow-up, PR
[#90](https://github.com/kabicodo-dev/egg_incubator_app/pull/90), corrects the
heater/fault overrides described in the initial handoff below. Check its merge
status before expecting those fixes on `main`; use the current README and
[verification record](../../hardware/2026-12-27-uno-failsafe-verification.md) for
current source/test status. Historical warnings below are not claims that the
corrected source has been flashed or physically cleared.

PR [#89](https://github.com/kabicodo-dev/egg_incubator_app/pull/89) is currently
**pending merge**. Wait for confirmed merge before pulling `main`; a successful
pull before merge does not include the PR. Kath states that she and Cha now do
all coding, including firmware/hardware work. Ally is not the current
working/approval contact; preserve her prior programming and dated reports.
No division of duties or Cha personal acceptance is inferred.

## Update a clean teammate checkout

Run from your `kabicodo-dev/egg_incubator_app` checkout:

```powershell
git status --short --branch
git fetch origin
git switch main
git pull --ff-only origin main
flutter pub get
dart analyze lib test
```

If status shows local changes, stop and preserve them on your own branch or
through an agreed backup/stash workflow before switching. Do not reset, force,
discard files or overwrite local work. If fast-forward fails, stop and reconcile
the divergence rather than forcing it. These are teammate commands, not a claim
that they have been run or passed here.

## Optional local TEST APK build

Use a privately supplied, gitignored `.env.test` containing only TEST client
configuration, verified to target **smarthatch-test**, never production or
privileged/device credentials. Do not share credential values in chat or commits.
For the README's documented Android toolchain, temporarily enable
`smarthatchTestBuild=true` in your user Gradle properties (preserve existing
contents and restore the prior setting afterward), then:

```powershell
flutter build apk --debug --build-number 25 `
  --android-skip-build-dependency-validation `
  --dart-define-from-file=.env.test `
  --dart-define=SMARTHATCH_ALLOW_TEST_TARGET=true
```

See README §3.3 for native/Gradle prerequisites and known fresh-machine build
limitations. Building is not permission to install/run against hosted data or
operate hardware. No hosted verification or physical PASS is claimed here.

## Before any hardware validation

**Powered testing is BLOCKED:** stable Uno turns the heater ON when DHT22
reading fails; advanced Uno has `FAULT_KEEP_BULB_HUMIDIFIER_ON=true` and
`FORCE_HUMIDIFIER_FAN_ON=true`, enabling loads at boot/on faults. Review and
correct the source/fail-safe behavior first, with regression evidence and the
outstanding independent overtemperature protection and power-arrangement review,
before separately scoped, supervised bench validation.

Upstream reports the Uno/ESP32 UART path is broken (`lines=0`); that report and
its bench-bridge results are not newly verified integration evidence. App Start
remains disabled. Actual readings are not profile targets; unavailable/fault or
stale readings must stay explicit, not replaced with invented measurements.

Kath says the user will handle hardware testing. This is **not agent
authorization** for device connection, serial opening, reset, flashing, wiring,
powered tests or actuator commands. No such procedures are included here.
Production **egg incubator** is out of scope; local checks/source publication
grant no TEST database writes, deployment or new physical clearance. See the
[intake review](../../reviews/SmartHatch_Upstream_Intake_2026-12-27.md) and
[OWN-20261227](../../instructions/DECISIONS.md#own-20261227--current-coding-and-firmwarehardware-contacts).
