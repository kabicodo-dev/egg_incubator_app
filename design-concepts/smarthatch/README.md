# SmartHatch — website and isolated app editions

## Current one-account preparation — 2026-12-03

Normal landing/login/help no longer link to local accounts, simulator or local
administrator setup. The simulator remains an explicit developer testing artifact,
with its original source and store untouched, excluded from default release files.
Verified login opens Home/History/Invitations/Notifications through a narrow
server-data port; wire decoding is deliberately unavailable until the exact shared
API response contract is relayed. The same memory-only Auth client handles reads,
with account-generation, logout, expiry-timer and resume isolation. No actual
configuration or network activation was added.
See [ONE_ACCOUNT_WORKSPACE.md](ONE_ACCOUNT_WORKSPACE.md) for implementation,
contract needs, tests and historical staging compatibility.

## Previous real-account readiness — 2026-12-02

Main-page login/signup now use only the real Auth adapter, with a clean unavailable
state when explicit public configuration is missing. Verified mocked login stops
at **Account ready / Record access unavailable**, never the simulator or admin.
The preserved browser-local workspace is now at **`preview.html`**, clearly labeled
**Local simulator preview**, using the same origin and unchanged account/History
storage key. Browser-created administrators are not real authorization. The APK
download remains disabled pending a verified release. See
[REAL_ACCOUNT_READINESS.md](REAL_ACCOUNT_READINESS.md) for the fail-closed
preparation boundary, local checks and implementation blockers. Historical
deployment/release evidence below does not enable real accounts.
No actual config/keys, hosted Auth access, email-return choice, recovery flow,
cloud workspace or sync is enabled. Main and preview retain a no-network CSP.

## Preservation candidate scope — 2026-12-02

This branch preserves the isolated website source without changing its behavior.
It includes the HTML/JS/CSS, three Node test files, preview/staging helpers,
documentation, favicons/social card, the two landing videos and two posters that
`index.html` references, and the upstream tracked artwork/fonts/licence. Raw
`assets/actualvids/`, the unused 13.8 MB `media/smarthatch-actual.mp4`, APKs,
other concept folders, generated outputs and private configuration are excluded.
At preservation commit `3f7ece2`, the APK link was unchanged and did not resolve
in the source-only candidate. The readiness follow-up above disables that link.

## Favicon and social preview — 2026-11-07

Browser and home-screen icons are generated from the existing SmartHatch logo
(`assets/logo.png`): `favicon.ico` (16/32/48 px), `favicon-16x16.png`,
`favicon-32x32.png` and a cream-backed 180 px `apple-touch-icon.png`. The same
set is linked from both this source and the Day 11 working source
(`../smarthatch-day11/`); this folder's local preview allowlist serves them.
Local HTTP requests for each icon return 200 with the expected image type; this
is not browser-tab or physical-device verification.

`og-image.png` is a **1200×630** Open Graph card using the logo, brand palette,
the headline “A little care. A whole new beginning.” and the front-view project
incubator photo. Both working sources carry matching description, Open Graph and
Twitter `summary_large_image` metadata pointing at the live alias; the published
0.5 page carries equivalent metadata with Itik/Pugo wording. Local HTTP serves
the image as `image/png` with the expected dimensions; external social crawler
rendering is **NOT RUN**.

### Published — 2026-11-08

The icons and social card were published to the existing live site by staging
the preserved **0.5 virtual-edition** deployment, not this folder. This folder's
source contains the local-only admin demo, and the live site was not replaced
with the Day 11 or current working source.

- Deployment: `dpl_UG1e3rSaqxb29EWPcXrCm2LvbLvL`, target `production`, READY.
- Alias at the time: https://smarthatch-virtual.vercel.app (now
  https://smarthatch-project.vercel.app)
- Upload root:
  `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-vercel-og-favicon-20261108`;
  SHA-256 manifest:
  `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-og-favicon-stage-manifest-20261108.json`.
- Upload: **24 public files, 50,283,204 bytes**. Relative to the preserved 0.5
  files, only `index.html` changed; `favicon.ico`, `favicon-16x16.png`,
  `favicon-32x32.png`, `apple-touch-icon.png` and `og-image.png` were added.
- Public verification: root and all five image URLs return HTTP 200 with the
  expected image types. Public SHA-256 values match the local stage exactly.
  A live browser loaded the 16/32/48/180 px icons and the 1200×630 OG image with
  no console errors. `app.js`, `style.css`, `repo-ui.css`, the logo, the 0.5 APK
  and the overview video retain their prior hashes. The page remains the 0.5
  virtual edition and contains no admin-demo markers.
  `X-Robots-Tag: noindex, nofollow` and `Cache-Control: no-store` are preserved.
