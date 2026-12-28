# Real Flutter APK and hardware readiness — execution record

Date: 2026-11-06. Checkout: `C:/egg_incubator_app`, branch
`feature/kath-k03a-species-details`. This is an execution/status record, not a new
instruction authority, deployed release or physical readiness certification.

## Request and boundaries

Kath requested execution of the real Flutter/Supabase/APK/hardware steps while
continuing her frontend revisions. Preserve the existing dirty working tree;
do not replace screens, merge unreviewed PRs or operate the occupied incubator.
Kath subsequently allowed Android tool downloads. The initial backend-target
question was unanswered; Kath later clarified the test/final project split and
supplied the test project's dashboard URL, recorded below. This selects the
development target, not blanket authorization for hosted writes or schema changes.

## Confirmed Supabase development target

- Name supplied by Kath: **smarthatch-test** (testing only).
- Public project reference supplied in her dashboard URL: `zbwntspdecngnicllwlw`.
- Corresponding standard project API URL: `https://zbwntspdecngnicllwlw.supabase.co`.
- The separate **egg incubator** project is final/production and must remain
  untouched by this development task. Its project reference is not inferred here.
- Identification comes from Kath's supplied URL, not a hosted project/account
  inspection. No successful Auth connection, email delivery, RLS verification,
  account creation or database operation is established by this record.
- No existing `.env` target/key was assumed to match this reference or changed.
  Test client configuration and exact allowed hosted operations remain to be
  established locally without exposing credentials. Do not ask Kath to paste
  passwords, access tokens or service-role keys.

## Status by milestone

| Milestone | Inspected state / result | Remaining gate |
| --- | --- | --- |
| Email/password signup and login | UI-independent service plus a separate, test-only launcher reusing the account form; combined focused configuration/client/form/service suite: 60 local tests pass | Normal startup still unchanged; hosted email confirmation, callbacks, logout and assigned-record access remain unverified/unimplemented |
| Account-to-record access | Test target confirmed as smarthatch-test / zbwntspdecngnicllwlw; existing service still uses legacy queries; no new assignment/schema is invented | Configure the approved test client and review adopted mapping/RLS before scoped operations |
| Android release internet access | Added `android.permission.INTERNET` to the main manifest | Does not add Bluetooth, establish server access or change cloud policies |
| Android build prerequisites | Stable command-line tools 23.0.0 installed with official archive checksum verification; Android CLI bootstrap/help completed | SDK 36/NDK installation PAUSED: their current official SDK license hash is not in the local acceptance file; Kath must personally review/accept terms. No new license accepted by this execution |
| Real Flutter development APK | Not built/installed by this change | Prerequisites, backend configuration/bootstrap and native dependencies must be validated first |
| Android HC-05 | Current `ClassicSppByteTransport` remains an interface; factory still selects libserialport/stub; main manifest has no Bluetooth permission | Native driver/permissions/lifecycle implementation and matching selected firmware; bench tests before any occupied-batch connection |
| Protocol compatibility | Current local Combined sketch uses numeric `id`/`cmd` STATUS commands; Flutter command encoder uses string actuator commands | Match Ally's exact selected source/catalog and running-image evidence; do not guess a translation |
| Existing-batch reconciliation | Still a proposal, not an active registration endpoint | Reviewed identity/provenance/time mapping and idempotency; no second Start or duplicate record |
| Hardware-to-phone-to-cloud | NOT RUN | Separately authorized matching integration on a safe test setup; no live-batch intervention |

## Files changed by this execution

- `lib/services/account_auth_service.dart`: no UI dependency, no automatic anonymous
  account, signup/login through the injected SDK, safe error text, explicit
  verification-required state, expired/unparseable-expiry session refusal,
  concurrent-request guard and refusal to silently replace an existing session.
- `test/account_auth_service_test.dart`: 20 local tests. Mock host uses
  `example.invalid`; fictional token fixtures are not signed production JWTs.
- `android/app/src/main/AndroidManifest.xml`: release Internet permission only.

The auth service is **not called by normal startup or existing batch screens**.
It is now called only by the separate test launcher through the existing account
form. Local signed-in status is not a server authorization, admin grant,
controller authority or source-verification result. It implements no protected
logout/outbox/account assignment. Do not claim the whole signup-to-assigned-record
milestone complete.

## Follow-up: isolated test launcher and configuration

- `lib/backend_test.dart`: explicit test entry point; no global Supabase
  initialization, anonymous sign-in, .env loading or legacy batch navigation.
- `lib/services/test_backend_configuration.dart`: requires test mode, fixed exact
  test URL and public client key shape; rejects other URLs, secret/service-role/
  session keys and mismatched legacy anon project claims. Opaque publishable keys
  cannot be project-validated locally; actual key validity is still unverified.
