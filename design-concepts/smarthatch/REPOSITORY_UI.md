# Repository-aligned website workspace

Updated 2026-11-03 following Kath's request to reduce landing-page repetition and
see the current repository app UI after logging in on the deployed website.

## What this is

An HTML/CSS recreation of the current Flutter screens' layout, visual tokens and
navigation. It is **not the actual Flutter runtime, a pixel-identical Flutter web
build, or a production integration**. The Dart sources were read only; no changes
were made to `lib/`, backend, firmware or the existing APK for this request.

Website: https://smarthatch-project.vercel.app

**Current delivery:** Virtual 0.5 now bundles these workspace revisions, the final
video and the personal greeting in the APK as well as the website. It adds optional
motion to the phone illustrations/logo and navigation. See `VIRTUAL_EDITION.md`
for the 0.5 artifact hash, scope and current native-testing limits.

### Preserved personal greeting — 2026-11-03 follow-up

Kath requested retaining the time-of-day greeting and account name rather than
losing it to source-alignment. Home now keeps the brand/date/profile shortcut and
adds `Good morning/afternoon/evening, [first name].` using local device time and
the current account's escaped display name. Morning is before 12:00, afternoon
12:00–17:59, evening from 18:00. This is an explicitly requested presentation
exception to the repository's brand/date-only header, not a Flutter change.

JS syntax and 19 isolated browser checks passed (time boundaries, account name,
escaping, retained date/profile and 320–1366px layout including long names).
Redeployed as `dpl_2CAaAoaZqjnaFgYb5YFZHnTCLySg`; public JS/CSS hashes match the
staged update. Local data namespace/schema and existing APK remain unchanged.

## Source map

| Presentation | Read-only repository source |
| --- | --- |
| Cream background, white cards, dark-orange primary buttons, radii, Poppins | `lib/theme/app_theme.dart`, `lib/app.dart` |
| Home/Species/History floating white pill, peach selected indicator | `lib/navigation/main_navigation.dart` |
| Brand/date/profile Home header, primary action, readings, overview, last completed batch | `lib/screens/home/home_screen.dart`, `lib/widgets/hardware/live_incubator_status_card.dart` |
| Species cards with descriptions, settings and Use preset action | `lib/screens/species/species_screen.dart`, `lib/widgets/species_profile_summary.dart` |
| Centered art, settings rows and Continue | `lib/screens/species/species_details_screen.dart` |
| Select species, quantity, progress bars and manual checklist | `lib/screens/incubation/incubation_setup_screen.dart`, `lib/screens/incubation/incubation_checklist_screen.dart` |
| Centered batch identity, paired day/turns, reading tiles and result actions | `lib/screens/incubation/active_incubation_screen.dart`, `lib/widgets/current_batch_overview.dart` |
| Search, staged filter sheet, compact expandable batch cards | `lib/screens/history/history_screen.dart` |
| Profile avatar, account/settings/about options, unimplemented settings feedback | `lib/screens/profile/profile_screen.dart`, `lib/screens/profile/account_settings_screen.dart` |

On a computer the workspace is capped at 520px to retain app proportions; on
phones it fills the available width. The public landing remains a responsive
website, not part of the app-style frame. Workspace styles are isolated in
`repo-ui.css`, loaded after the original website styles.

## Deliberate website-only differences

- Retains approved local signup/login/recovery, personal records and the unchanged
  `smarthatch.virtual.accounts.v1` schema/key. No clearing or migration on deploy.
- Retains Virtual incubator identity instead of claiming real Bluetooth/sensor
  updates. Empty readings remain dashes. No fabricated disconnection warning.
- Repo physical Start remains unavailable. Website Start explicitly says **Start
  Virtual Incubation**, requires checks/confirmation and affects only its local model.
- Simulation controls remain available in a collapsed disclosure, separate from
  the source-aligned monitoring/result actions. They are not physical controls.
- Physical diagnostics is explanatory only. Cloud backup/restore and unimplemented
  settings do not pretend to work. Local password reset/logout remain available.
- Profile now identifies the delivered **SmartHatch Virtual 0.5**, not the original
  repository app's 1.0.0 version. Help explains the local virtual behavior.
- Native HTML elements/SVG icons approximate Material widgets, including a staged
  filter dialog with select fields rather than Flutter's exact choice-chip widgets.
- No invented average sensor reading is added to completed records. Existing virtual
  profile numbers remain unchanged and are not newly approved physical settings.

## Landing simplification

Removed repeated journey strip, three-step process, four-feature grid and separate
signup-promise section. Kept hero, concise project introduction, final video, species
cards (Chicken/Manok, Itik, Pugo), Android/three-phone composition, project photos and
FAQs. Updated navigation/footer anchors; no dangling links to removed sections.

## Verification and deployment

- `node --check design-concepts/smarthatch/app.js`: PASS.
- Local user-flow checks: 47 PASS; layout/title/dialog checks across 320, 360, 390,
  480, 768 and 1366px with active/no-active records: 342 PASS.
- Isolated local-account storage/write-failure/duplicate-Start/cross-account checks:
  12 PASS. Test accounts never enter the upload bundle.
- Staging: 18 exact allowlisted site/config/media/APK files plus generated Vercel
  linking/ignore metadata; repository source/config/secrets are not uploaded.
- Vercel production deployment `dpl_GhmfwQNSMfDqUEagK9yfodv2aVSe`: READY, same alias.
- Public root/JS/CSS/repo-UI CSS byte hashes match staged files; root starts at
  landing, video remains no-autoplay, three-phone art is retained, removed sections
  are absent and landing anchors resolve. Source/private paths return 404.
- Public video HTTP 206 range seeking and unchanged public 0.4 APK hash: PASS.
- Original final video and 0.4 APK hashes remain as recorded in `VIRTUAL_EDITION.md`.
- Flutter build/tests NOT RUN: Flutter code was not modified or deployed. Native
  Android, real-device accessibility, backend and physical tests NOT RUN.

The older **0.4** APK retains its earlier workspace layout. Version **0.5**, built
after Kath's explicit new-APK request, includes this revised workspace. Updating
the website alone never silently replaces an installed package.