- Facebook, Twitter and LinkedIn crawler user-agent fetches returned HTTP 200
  `image/png`; actual crawler card rendering is **NOT RUN**.

### Renamed — 2026-11-09

The Vercel project was renamed from `smarthatch-virtual` to `smarthatch-project`.
The canonical live URL is now **https://smarthatch-project.vercel.app**.

- `smarthatch.vercel.app` is **not available**: it belongs to a different Vercel
  deployment and cannot be claimed by this project. Do not retry that name.
- Production deployment `dpl_CyKTdMtoQQdH65JjrToVKQTxApc2` is READY and updates
  `og:url`, `og:image` and `twitter:image` to the new domain. Upload remains
  **24 public files, 50,283,204 bytes**. Manifest:
  `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-project-rename-stage-manifest-20261109.json`.
- `smarthatch-project.vercel.app` is a verified project domain. The old
  `smarthatch-virtual.vercel.app` remains attached as a legacy alias and serves
  the same deployment with the new metadata; it was not removed.
- Public verification: the new root, favicon and OG image URLs return HTTP 200
  with local-matching hashes. A live browser loaded the 16/32/48/180 px icons and
  the 1200×630 OG image with no console errors. The old alias serves the same new
  metadata. Facebook/Twitter/LinkedIn crawler user-agent fetches returned HTTP
  200 `image/png`; actual social card rendering is **NOT RUN**.
- `vercel project ls` still prints the pre-rename alias in its “Latest Production
  URL” column; the new project domain is the verified canonical URL.

### Landing UX pass — 2026-11-09

The public landing now presents **one view at a time** instead of stacking every
section below the hero. The hero is the default; About, Watch, FAQs, Get the app,
species and the physical incubator replace it in place. Hash URLs remain
shareable, the active nav link is marked, the video pauses when leaving Watch,
and the desktop nav stays sticky. The physical page is reachable from the About
scope note and the footer.

- Hero fills the first viewport; “Hello, we’re SmartHatch” is no longer visible
  underneath it.
- Body copy is capped at **62ch** (50ch hero, 40ch mobile) and set to
  16px/1.75. Copy was shortened in the hero, About, Android and physical
  sections.
- Measured rendered lines: **55–70 characters** on desktop for the main
  paragraphs, **35–45** on mobile. Narrow species-card copy is intentional.
- Contrast: body/nav/footer use `#5F4E40` (7.61:1 on cream); primary buttons use
  `#C24E00` with white (4.79:1); decorative orange remains.
- No horizontal overflow at 390px or 1366px across the seven landing views.
  Sticky nav, active state, one-view-at-a-time switching and the physical-page
  link were checked in a live browser with no console errors.
- Deployment: `dpl_GBf2VrLcSoMLDtbmZyA2EdG3Uc1E`, production, READY, on
  https://smarthatch-project.vercel.app (legacy `smarthatch-virtual` alias
  still serves the same deployment).
- Upload: **26 public files, 50,289,677 bytes**. New `landing.css` and
  `landing.js`; `index.html` changed. Existing `app.js`, `style.css`,
  `repo-ui.css`, logo, APK and video hashes are unchanged. Public SHA-256
  values match the stage. Manifest:
  `C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-landing-final-stage-manifest-20261109.json`.
- The logged-in workspace screens were not redesigned in this pass.

## Combined admin/farmer demo — 2026-11-06

Latest local follow-up: incubation days are estimated from the existing reported
Start using completed 24-hour intervals. Old sensor values remain explicitly not
live. See [ADMIN_DEMO.md](ADMIN_DEMO.md) for time-source limits and test evidence.

Website source now includes the same farmer screens plus an explicitly simulated
admin view with fictional farmer assignment and access-change screens. Uses the
Flutter app theme's tokens, not a second admin app. See [ADMIN_DEMO.md](ADMIN_DEMO.md)
for entry instructions, data boundaries, verification limits and publication status.
This source update has not yet been republished to the live site.

## Latest website revision — 2026-11-05

Kath requested matching the Day 11 APK and adding `Downloads/ACTUAL.mp4` to the
landing page, with deployment to the existing Vercel site. The website now uses
the APK's Home/Species/History layout, fixed Day 11 Chicken snapshot, not-live
warning, farmer guide, simple profile and blocked new-incubation routes. It is
not a Bluetooth receiver. Unconfirmed reading times and physical turning counts
are not promoted to sensor evidence. Existing local accounts and earlier virtual
History are retained separately. Both the old overview and the new supplied
walkthrough have native video controls and do not autoplay.