- `lib/services/test_account_client.dart`: standalone, process-memory-only Auth
  client/PKCE store. No automatic refresh, production session restoration or
  durable evidence storage is claimed.
- `lib/screens/auth/backend_test_session.dart`: validates before constructing a
  client, clearly marks TEST ONLY and reuses the existing `AccountAccessScreen`.
  No new layout replacement or callback into unscoped record screens.
- `config/supabase.test.example.json` and `config/README.md`: empty-key template
  and local setup; `config/supabase.test.local.json` was created from that template
  with an empty key and is ignored. No real key was requested in chat or copied
  from an existing environment file. Kath must fill the test public key locally
  before any real Auth test; this execution does not establish a working key.
- `tool/check_backend_test_config.dart`: local-only preflight. Packaging checks
  refuse approval while the root pubspec bundles .env. This is an explicit
  preflight gate, not a claim Gradle globally prevents every direct build.
- Existing normal startup, global Supabase service, account form layout, app
  themes, frontend revisions, Gradle/package identity and live data remain intact.

Actual follow-up validation:

```text
Flutter focused tests:
  test/test_backend_configuration_test.dart
  test/backend_test_session_test.dart
  test/account_auth_service_test.dart
  test/account_access_screen_test.dart
Result: 60/60 PASS (local configuration, SDK/mock HTTP and widget tests only).

dart analyze lib test tool/check_backend_test_config.dart
Result: No issues found.

check_backend_test_config.dart config/supabase.test.example.json
Result: expected refusal: configure the public test client key locally.

git check-ignore config/supabase.test.local.json
Result: local configuration path is ignored.

check_backend_test_config.dart <temporary-fictional-config> --check-packaging
Result: expected refusal because pubspec bundles .env; no backend request.
```

Full-suite green status is not claimed; the earlier admin-preview failure above
remains a recorded separate issue.

## Hosted smarthatch-test connectivity check — 2026-11-07

Kath supplied the test client key locally. It had initially been placed in the
Git-tracked example file; it was moved without printing the value into the ignored
`config/supabase.test.local.json`, and the example was restored to an empty key.
The local preflight then passed. No key, token or credential is reproduced here.

Read-only hosted requests against the confirmed test project only:

| Check | Result |
| --- | --- |
| `GET /auth/v1/health` | 200; GoTrue v2.197.0 reported |
| `GET /auth/v1/settings` | 200; email provider enabled, signups not disabled, `mailer_autoconfirm:false` (email confirmation required), phone provider disabled |
| `GET /rest/v1/incubator_sessions?select=id&limit=1` | 200; empty result |
| `GET /rest/v1/incubator_presets?select=id&limit=1` | 200; empty result |
| `GET /rest/v1/` (OpenAPI root) | 401 "Secret API key required" — expected root restriction, not a client-key failure |

Interpretation: the test project is reachable and the supplied public key is
accepted for the checked REST/Auth paths. Empty results do not prove table
absence, policy design, correct grants or that no hidden rows exist. The settings
response also shows anonymous sign-in is enabled on the test project; that is an
observation, not authorization to use or change it.

No account, email, row, policy, schema or settings were created or modified.
Signup verification is **blocked on a real test mailbox**: because email
confirmation is enabled, an account test needs an address Kath controls whose
inbox she can open, plus the confirmation link. No address is invented or requested
from a third party.

## Single test account — 2026-11-07 (later)

Kath selected "use my own email" and supplied an address. At her explicit request,
one account was created on **smarthatch-test** through `POST /auth/v1/signup`:

| Observation | Result |
| --- | --- |
| Signup HTTP status | 200 |
| Session returned | No (email confirmation required) |
| Confirmation email dispatched | `confirmation_sent_at` present in response |
| Follow-up password sign-in | 400 `email_not_confirmed` |

The second check confirms the account exists on the test project and is pending
email verification. The address and password are deliberately **not recorded in
this repository**; the generated password is in the ignored local file
`config/test-account.local.json`. It is a test-only credential, not a production
or shared secret.

Remaining step is Kath opening the confirmation link in her inbox, after which
sign-in can be verified through the separate test launcher. If the message does
not arrive, check spam first; the project's default mailer has rate limits and
SMTP configuration is out of scope for this execution. No other account, row,
policy or setting was changed.

### Email change — 2026-11-07

Kath asked to use `bicodoanne@gmail.com` instead. A second signup was sent to that
address on the test project: HTTP 200, one identity returned, `is_anonymous:false`,
confirmation dispatched. A password sign-in check then returned 400
`email_not_confirmed`, confirming the new address exists and is awaiting
verification.

