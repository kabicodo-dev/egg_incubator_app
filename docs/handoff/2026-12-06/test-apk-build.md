# Real Flutter TEST APK preparation — 2026-12-06

Source base: `feb6b7a26e33d9c5cb01aff376a529ab8496e140`;
branch `work/test-apk-20261206`. This is the real-account Flutter source,
not an HTML/WebView simulator. No hosted requests, device operations, publication,
downloads or installations were performed by this lane.

## Result: BLOCKED — no APK yet (toolchain provisioning in progress)

Cached Flutter 3.47.3 / Dart 3.13.3 and Gradle 9.3.1 configure the Android
project offline. The build previously failed before packaging:

```
[CXX1101] NDK at C:\Users\ACER\AppData\Local\Android\sdk\ndk\28.2.13676358
did not have a source.properties file
```

**Provisioning state (2026-12-07):** the broken 0-byte NDK stub was removed, and
`platforms/android-36`, `cmake/3.22.1` and `build-tools/36.0.0` are now
installed and verified. **NDK 28.2.13676358 is still downloading** (the Google
endpoint stalls; a resumable transfer with stall detection is in progress).
Until it lands, `assembleDebug` cannot run. No APK exists yet.

Removing the NDK setting or substituting old APKs would not establish a valid
build.

## Changes ready for review

- Opt-in Gradle property `smarthatchTestBuild=true` adds `.test` to each build
  type's application ID and `-TEST` to its version name, and sets launcher label
  `SmartHatch TEST`.
- Intended package: `com.example.egg_incubator_app.test`, distinct from the
  unchanged normal identity `com.example.egg_incubator_app`.
- Main manifest now explicitly includes Internet access, required by real Auth
  in release as well as debug builds. No Bluetooth/location/storage permissions
  were added; Classic SPP is still a seam, not working hardware integration.
- No signing identity was changed: existing debug signing is test-only; the
  existing release configuration also uses the debug key, not a production
  signing arrangement.
- Default version remains `1.0.0+1`; expected test version `1.0.0-TEST`, code 1.
  Actual merged APK identity/version/permissions/signature/hash are **NOT VERIFIED**
  because there is no artifact.

## Configuration boundary

No `.env` or previous test configuration was read or borrowed. Main startup
requires build-time `SUPABASE_URL` and `SUPABASE_ANON_KEY`, checks the main
project target and fails closed before initializing Supabase if configuration
is missing. No reviewed main public key was available. A missing-key build
would show the configuration screen and **cannot sign in**.

The first failed offline attempt contained a manually encoded, mistyped URL
(`suopuhkt...` rather than `suopuhgt...`); it produced no APK. Do not reuse that
literal. Generate the definition from the canonical URL as shown below.
Only a reviewed publishable/anon client key may be supplied later; never a
service-role/privileged key. Keep any key-containing build input outside Git.

## Commands and local results

- `flutter pub get --offline`: PASS, dependencies resolved from local cache.
- `flutter test --no-pub test/supabase_config_test.dart test/test_backend_configuration_test.dart`:
  PASS, **40 tests**.
- `android\gradlew.bat ...`: NOT RUN — wrapper script is absent in this checkout.
- Cached Gradle executable with `--offline --no-daemon`,
  `-PsmarthatchTestBuild=true -Ptarget=lib/main.dart`,
  `-Ptarget-platform=android-arm64`, a URL-only `-Pdart-defines=...`,
  and `assembleDebug`: FAILED, CXX1101 above.

Reattempt after the NDK finishes downloading, from this worktree's `android/`.
The dart-defines are **generated and round-trip verified** outside the
repository at
`C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-defines-20261207\`
(`build-dart-defines.ps1` writes `dart-defines.txt`; both values are decoded
back and compared, and the target host is re-checked against
`isMainAccountProject()`). Regenerate rather than retyping — a previous attempt
failed on a hand-typed URL. Never commit that directory.

```powershell
$env:CI = 'true'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$dartDefines = Get-Content 'C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-apk-defines-20261207\dart-defines.txt' -Raw
& 'C:\Users\ACER\.gradle\wrapper\dists\gradle-9.3.1-all\9ot9r568e8zfvvd4mn8rbu1j0\gradle-9.3.1\bin\gradle.bat' `
  --offline --no-daemon -PsmarthatchTestBuild=true `
  -Ptarget=lib/main.dart -Ptarget-platform=android-arm64 `
  "-Pdart-defines=$dartDefines" assembleDebug
```

`-Pdart-defines` takes **base64-encoded `NAME=value` pairs joined by commas** —
that is what `dart-defines.txt` already contains. Passing raw text instead
produces a missing-config build that cannot sign in.

Both definitions must be present: `SupabaseConfig.fromEnvironment()` reads
`SUPABASE_URL` and `SUPABASE_ANON_KEY`; `main.dart` rejects anything failing
`isMainAccountProject()` (host must equal `suopuhgtwyqkpupzvdng.supabase.co`,
HTTPS, no userinfo/query/fragment/port, empty path); and the key reaches
`Supabase.initialize(publishableKey:)`, so only a publishable/anon client key is
acceptable — never a service-role or privileged key.

After a successful build, inspect the APK with local `aapt dump badging`,
`aapt dump permissions`, `apksigner verify --print-certs`, and
`Get-FileHash -Algorithm SHA256` before any approved distribution. Confirm
the resolved target/defines privately without echoing credentials.

Native installation/runtime, actual sign-in, hosted schema/RLS behavior and all
hardware tests are NOT RUN. No hardware-readiness claim follows from packaging.