See [WEBSITE_DAY11.md](WEBSITE_DAY11.md) for scope, exact source/video provenance,
verification and publication status. Earlier entries below describe prior releases;
the Android APKs themselves are unchanged by this website task.

**Historical Virtual APK: 0.5. Website: https://smarthatch-project.vercel.app.**
The landing includes the final video with reduced repetition; the logged-in screens
now recreate the current repository UI. See [REPOSITORY_UI.md](REPOSITORY_UI.md)
for its source map and differences from the real Flutter runtime.
Version 0.5 bundles these revisions and the video offline, with phone/logo motion,
screen transitions, reduced-motion support and a Pause animations control.

See [VIRTUAL_EDITION.md](VIRTUAL_EDITION.md) for
the approved full journey, local accounts/storage, simulator boundaries, APK identity
and current verification. Earlier sections below retain development history and are
superseded where that document explicitly changes them.

Open the HTTPS website or install the separate Android APK, then create a local
account. No production account, Supabase configuration or API keys are needed.
The existing temporary public link uses a separate, exact-file-allowlisted preview
server. Do not publish a generic server over the whole repository.

## Direction

### Earlier offline Android previews (0.1–0.2)

Installation follow-up: Kath reports 0.1 installed/opened on Cha's phone but was
rejected with a generic message on her Infinix SMART 8 X6525 / Android 13. A separate
`SmartHatch-Preview-0.2.apk` uses standard Android Gradle packaging with the same
preview identity/signing certificate and offline UI. Both downloads are preserved.
0.2 build/package checks passed; a device-specific fix is NOT confirmed without
installation results or an installer error code. Details are in the external README.