The local ignored account file was updated to the new address; its password was
preserved. The earlier unverified account for the previous address still exists
on the test project and was **not** deleted, because this execution holds no admin
or service-role credential and deleting users is outside its scope. Kath can remove
it in the Supabase dashboard, or it can be left as an unused unverified test user.
Only one account should be used for the actual sign-in check.

## Verification actually performed

- `flutter doctor -v`: Android command-line tools missing, license status unknown;
  no physical Android phone listed. SDK path exists with platform 35, not 36.
- Filesystem/tool-version inspection: Flutter requires compile SDK 36 and NDK
  28.2.13676358; that NDK folder contains only `.installer/`, not `source.properties`.
- `dart analyze lib test`: no issues found at the initial revision and again
  after the final 20-test auth revision.
- Full `flutter test --no-pub --reporter expanded` at the initial 16-test auth
  revision: **497 passed, 1 failed**, not an all-suite PASS. Failure:
  `admin_preview_test.dart`, "assignment requires confirmation; removal preserves
  demo record", could not find "Remove demo access". Existing admin UI/test files
  were not edited by this execution. No pre-change full-suite result was captured,
  so this record does not label the failure pre-existing as a proven fact.
- Final focused auth suite: **20/20 passed** after adding pending-request and
  expired/malformed-token checks. Earlier development runs exposed fixture issues;
  the fixtures were corrected rather than reporting those runs as passed.
- Formatting used the installed Dart executable. One wrapper-based format attempt
  timed out; direct Dart formatting completed successfully.

The successful focused invocation used the installed Flutter tool snapshot:

```powershell
& 'C:\flutter\flutter\bin\cache\dart-sdk\bin\dart.exe' `
  'C:\flutter\flutter\bin\cache\flutter_tools.snapshot' `
  test --no-pub test/account_auth_service_test.dart --reporter expanded
```

Full-suite output is local at
`C:/Users/ACER/AppData/Local/Temp/opencode/hardware_readiness_20261106_tests.log`.
It contains test output, not a physical integration result.

## Authorized Android tool repair

Google's stable repository metadata identified Windows command-line tools
23.0.0, archive `commandlinetools-win-16111833_latest.zip`, size 154,957,218 bytes,
SHA-1 `57d04f2d75eb8e8fffc5000a987e5de4b5a63e9d`. The downloaded archive matched
that size/checksum and passed ZIP integrity/path checks before installation into
`C:/Users/ACER/AppData/Local/Android/sdk/cmdline-tools/latest`.

The new `sdkmanager.bat` delegates to Google's new Android CLI. Its first
`--list_installed` attempt began a CLI bootstrap download/unpack and exceeded the
120-second command timeout; it did not provide a successful package inventory.
A subsequent `android.exe sdk --help` bootstrap completed and provided SDK
commands. `android.exe --no-metrics --sdk=<local-sdk> sdk install --help` also
completed. No SDK packages were installed merely by inspecting the help.

The official repository's `uses-license` for both `platforms;android-36` and
`ndk;28.2.13676358` resolves to `android-sdk-license`. SHA-1 of the retrieved,
trimmed official license text was
`9002c006f4b8d9a16e715a9fa4df30ddb8abf9d9`, absent from the local acceptance file.
Package installation was therefore **paused for Kath's personal license review**;
this task did not append a license hash, bypass a prompt or accept terms for her.
Review the official terms at https://developer.android.com/studio/terms.

This is not proof SDK 36/NDK installation or a real Flutter APK build succeeded.
No license-acceptance action or phone installation was performed.

Final local validation also parsed the main Android manifest: exactly one
Internet permission, no Bluetooth permission/activation. Existing app/startup
still has no caller of the new auth service. That confirms frontend preservation,
not completion of authentication integration.

## Continuing without blocking UI revisions

1. Keep UI work independent; integrate the auth service through reviewed routes
   and explicit account/protected-logout state, not another anonymous fallback.
2. Finish Android tool repair, stopping for Kath's own license review if required.
   Do not lower SDK/NDK requirements or fabricate SDK metadata to get a build.
3. Use the confirmed isolated test project and establish exact permitted operations. Do not
   read/print credentials, use production by default or silently change Auth/RLS.
4. Reconcile relevant PR/source contracts and implement assigned-record access
   against the selected backend; use isolated positive/negative authorization tests.
5. Match the Bluetooth decoder to Ally's source/catalog and implement/test the
   native byte transport without automatic hardware commands/retries.
6. Build an explicitly identified real Flutter development APK; verify package,
   permissions and signing. Current release Gradle configuration still uses a
   debug signing key; it is not a finalized production distribution identity.
7. Only then run separately authorized native/bench integration. A source compile,
   mock test or APK install alone never certifies the live incubator connection.

No screen redesign, database query/write, account creation, settings sync,
Bluetooth connection, physical command, firmware upload, power cycle, deployment,
stage, commit or push occurred in this execution.
