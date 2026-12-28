# Real Flutter TEST APK preparation — 2026-12-06 (updated 2026-12-07)

Source base: `feb6b7a26e33d9c5cb01aff376a529ab8496e140`;
branch `work/test-apk-20261206`. This is the real-account Flutter source,
not an HTML/WebView simulator. No hosted requests, device operations, publication,
downloads or installations were performed by this lane.

## Result: APK build IN PROGRESS — blocked on network at time of writing

Checked read-only at time of writing:
`android\app\build\outputs\apk\debug\app-debug.apk` does **not** exist yet, so
there is no artifact to verify. The build reaches native compilation (NDK is
provisioned, see below) but the build environment has severe network flakiness
(TLS handshake resets and ~100–200 KB/s to `dl.google.com`,
`repo.maven.apache.org` and `pub.dev`). The full Gradle retry hardening and jar
pre-fetch described below were added to push through it; the build is expected
to complete once the remaining downloads land. Verification results are
**pending** — do not treat any APK as verified until `verify.ps1` output is
recorded.

Earlier this same worktree was blocked before packaging by:

```
[CXX1101] NDK at C:\Users\ACER\AppData\Local\Android\sdk\ndk\28.2.13676358
did not have a source.properties file
```

That was a broken 0-byte NDK stub; it has been removed and the toolchain
provisioned (next section). Removing the NDK setting or substituting old APKs
would not establish a valid build.

## Local provisioning prerequisites (all verified 2026-12-07)

These are **local machine state, not repository changes**. A fresh clone or a
`flutter pub get` re-download can undo some of them.

1. **Android SDK components** (installed and verified):
   NDK `28.2.13676358`, `platforms/android-36` (the build also auto-installs
   `android-34`), `build-tools/36.0.0`, `cmake/3.22.1`.
2. **`jcenter()` patch (Pub cache, local-only):**
   `C:\Users\ACER\AppData\Local\Pub\Cache\hosted\pub.dev\flutter_libserialport-0.6.0\android\build.gradle`
   — both `jcenter()` calls replaced with `mavenCentral()`. `jcenter()` was
   removed in Gradle 9, so without this the build fails with
   `Could not find method jcenter()`. This file is in the Pub cache, **not in
   any repository**. A `flutter pub get` that re-downloads the package reverts
   it — re-apply the patch if that error reappears.
3. **Gradle retry hardening (user-level, not in any repo):**
   `C:\Users\ACER\.gradle\gradle.properties` — `max.retries=15` plus longer
   socket/HTTP timeouts, to survive the flaky network to Google/Maven Central.
   Six jars kept failing and are pre-fetched with curl into Gradle's
   `files-2.1` store by
   `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-verify-20261207\fetch-missing-jars.ps1`:
   `kotlinx-coroutines-android-1.7.1`, `kotlinx-coroutines-core-jvm-1.7.1`,
   `kotlin-stdlib-jdk8-1.8.20`, `kotlin-stdlib-jdk7-1.8.20`,
   `kotlin-stdlib-2.4.0`, `jspecify-1.0.0`.
4. **Offline Pub fallback:** if `flutter build` fails with exit 69
   `Failed to update packages`, run `flutter pub get --offline` (verified exit 0)
   to restore package resolution from the local cache without network.

## Primary working build command (production identity)

The raw-Gradle invocation failed twice and is **no longer the primary path**:

- attempt 1: `flutter_libserialport-0.6.0` called the removed `jcenter()`
  method under Gradle 9 (fixed by provisioning step 2);
- attempt 2: a task-parsing error `Task '.dart' not found`, caused by shell
  argument mangling when passing `-Pdart-defines` through `gradle.bat`.

The working path is the Flutter CLI, run from this worktree's root:

```powershell
$env:CI = 'true'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
flutter build apk --debug --target-platform android-arm64 `
  --dart-define-from-file 'C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-defines-20261207\dart-defines.json'