A preview-only APK is built outside this repository at
`C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-android-preview\`.
It wraps these isolated screens locally, rather than modifying/building the
production Flutter app. Its label is **SmartHatch Preview**, application ID
`com.smarthatch.preview`, version `0.1-preview`, Android 8.0+.
It bundles Poppins/images, requests no Android permissions, and opens in Home.
The landing's production APK placeholder remains unchanged: this is a separate
evaluation download, not a production release. Native installation/runtime testing
is NOT RUN because no emulator/device was available. See that folder's README
for build, signature, resource, permission and bundled-browser checks.

### Website direction

Warm orange and white, generous spacing, clear reading hierarchy, original
SmartHatch logo and species assets. The welcome animation is built in CSS,
with a reduced-motion alternative. The app preview now uses Home, Species and
History navigation, matching the Android app's core journeys. The original free-form
concept did not reference production screens; Kath's later explicit request replaces
that restriction for read-only inspection and source-grounded workspace design.
The landing page and the login/sign-up composition are retained.

## Earlier app-aligned screens and interactions (0.2)

- Animated welcome; return with the Website action in the workspace header.
- Scrolling landing story: About, how it works, features, species, evaluation
  invitation and Android install section, with section-navigation links.
- Android download is explicitly unavailable until a team-provided release APK
  is supplied. No APK was built, published or exposed by this concept.
- Seven landing FAQs with accessible native disclosure controls.
- Sample login/sign-up dialogs, read-only fictional credentials, password visibility,
  explicit simulated reset feedback, sign-up acknowledgment and guest entry. These
  do not implement authentication or create accounts. No real passwords are accepted.
- Refined laptop hero, readable body text, responsive workspace layouts, larger
  controls, direct return-to-website navigation and a detailed Android dashboard mockup.
- Home: current incubation, unavailable sensor readings, total batches, best hatch
  success, top species and last completed batch.
- Species library and individual Chicken, Itik, and Pugo details.
- Species → 6–12 egg quantity (quick choices, custom entry, counter) → manual
  checklist. An open fixture batch blocks new setup; Start stays disabled after all ticks.
- Monitoring: centered species/batch identity, paired day/turning, paired temperature/
  humidity, expected hatch, separate warning, and Finish Batch entry.
- Finish Batch: manually entered count 0–12, live hatchability, confirmation summary,
  isolated record update/readback, prominent success or unconfirmed-save feedback.
- History: search, combined status/species/7-day/30-day filters, expandable cards,
  empty state and completed details that never request live sensor readings.
- Profile: display-name editing; Account; honest placeholders for unfinished settings,
  backup/restore and support. Team diagnostics have no connection or actuator controls.
- Preserved account-entry design: planned login/signup, not working authentication.
- Preview controls: Open batch / No open batch / Example readings and an
  unconfirmed-save scenario, separate from farmer functionality.
- Screen guide in the top banner for direct review access.

## Earlier boundaries (0.1–0.2)

All data is fictional. Numeric monitoring examples, display scales, turning schedule
and dates are fixtures, not adopted operating settings. Current fallback profile values
are copied from `lib/models/species_data.dart` for visual correspondence, not promoted
to the missing exact approved operating table. Setup's 6–12 range matches current
app/service validation; this task performs no independent physical-capacity verification.
Quail's 18-day reference is confirmed in the shared project record.
Missing exact approved temperature/humidity profiles are not reconstructed.
No device APIs, real commands, cloud access, account access or persistent storage.
Existing running eggs and historical records remain untouched. Result recording is
not physical Stop or automatic completion. Direct screen-guide access is for review,
not a production readiness gate.

This folder is the entire implementation; original assets are referenced read-only.
Google Fonts is optional; local sans-serif fallback works offline.
The active type family is now Poppins for body, headings, forms and illustrated
screens, replacing the original DM Sans / Manrope pairing.

## Local verification (2026-11-02)

The subsections below retain verification of earlier iterations. They are not new
results for the current app-aligned workspace; its checks and source map follow.

### 0.2 workspace: source-grounded app adoption preview

Kath requested a separate view of achievable UI improvements while leaving the
actual Flutter app, backend, Arduino and occupied incubator unchanged. Read-only
source inspection was explicitly permitted for this revision. No production source
was imported into the website or edited, and no existing batch was registered.

| Preview element | Read-only source correspondence |
| --- | --- |
| Home / Species / History tabs | `lib/navigation/main_navigation.dart` |
| Home current batch, overview and last completed record | `lib/screens/home/home_screen.dart` |
| Species descriptions and displayed fallback targets | `lib/models/species_descriptions.dart`, `lib/models/species_data.dart` |
| Species → quantity → checklist, one-open-batch guard | `lib/screens/incubation/incubation_setup_screen.dart` |
| 6–12 eggs, whole numbers, quick choices and counter | Setup source plus `lib/services/supabase_service.dart` constants/validation |
| Four manual checks, always-unavailable Start | `lib/screens/incubation/incubation_checklist_screen.dart` |
| Day/turn pair, sensor pair, reading timing, expected hatch | `lib/widgets/current_batch_overview.dart` |
| Read-only monitoring and Finish Batch | `lib/screens/incubation/active_incubation_screen.dart` |
| Count entry, hatchability, confirmation, record-completion/readback distinction | `lib/dialogs/finish_batch_dialog.dart` |
| Combined search/filters, expandable cards and completed result details | `lib/screens/history/history_screen.dart`, `lib/screens/history/batch_details_screen.dart` |
| Display-name editing, account and unfinished settings/tools | `lib/screens/profile/profile_screen.dart`, `lib/screens/profile/account_settings_screen.dart` |
| Login / signup | Preserved planned design, not current Auth implementation; see Q07 approval in the shared decision register |

The former free-form chart, timeline, notification inbox, active preference toggles,
farm-name field, new-batch naming/notes and dedicated care-guide app page are removed
from the workspace. The landing FAQ remains. Only one workspace preview context
identifies sample data and isolation; additional source labels appear where needed
to prevent illustrative sensor/time values from being mistaken for real evidence.

Review states are deliberate fixtures, not claims about the user's actual app:

- **Open batch:** default; unknown readings, controller day and turns; new setup blocked.
- **No open batch:** explore the existing setup journey without creating a real record.
- **Example readings:** illustrate the existing fields, never a healthy-hardware claim.
- **Unconfirmed result save:** persistent error; inspect History rather than blind retries.

Checks run for this revision:

- `node --check design-concepts/smarthatch/app.js`: PASS.
- Browser interaction checks: **47 PASS**, including three-tab navigation, setup guard,
  quantities below/above/fractional bounds, species/quantity retention, manual-check
  resets, disabled Start, missing/evidence-labelled readings, result zero/bounds,
  confirmation, local readback, completion-only details, unconfirmed saves, combined
  History filters, profile validation/escaping, placeholders and retained account flows.
- Browser iframe layout checks: **904 PASS** at 360, 390, 480, 768, 1000, 1093,
  1366 and 1440 CSS pixels across three scenarios and twelve pages, with dialog
  checks and bottom-navigation clearance. These are DOM geometry checks, not a
  physical-device, pixel-level visual or accessibility certification.
- Browser console: no errors observed in the checked document.
- Static API-call check: no `fetch`, XHR, Supabase SDK, Bluetooth/serial or persistent
  storage calls in the preview JS. CSS may load the optional Google Poppins font.
- Public temporary HTTPS: revised HTML/JS/CSS markers returned HTTP 200; private
  `/.env` remained HTTP 404.
- Flutter tests/build/analysis: NOT RUN; no Flutter/application changes made.

- `node --check design-concepts/smarthatch/app.js`: passed.
- Chromium browser interaction checks: 30 passed, including all screens, setup
  gating, result validation/confirmation/readback, reading states and history.
- Same-origin iframe layout checks: 52 screen/width combinations at 360, 390,
  768 and 1280 CSS pixels; no document-level horizontal overflow.
- Browser console: no errors observed.
- Screenshot capture was blocked because the desktop tab was not visible;
  pixel-level visual review and physical-device testing were not performed.
- Flutter checks were not run: no Flutter/application files changed.

### Landing revision verification

- `node --check design-concepts/smarthatch/app.js`: passed again.
- Browser checks: 22 passed, covering six story sections, anchor targets,
  disabled/unlinked APK placeholder, demo entry, welcome replay, species entry,
  and no horizontal overflow for landing/overview at 360, 390, 768, 1000 and
  1280 CSS pixels. Width checks use same-origin iframes, not physical devices.
- Public temporary HTTPS link: HTTP 200; revised section markers and APK
  placeholder confirmed in the returned HTML. No production app changes.

### Readability, responsive layout and account-preview revision

- `node --check design-concepts/smarthatch/app.js`: passed again.
- Browser interaction checks: 21 passed, covering FAQ disclosure, anchors,
  sample-account entry, read-only credentials, visibility/reset feedback,
  sign-up validation/escaping, guest entry and retained setup/result safety gates.
- Final public-page iframe checks: 96 passed at 360, 390, 768, 1000, 1366 and
  1440 CSS pixels: landing, 12 workspace pages, both account dialogs, and return
  navigation. No document/content horizontal overflow observed in these checks.
- At a 1366 × 630 CSS-pixel viewport, measured hero end was 561 pixels; the
  primary action was visible. Mobile uses natural scrolling rather than tiny text.
- Public HTML, JS and CSS returned HTTP 200 with revision markers; `/.env`
  remained HTTP 404. No real Auth, app, database or hardware access introduced.
- Screenshot capture remains blocked by the desktop tab not being visible.
  Physical-device and pixel-level screenshot review were NOT RUN.

### Follow-up: visual balance, not blanket enlargement

- Rebalanced the existing CSS rules: centered 1120px maximum hero/header,
  aligned 1056px story content, 38–48px desktop hero type, 15px desktop body,
  restrained 44px-minimum actions and a smaller illustration/phone composition.
  Mobile retains readable 16px body text and natural scrolling. No page zoom,
  global scaling or clipping was used to fit content.
- Browser iframe checks: 152 passed across 360, 390, 768, 1000, 1093, 1366,
  1440 and 1920 CSS pixels, covering page/dialog overflow, primary-action
  visibility, FAQs, header/hero alignment, bounded content and return navigation.
- Short-view measurements: hero ends at 491px in a 1093 × 506 viewport and
  514px in a 1366 × 630 viewport. The former approximates a laptop browser's
  reduced CSS viewport at increased zoom; actual browser-zoom UI was not driven.
- Public HTTPS HTML/CSS confirmed updated; `node --check
  design-concepts/smarthatch/app.js` passed. No production application changes.

### Poppins, three-phone showcase and actual incubator photography

- Adopted Poppins throughout the concept at Kath's explicit request, retaining
  the bounded layout and restrained type hierarchy.
- Android section now shows three layered illustrative phones: species selection,
  a foreground dashboard and incubation progress. Only this decorative artwork
  scales on small phones; the page and interactive controls are not scaled.
- Added actual project photos from `assets/physicalincubator1.png` and
  `assets/physicalincubator2.png` with front/side controls and descriptive alt text.
  Original files are referenced read-only, without cropping out the unit.
- The temporary preview server's exact-file allowlist adds only these two photos;
  no directory listing or broader repository access is introduced.
- `node --check design-concepts/smarthatch/app.js`: passed. Browser checks: 139
  passed, including Poppins loading, eight viewport sizes, three-phone count and
  caption clearance, ten workspace screens, photo loading/switching/alt updates,
  disabled APK and guest entry. Earlier caption overlaps were found and corrected.
- Public HTML, CSS and both photo URLs returned HTTP 200 with expected content;
  `.env`, production source and video-directory paths remained HTTP 404.
- Physical-device and pixel-level screenshot review remain NOT RUN.
