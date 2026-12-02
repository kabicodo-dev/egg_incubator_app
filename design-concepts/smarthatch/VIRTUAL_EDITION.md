# SmartHatch Virtual — current release 0.5

## Project rename — 2026-11-09

The Vercel project was renamed from `smarthatch-virtual` to `smarthatch-project`.
The canonical live URL is now **https://smarthatch-project.vercel.app**.

- `smarthatch.vercel.app` is **not available**; it belongs to a different Vercel
  deployment and cannot be claimed by this project.
- Production deployment `dpl_CyKTdMtoQQdH65JjrToVKQTxApc2` is READY and updates
  the absolute OG/Twitter image URLs to the new domain.
- `smarthatch-project.vercel.app` is a verified project domain. The old
  `smarthatch-virtual.vercel.app` remains a legacy alias serving the same
  deployment with the new metadata.
- Public checks: new root and image URLs return HTTP 200 with local-matching
  hashes; live browser icon/OG loading passed with no console errors; the old
  alias serves the same metadata. Social crawler rendering is **NOT RUN**.

## Landing UX pass — 2026-11-09

The public landing now shows **one view at a time**: the hero is the default,
and About / Watch / FAQs / Get the app / species / physical incubator replace it
in place. The desktop nav is sticky, active links are marked, the video pauses
when leaving Watch, and the physical page is linked from the About scope note
and footer.

- Hero fills the first viewport; no next section peeks underneath.
- Body copy is 16px/1.75 with a 62ch desktop measure (50ch hero, 40ch mobile).
  Copy was shortened; measured desktop lines are 55–70 characters.
- Contrast is improved: body/nav/footer `#5F4E40` (7.61:1), primary buttons
  `#C24E00` with white (4.79:1).
- No horizontal overflow at 390px or 1366px across all seven landing views.
- Deployment: `dpl_GBf2VrLcSoMLDtbmZyA2EdG3Uc1E`, production, READY, at
  https://smarthatch-project.vercel.app. Upload: **26 public files,
  50,289,677 bytes**; public hashes match the stage. The logged-in workspace was
  not redesigned in this pass.

## Favicon and OG image deployment — 2026-11-08

The live 0.5 site now serves a favicon set generated from `assets/logo.png`
plus a 1200×630 `og-image.png`, with matching Open Graph/Twitter metadata.
Published from the preserved 0.5 deployment stage plus those five image files;
only `index.html` changed relative to the live 0.5 content.

- Deployment: `dpl_UG1e3rSaqxb29EWPcXrCm2LvbLvL`, `production`, READY.
- Alias at the time: https://smarthatch-virtual.vercel.app (now
  https://smarthatch-project.vercel.app)
- Upload: **24 public files, 50,283,204 bytes**.
- Public verification: all five image URLs return HTTP 200 with the expected
  types and local-matching SHA-256 values; a live browser loaded the icons at
  16/32/48/180 px and the OG image at 1200×630 with no console errors. No
  admin-demo files are present. Existing `app.js`, `style.css`, `repo-ui.css`,
  logo, 0.5 APK and overview video hashes are unchanged. Facebook/Twitter/
  LinkedIn crawler user-agent fetches returned HTTP 200 image/png; actual
  crawler card rendering is **NOT RUN**.
- The live page remains the 0.5 virtual edition; the current source and Day 11
  working copies are not published by this deployment.

## 0.5 website and APK release — 2026-11-03

Kath requested revising/redeploying the website and creating a new APK with those
revisions, then explicitly requested phone/logo animation. Current delivery:

- Website: https://smarthatch-virtual.vercel.app
- APK: https://smarthatch-virtual.vercel.app/downloads/SmartHatch-Virtual-0.5.apk
- Includes the streamlined landing, final video, repository-based workspace and
  restored personalized time-of-day greeting in **both** website and APK.
- Adds gently floating phone illustrations, a logo entrance and 220ms workspace
  entrance transitions. Pause animations controls landing motion and suppresses
  further workspace transitions. Reduced-motion preference disables CSS animation
  and workspace entrance effects. Routine reading refreshes do not replay entrances.