```

Notes:

- The JSON (outside the repo, **never committed**) has keys `SUPABASE_URL` and
  `SUPABASE_ANON_KEY`. It was validated to byte-match the round-trip-verified
  `dart-defines.txt` in the same folder
  (`C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-defines-20261207\`;
  `build-dart-defines.ps1` regenerates it — regenerate rather than retyping, a
  hand-typed URL already caused one failure). Never commit that directory.
- This build carries **no** `-PsmarthatchTestBuild` flag, so it is a
  **production-identity** build: package `com.example.egg_incubator_app`
  (no `.test` suffix) and the normal launcher label. The opt-in test identity
  described below still exists in Gradle but is not used by this command.
- `--dart-define-from-file` replaces the raw `-Pdart-defines=` base64 blob that
  the shell kept mangling.

## Configuration boundary

No `.env` or previous test configuration was read or borrowed. Main startup
requires build-time `SUPABASE_URL` and `SUPABASE_ANON_KEY`, checks the main
project target and fails closed before initializing Supabase if configuration
is missing. No reviewed main public key was available. A missing-key build
would show the configuration screen and **cannot sign in**.

The first failed offline attempt contained a manually encoded, mistyped URL
(`suopuhkt...` rather than `suopuhgt...`); it produced no APK. Do not reuse that
literal. Generate the definition from the canonical URL as shown above.
Only a reviewed publishable/anon client key may be supplied later; never a
service-role/privileged key. Keep any key-containing build input outside Git.

Both definitions must be present: `SupabaseConfig.fromEnvironment()` reads
`SUPABASE_URL` and `SUPABASE_ANON_KEY`; `main.dart` rejects anything failing
`isMainAccountProject()` (host must equal `suopuhgtwyqkpupzvdng.supabase.co`,
HTTPS, no userinfo/query/fragment/port, empty path); and the key reaches
`Supabase.initialize(publishableKey:)`, so only a publishable/anon client key is
acceptable — never a service-role or privileged key.

## Changes ready for review

- Opt-in Gradle property `smarthatchTestBuild=true` adds `.test` to each build
  type's application ID and `-TEST` to its version name, and sets launcher label
  `SmartHatch TEST`.
- Intended test package: `com.example.egg_incubator_app.test`, distinct from
  the unchanged normal identity `com.example.egg_incubator_app` (the latter is
  what the current primary build produces).
- Main manifest now explicitly includes Internet access, required by real Auth
  in release as well as debug builds. No Bluetooth/location/storage permissions
  were added; Classic SPP is still a seam, not working hardware integration.
- No signing identity was changed: existing debug signing is test-only; the
  existing release configuration also uses the debug key, not a production
  signing arrangement.
- Default version remains `1.0.0+1`; expected test version `1.0.0-TEST`, code 1.
  Actual merged APK identity/version/permissions/signature/hash are **NOT
  VERIFIED** because there is no artifact yet.

## Commands and local results

- `flutter pub get --offline`: PASS, exit 0, dependencies resolved from local
  cache (use as the fallback for network-induced resolution failures).
- `flutter test --no-pub test/supabase_config_test.dart test/test_backend_configuration_test.dart`:
  PASS, **40 tests**.
- Broader gate recorded 2026-12-07: **707/707 tests, 0 analyze errors** —
  see `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-verify-20261207\TEST_GATE_2026-12-07.md`
  and `LOGIN_CHECK_2026-12-07.md`.
- `android\gradlew.bat ...`: NOT RUN — wrapper script is absent in this checkout.
- Raw cached-Gradle `assembleDebug` (with `--offline`, `-PsmarthatchTestBuild`,
  `-Pdart-defines`): FAILED twice — first `jcenter()` (FIX 1 above), then
  `Task '.dart' not found` from shell argument mangling. Abandoned in favour of
  `flutter build apk` (FIX 2 / primary path above).
- `flutter build apk --debug ...`: IN PROGRESS at time of writing; no APK
  artifact yet (network blocked).

## After a successful build — verification

Verification tooling is staged in
`C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-verify-20261207\`:

- `verify.ps1` — `aapt dump badging`, `aapt dump permissions`,
  `apksigner verify --print-certs`, `Get-FileHash -Algorithm SHA256`.
  **It asserts the TEST identity**; the current build is production-identity,
  so its identity checks will report the production package/label instead —
  interpret accordingly, do not treat that as a failure of the build.
- `verify-target.ps1` — host string check against the expected main-account
  host.
- `probe-connectivity.ps1` — network reachability probe.

Confirm the resolved target/defines privately without echoing credentials.
Inspect the APK with the above before any approved distribution.

Native installation/runtime, actual sign-in, hosted schema/RLS behavior and all
hardware tests are NOT RUN. No hardware-readiness claim follows from packaging.
