# Where to find the code

The application used to keep its screens, models and widgets in a single
9,609-line `lib/main.dart`. They now live in ordinary Dart files with explicit
imports. This is an organizational refactor, not a redesign of the UI or hardware
behavior.

## Quick lookup

| What you want to change | File or folder |
| --- | --- |
| Startup, environment loading, Supabase initialization | `lib/main.dart` |
| App-wide theme setup and initial route | `lib/app.dart` |
| Landing page / onboarding slides | `lib/screens/onboarding/landing_page.dart` |
| Bottom navigation and tab switching | `lib/navigation/main_navigation.dart` |
| Home page and its summary cards | `lib/screens/home/home_screen.dart` |
| Species list and selection cards | `lib/screens/species/species_screen.dart` |
| Species details and expand/collapse | `lib/screens/species/species_details_screen.dart` |
| Egg quantity and incubation setup | `lib/screens/incubation/incubation_setup_screen.dart` |
| Pre-start checklist | `lib/screens/incubation/incubation_checklist_screen.dart` |
| Saved-start confirmation page | `lib/screens/incubation/incubation_started_screen.dart` |
| Active batch page | `lib/screens/incubation/active_incubation_screen.dart` |
| Finish Batch dialog and validation | `lib/dialogs/finish_batch_dialog.dart` |
| History list, filters and batch cards | `lib/screens/history/history_screen.dart` |
| Saved batch details | `lib/screens/history/batch_details_screen.dart` |
| Profile, editing and account settings | `lib/screens/profile/` |
| Incubator + Brooder operator console (preview until contracts are bound) | `lib/screens/hardware/chamber_console_page.dart` |
| Isolated chamber console UI preview entry (no Supabase/credentials/hardware) | `lib/chamber_console_preview.dart` |
| Chamber console models, controller and command-port seam | `lib/models/chamber_console_models.dart`, `lib/controllers/chamber_console_controller.dart`, `lib/services/chamber_control_port.dart` |
| Legacy hardware console and simulator UI | `lib/screens/hardware/incubator_dashboard_page.dart` |
| Serial connection, live-status and chamber console widgets | `lib/widgets/hardware/` |
| Temperature / humidity gauges | `lib/widgets/gauges/` |
| Shared labels, badges and detail rows | `lib/widgets/common/` |
| Egg illustrations | `lib/widgets/species_illustration.dart` |
| Species defaults, preset parsing and species lookup | `lib/models/species_data.dart` |
| Saved batch parsing | `lib/models/batch_data.dart` |
| Fresh-eggs-only notice | `lib/constants/incubation_notices.dart` |
| Shared batch-to-screen navigation helpers | `lib/navigation/incubation_routes.dart` |
| Receipt-based reading adapter / hatchability formatting | `lib/utils/` |

## Existing application layers

- `lib/controllers/`: application state and hardware coordination.
- `lib/services/`: Supabase access, transport and protocol handling.
- `lib/models/`: data structures and derived calculations.
- `lib/theme/`: shared colors and styling tokens.
- `lib/widgets/`: reusable UI components, including reading and progress displays.
- `test/`: unit and widget regression tests.
- `assets/`: images and other bundled resources.
- `arduino/`: device firmware.
- `supabase/`: database-related project files.

Screen-specific small widgets stay beside their screen. Widgets used across
screens belong in `lib/widgets/`. Shared widgets that were private in the old
single file now have public names so other files can import them; their State
classes remain private.

`lib/app_exports.dart` preserves the original public API for existing imports of
`main.dart`. For new code, import the owning file directly rather than adding
everything to this compatibility barrel.

## Documents and generated files

Start at [the documentation index](../README.md) for reports and contracts. The
existing generated `SmartHatch_Kath_*` deliverables remain at the project root
because their generator and recorded handoff paths currently depend on those
locations. Historical reports retain their original file/line references; use
the lookup table above when following an old `main.dart` reference.

Flutter's `android/`, `ios/`, `linux/`, `macos/`, `web/` and `windows/` directories
are normal platform scaffolding. Do not move them into another folder.
`build/` and `.dart_tool/` are generated output, not places to edit source code.

## Keeping things organized

1. Put a new page in the matching feature folder under `lib/screens/`.
2. Keep startup code in `main.dart`; do not add screens or data models there.
3. Reuse controllers/services rather than putting transport or database code in
   a new shared widget.
4. Keep historical evidence unchanged; add new dated reports under `docs/`.
5. Run `flutter analyze --no-pub` and `flutter test --no-pub` after changes.
