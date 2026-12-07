# SmartHatch UI design and presentation guide

Source-grounded guide, updated 2026-10-31. Owner: Kath. This documents existing
tokens and presentation constraints; it is not a full accessibility certification.

## Styling sources

- [Design tokens](../../lib/theme/app_theme.dart): `AppColors`, `AppRadius`,
  `AppSpacing`, `AppShadows`. Reuse tokens rather than introducing competing palettes.
- [App theme](../../lib/app.dart): Material 3/light theme and Google Fonts Poppins.
- [Code lookup](PROJECT_STRUCTURE.md): locations of screens and shared widgets.

| Token | Existing value / use |
| --- | --- |
| `primary` | `#FF6B00`; bright decorative accent, not small text on light surfaces |
| `primaryDark` | `#C24E00`; readable orange and primary button background with white labels |
| `primaryDarkPressed` | `#A84200`; darker pressed/selected treatment |
| `background` / `card` | `#F9F6F0` cream / white |
| `peach` / `borderWarm` | `#FFF0E5` / `#F0E5DB` |
| `textPrimary` / `textSecondary` | `#121212` / `#5A5A5E` |
| `success` / `danger` / `warning` | `#2E7D32` / `#C62828` / `#9A5B00` |

Existing radii: card 20, pill 28, control 16, badge 999. Spacing steps:
4/8/12/16/24. Existing shadows are soft; use `AppShadows` where applicable.
Not every legacy widget is tokenized; do not claim this guide fixed them all.

## Preserve product behavior

- Preserve existing species art, Continue, History/search/filters/details and
  manual hatch entry. Per Kath's 2026-10-31 correction (D10), show species details
  directly without View/Hide Details. Browsing/Continue must not dispatch Start.
- New batches show fresh-eggs-only eligibility; do not restore prior-incubation offsets.
- Use the [species reference](../reference/SmartHatch_Final_Species_Reference.md)
  for content authority. Do not invent numeric targets from old code defaults.
- Reuse existing reading/progress/warning widgets and keep actual/target labels distinct.
- Missing, stale, invalid or unsubstantiated readings need explicit honest wording,
  not zero/target substitution or a green Normal state. Preserve channel independence.
- Keep simulator values visibly separate from physical/source-confirmed readings.
- Missing original-Start/trustworthy time evidence must not become a fabricated Day 1.
- Farmer wording should explain the safe next step without raw JSON, UUIDs,
  database jargon, privileged diagnostics or an ambiguous command-sending "retry".
- Following Kath's D11 correction, the farmer batch page is read-only monitoring
  plus manual result entry: no USB selector or actuator switches. Existing team
  diagnostics/simulator are separate under Account → Hardware diagnostics. This
  navigation separation is not an implemented authorization boundary.
- Use "Reading up to date" / "Reading time unavailable", not "Fresh" / "Unknown
  Freshness". An open batch record is not evidence of a running incubator. Unknown
  sensor/actuator states stay neutral; reserve green checks for substantiated
  outcomes, not missing data. Orange is the main action colour, neutral outlines
  are secondary navigation, and red is for errors/destructive actions.
- Species cards keep details directly visible with temperature/humidity/duration
  summaries. History uses expandable record cards; never invent average sensor
  values to imitate a reference mockup. Reuse `SpeciesIllustration` throughout.
- Per D13, Current Incubation uses one `CurrentBatchOverview`: day/duration,
  actual temperature/humidity, explicit turning counts/interval and an estimated
  hatch timestamp. Unknown values are dashes; do not replace readings with targets
  or infer turns from a timer. Day N remains uncapped beyond the duration.
- `FarmerNoticeCard` keeps the issue and next step outside the metrics card:
  amber triangle for attention, red error icon for failed/unconfirmed actions,
  green check for substantiated saved/completed outcomes, neutral info otherwise.
  Missing data is not a green Normal state, and 100% elapsed time is not Completed.
- D14's reference polish uses compact dial-style reading tiles and a shared
  selected-species preset card. Dial axes are visibly labelled chart scales only,
  never control thresholds or healthy/stable indicators. Missing readings have
  empty tracks, not zero measurements. Numeric readings are never clamped.
- The preset Change action edits selection in the local setup form and keeps the
  chosen egg quantity. Returning from the checklist resets its manual ticks;
  green ticks are not hardware verification. Keep Start unavailable until its
  actual integration gate is satisfied. Do not adopt mockup controls/capacity.

## Accessibility and checks

- Per D16, give each action group one visually dominant filled primary button;
  secondary navigation/cancel/reset is text or neutral outline. Group related
  fields/results in one section instead of scattering equally weighted controls.
- Farmer-facing action feedback is a persistent, prominent icon-bearing card:
  show profile feedback above the form/profile, saved batch results near the top
  of the destination, and scroll save errors into view. Do not rely on timed
  bottom snackbars. Warning cards use amber warning signs; errors use red icons;
  substantiated saved outcomes use green checks. Placeholders remain information,
  not errors or fabricated saves. Name known causes and safe next steps; never
  infer “hardware disconnected” from a missing adapter or unavailable readings.
- Current Incubation centers the species illustration/name, batch number and egg
  count. History keeps search/filter and compact expandable cards with grouped
  result/status and dates. Do not fabricate average temperature/humidity to fill
  the reference screenshot. Home's setup navigation reads “Start a new incubation”
  but never dispatches Start just by opening the form.

Existing token comments target 4.5:1 normal-text contrast for stated color pairs;
check the actual foreground/background combination. Do not assume a token proves
every use accessible. Pair status color with plain-language text/icons, support
large text/narrow widths and preserve semantics/focus behavior.

Relevant local tests include `species_details_ui_test.dart`,
`k10_accessibility_audit_test.dart`, `responsive_smoke_test.dart`,
`incubator_readings_test.dart` and `reading_status_states_test.dart` under `test/`.
Run the cases affected by a change. Widget/contrast tests do not establish real
Android TalkBack, hardware correctness or overall WCAG conformance.

The [farmer UI state specification](../ui/UI-02_Farmer_UI_State_Specification.md) is
explicitly a proposal. Do not silently treat all proposed screens, lifecycle
states or touch-target requirements as jointly adopted/implemented behavior.