- Native offline package now includes `repo-ui.css`, the original 174.33-second
  H.264/AAC video and its poster. MP4 is stored uncompressed for asset descriptors;
  Android's explicit asset allowlist/CSP/MIME handling includes only those resources.
  Single byte-range responses support offline video seeking; malformed/unsatisfiable
  ranges return 416. Backgrounding pauses video and the virtual clock.
- Package `com.smarthatch.preview`, label SmartHatch Virtual, code 5 / `0.5-virtual`;
  same signing certificate and `appassets.androidplatform.net` local origin. Storage
  schema/key are unchanged. Install as an update to retain app data; do not clear it.
- APK: **21,126,151 bytes**; SHA-256:
  `0e0ee4ecea019fbc6bdf9a4bf21746a1454b4f9eb4db92ccf9974cb9bd4b48b8`.
- Build command: Gradle `--no-daemon --offline --console=plain assembleRelease` in
  the existing isolated `standard-build`; BUILD SUCCESSFUL including release lint.
  Existing deprecation warnings remain. Final signature and zip alignment PASS;
  package/launcher/version and no-requested-Android-permissions checks PASS.
- Verification: JS syntax PASS; **37 host Java byte-range checks PASS**; **36 exact
  bundled-page checks PASS**, including local fonts, auth/recovery, empty records,
  named greeting, simulation/result/History workflows, motion pause/resume,
  reduced-motion transition handling and 320–1366px layout. One initial motion
  test exposed a lingering transition when reduced motion changed; fixed by
  cancelling prior animations before the navigation preference check and reran.
- Final APK ZIP byte comparisons confirm all assets match tested inputs; original
  video hash is unchanged, MP4 is uncompressed, and private/source/test account data
  are absent. Browser playback loads the bundled video with no outside resources.
- Vercel deployment `dpl_S4En4dfj7oDGRuLchFuWzLq6Ayu8` READY on the same alias, from
  `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-vercel-0.5` only. Upload
  has 19 allowlisted files including preserved 0.4 and new 0.5 APKs, plus CLI linking
  metadata. Public HTML/JS/CSS hashes match; complete public APK download matches
  its local hash. Public video range responses, playback and seeking to 90 seconds
  PASS. Public phone/logo motion and pause/resume PASS; video does not autoplay.
- Android installation, native WebView offline playback/seeking/fullscreen, system
  reduced-motion behavior, lifecycle and accessibility on a physical phone remain
  **NOT RUN**. Host/browser tests are not a native-runtime or Infinix installation
  guarantee. No production Flutter/backend/firmware or occupied hardware changes.

Earlier 0.3/0.4 entries below are historical. The prior statements that the APK
does not contain the video/workspace revisions describe 0.4, not the new 0.5.

## Current website presentation — 2026-11-03

The landing is now streamlined around the final video, and the logged-in workspace
recreates the current repository app's screen layouts rather than the prior wide
website dashboard. See [REPOSITORY_UI.md](REPOSITORY_UI.md) for the exact source map,
website-only differences, 401 local checks and deployment verification. This is an
HTML/CSS recreation, **not an actual Flutter web build or production integration**.
Local accounts/data/video and downloadable APK remain unchanged.

## Landing video update — 2026-11-03

User supplied `C:\Users\ACER\Downloads\SUPER FINAL VIDEO.mp4` and explicitly
requested adding it to the landing page and redeploying. Published at
https://smarthatch-virtual.vercel.app/#watch, above the three-step explanation.

- Original 1920×1080 H.264/AAC MP4 preserved byte-for-byte, 174.33 seconds,
  13,308,263 bytes; SHA-256
  `fbbd15fdd052e53a6883de3d9a272a8c73eadf08d8e915c7fd5ca97ab11856a0`.
- Responsive native controls, inline mobile playback, extracted title-frame poster,
  no autoplay and `preload="none"`. Video pauses on entering the private workspace.
  No separate caption file was supplied or invented.
- Source media: `media/smarthatch-overview.mp4`; poster extracted at one second.
  Explicit same-origin CSP media permission; no external player or tracking service.
- Stage script now reads current website HTML/JS/CSS independently of Android assets.
  Upload contains 17 allowlisted website/config/APK/media files, plus CLI-generated
  linking/ignore metadata (not application content). No repository-root upload.
- Vercel deployment `dpl_BpiVRTWrPsCvoEk6SWYwNbZi4Bpa` is READY on the same alias.
- Verification PASS: full FFmpeg video/audio decode; JS syntax; 360/390/768/1366px
  layout/video-fit checks; browser initial no-autoplay/no-video-request checks;
  deployed browser playback, duration/dimensions and seeking to 90 seconds without
  media errors; public video MIME/hash, poster, HTTP 206 byte-range seeking and
  unchanged public APK hash.
- APK 0.4 is **unchanged and does not contain the video**. No APK rebuild requested.
  Physical-phone playback/accessibility and audible speaker checks NOT RUN.
  Video presentation does not establish real hardware integration or safety.

## 0.4 release and deployment — 2026-11-03

- Website: https://smarthatch-virtual.vercel.app
- APK: https://smarthatch-virtual.vercel.app/downloads/SmartHatch-Virtual-0.4.apk
- Published to the authorized `smart-hatch/smarthatch-virtual` Vercel project from
  the isolated 15-file allowlisted staging directory, not the repository root.
- Includes Chicken / Manok / Explore Manok landing correction; no video added.
- APK version code 4 / `0.4-virtual`, 7,746,243 bytes; SHA-256:
  `cb2bf8b6f9bcc370d42a3f19e16ba15670f0f8e1f7ce63b5295373cd50a951ea`.
- Standard Gradle build/release lint, signature, alignment, no-permission and
  bundled-resource checks passed. Public unauthenticated HTTPS requests to root,
  JS, CSS, local Poppins font, logo and APK returned 200; downloaded APK hash matched.
- Device installation/runtime remains NOT RUN. Local-account storage namespace and
  signing identity are unchanged. Browser storage is separate on this new hostname.
- No production Flutter/backend/firmware changes or hardware operations performed.

The following records the 0.3 implementation and historical verification.

Updated 2026-11-03. This is the separately authorized local virtual-incubator
edition, not a change to production Flutter, Supabase, controller code or live eggs.

## Approved experience

Landing → Sign up / Log in → empty personal Home → Species → 6–12 eggs → manual
preparation checklist → confirmed virtual Start → running virtual journey → manual
hatch count / confirmation → personal History. No introductory evaluation notice,
design-concept banner, guest bypass, reviewer controls or seeded personal records.
The normal device identity **Virtual incubator** distinguishes generated conditions
from measurements or operation of the physical incubator, as explicitly approved.

The scrolling landing, Poppins typography, logo, three-phone composition, FAQs and
project photos remain. Copy and account/download actions reflect this edition.

## Local accounts and data

- Browser storage key: `smarthatch.virtual.accounts.v1`, schema 1. Browser and APK
  origins are separate; accounts and records never sync between them or other phones.
- An account contains an ID, name, normalized email, created date, salted password
  verifier, salted recovery-code verifier and its own batches. There are no seed records.
- Passwords use Web Crypto PBKDF2-SHA256, 150,000 iterations, a random per-account
  salt and 256-bit derived verifier. No plaintext password or recovery code is saved.
- Signup displays a one-time random 128-bit recovery code. Reset validates that
  code locally; there is no email service or email-verification claim.
- Login sessions exist only in page memory. A fresh launch/reload starts at the
  landing and requires login. Logout clears private UI/session state, not saved data.
- Mutations reload the account-scoped store. Stale result forms retain original
  owner/batch/denominator checks. Result success follows local stored readback.
- Storage failures do not fabricate successful starts/results; invalid saved data
  is not silently overwritten. Clearing app/site data removes local accounts/history.
- This is client-local access control for non-production data, not a production
  authentication/security certification. Local device/browser users can inspect or
  alter their own storage. Do not use it to protect production or sensitive records.
- No fetch/XHR, Supabase SDK, cloud writes, SMTP or native hardware access is used.
  Browser CSS can fetch the optional public Poppins stylesheet/font; APK fonts are local.
  CSP denies application connections and form submissions.

## Virtual journey

- One active batch per local account; a fresh account begins with zero batches.
- Start requires the four manual checks and confirmation. This enables **only**
  the virtual model. Production Start remains unchanged/unavailable.
- Default foreground speed is one real minute to one virtual day. Pause/resume,
  Next day and Go to the hatch window are ordinary controls on the virtual journey.
- Generated readings use deterministic variations around the current app's fallback
  profile numbers. Turning examples use four virtual hours. Stage labels, readings,
  counters and timings are presentation scenarios, **not** adopted biological/control
  profiles, real sensor evidence or guidance for occupied hardware.
- Background/landing/logged-out time does not advance the model. Progress is saved
  on the device. Day N remains uncapped; reaching the duration never completes a record.
- The farmer chooses a hatch count 0..eggs set, including zero, reviews hatchability,
  and saves. A completed result page shows records, not live-reading warnings.
- History supports search plus status, species and rolling 7/30-day filters.
- The virtual model deliberately does not implement the physical controller's full
  species-dependent control/lockdown logic or prove hatch performance.

## Android package

- Artifact: `SmartHatch-Virtual-0.3.apk`, 7,746,246 bytes.
- SHA-256: `82159d22da1dd9b9529cf9b0ee2516390f73c7c50169820b6fd92f847e98ef25`.
- Launcher label: **SmartHatch Virtual**; ID `com.smarthatch.preview`; code 3;
  version `0.3-virtual`; min SDK 26 / Android 8.0, target 35.
- Same isolated preview signing certificate as 0.1/0.2. Those APKs remain unchanged.
- No Android permissions, including no Internet, Bluetooth or shared-storage permissions.
  Local accounts use private WebView DOM storage, now explicitly enabled. File/content
  access, network loading, native JS bridges and external navigation remain unavailable.
- All screens, fonts and images are bundled. No automatic `navigate('home')` startup.
  Native Back/exit wording has no evaluation labels; native pause/resume gates the clock.
- External source/build location:
  `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-android-preview\`.
- Run `prepare-virtual-assets.ps1`, then Gradle `assembleRelease` in `standard-build`.
  Do not use the historical manual `build-preview.ps1` for this edition.

## Verification — 2026-11-03

- `node --check design-concepts/smarthatch/app.js`: PASS.
- Browser user-flow checks: **45 PASS**. Covers auth guards, signup/matching,
  hashed credential storage, empty workspace, quantity and checklist validation,
  virtual Start, one-active guard, clock controls, uncapped days, no automatic
  completion, zero result/denominator, readback, History/filter/search, account
  isolation, stale-form rejection, profile escaping, logout and recovery reset.
- Persistence/layout checks: **245 PASS**, including reload/login persistence,
  corrupt-store preservation, eight widths (360–1440 CSS px), open/no-open states,
  workspace pages, completed details and login/signup/recovery dialogs.
- Exact bundled-page checks: **21 PASS**. Includes local fonts/images and no external
  resources, empty accounts, failed-write rollback for starts/results, duplicate-Start
  guard, foreground accelerated clock, background/manual pause and result persistence.
- Standard Android Gradle `assembleRelease --offline`: **BUILD SUCCESSFUL** including
  release lint. Existing deprecation warnings remain. Signing, alignment, distinct
  package/label/version and no-requested-permission checks PASS.
- APK ZIP/resources/source isolation checks PASS; no private/source/test-account data.
- Old temporary domain expired. A fresh HTTPS tunnel serves the website and all
  exact-file-allowlisted APKs. The 0.3 download returned HTTP 200 and bytes matching
  the final local hash; private/config/signing-key paths remain HTTP 404.
- Android 0.3 installation/runtime/IME/Back/TalkBack and physical-device tests:
  **NOT RUN**. Prior user-reported installation of 0.1 on Cha's phone does not verify
  0.3 or resolve Kath's Infinix installation failure.
- Production Flutter, backend, firmware and physical tests: **NOT RUN / no changes**.

Temporary HTTPS domains can expire. A new domain is a new browser storage origin;
it cannot automatically access accounts saved under an old one. Installed APK data
is independent of that link, so local app accounts survive a sharing-link change.
