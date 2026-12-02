# SmartHatch — final species approval and reference record

**Record version:** 1.2  
**Recorded:** 2026-10-31  
**Content owner:** Kath — SmartHatch UI/UX owner  
**Approval status:** FINAL / APPROVED, as explicitly confirmed by Kath in conversation.  
**Numeric transcription status:** Quail incubation duration is confirmed as **18 days** by Kath's team clarification below. Other values must be transcribed from the exact previously approved source rather than reconstructed from conflicting code. This is a source-identification issue, **not a request for renewed approval**.

## 1. Kath's confirmation

Kath stated:

> “also, i have sent you chicken, duck and quail profiles right? that is already
> the final details and it was already approved i do not know why you kept
> asking me about it.”

This records Kath's confirmation that the previously supplied Chicken, Duck
and Quail profiles/details are final and approved. Do not continue to list
“Kath has not confirmed species approval” as a missing input or repeatedly ask
her to obtain the same approval again.

No adviser signature, signature date, or individual Ally/Cha vote is fabricated
by this record. The approval statement is attributed to Kath exactly as supplied.

## 2. Supported species

| App selection | Species reference used by the task plan | Content status |
|---|---|---|
| Chicken | Chicken; retain the type/profile named in Kath's approved source | Final/approved per Kath |
| Duck | Philippine Mallard Duck / Itik | Final/approved per Kath |
| Quail | Japanese Quail / Pugo | Final/approved per Kath; incubation duration **18 days** |

Do not broaden Duck or Quail support to other breeds/species because a generic
code label says Duck or Quail. Preserve original egg images and browsing flows.

### Final Quail duration — team clarification

On 2026-10-31, while discussing the Quail 17-versus-18-day discrepancy, Kath
stated: **“my team said let's use 18 days.”**

Record **18 days** as the final approved Quail incubation duration. The UI's
former 17-day default was an implementation mismatch, not an open approval
question. On 2026-10-31 it was corrected in `lib/models/species_data.dart`,
including stale/missing Quail preset duration handling. Do not request the same
duration decision again.

This duration decision does not independently change the approved lockdown day,
turning-stop boundary, humidity, heater behavior or physical completion/Stop
semantics. Elapsed-day display remains uncapped and must not automatically
declare a hatch, successful result or physical Stop at the duration boundary.

## 3. Authoritative content and how to update this file

The authority is **the exact species document/details previously supplied and
approved by Kath**, not whichever app default, controller preset, firmware
constant, manuscript draft or old audit happens to be available.

The current checkout does not contain a uniquely identified verbatim copy of
that approved numeric table. Therefore this record intentionally does **not**
promote conflicting implementation values into a purported final profile.
Quail's 18-day duration is now explicitly confirmed above. Do not silently
choose a humidity range or turning-stop boundary and attribute that choice to
Kath, or invent the remaining approved profile text.

To finish the transcription, identify the already-approved attachment's exact
filename/path (or supply its exact text if it is no longer accessible). This
does **not** require another approval round. Then copy the approved wording and
values verbatim here, retaining the source filename/revision and, where useful,
its SHA-256. Do not replace it with new biological recommendations.

For each species, preserve these fields **as the approved source expresses
them**, including ranges and qualifications rather than forcing a single value:

- Exact short and detailed farmer-facing descriptions.
- Incubation duration and any stated expected hatch window.
- Temperature target or range, including stage-specific changes if specified.
- Active-stage and lockdown humidity.
- Turning frequency and stop boundary, with the source's exact day wording.
- Lockdown/hatch-stage boundaries and any species-specific conditions.
- Egg eligibility/handling instructions included in the source.

If a control implementation detail is absent from the approved species source,
record it as a separate engineering detail; do not add it to the biological
profile or imply that species approval approved every firmware constant.

## 4. Existing local text and numbers: provenance, not replacements

### Farmer-facing descriptions currently in the app

**2026-10-31 UX supersession:** Kath subsequently rejected the disclosure step,
approval/source-alignment labels and project/pilot prose as farmer-facing species
information. D10 in `docs/instructions/DECISIONS.md` records that correction. The text below is
preserved historical copy, not the current UI. Current general-information copy
lives in `lib/models/species_descriptions.dart`; it adds no numeric profile values.
Existing numeric values have not been reconciled against the missing exact table.

`lib/models/species_descriptions.dart` contains the current short/detailed UI
copy. Its comments record earlier wording approval on 2026-10-29, separately
from numerical profiles. That copy largely explains fresh-egg eligibility,
Chicken-only physical-pilot scope and safety limitations. It is **not** a
verbatim numerical Chicken/Duck/Quail profile table and cannot reconstruct the
previously approved document by itself.

The exact current tested UI wording is retained below so this reference also
contains the species descriptions, not only their approval metadata.

#### Chicken

**Short:** Chicken eggs — the planned physical-pilot species.

**Detailed:** Use fresh, fertile chicken eggs only. The Chicken pilot requires
readiness and safety approval before use. Incubation settings must follow the
team-approved Chicken profile. Viewing details does not start incubation,
confirm fertility, or guarantee hatching.

#### Philippine Mallard Duck / Itik

**Short:** Duck eggs — included in the intended software scope; not the current
physical pilot.

**Detailed:** SmartHatch includes a Duck selection in its intended software
scope. Physical Duck incubation has not been verified for this project. The
current physical pilot is Chicken-only. Any later Duck testing requires fresh,
fertile eggs, approved profiles, and separate readiness and safety authorization.

#### Japanese Quail / Pugo

**Short:** Quail eggs — included in the intended software scope; not the current
physical pilot.

**Detailed:** SmartHatch includes a Quail selection in its intended software
scope. Physical Quail incubation has not been verified for this project. The
current physical pilot is Chicken-only. Any later Quail testing requires fresh,
fertile eggs, approved profiles, and separate readiness and safety authorization.

**Confirmed incubation duration:** 18 days. Do not interpret this as a verified
physical hatch event or substitute it for the uncapped elapsed-day counter.

### Known implementation discrepancies to reconcile against the approved source

The following table is an **inventory of current code**, not approved settings
or operating instructions:

| Species | `lib/models/species_data.dart` UI default | `lib/controllers/incubator_controller.dart` preset |
|---|---|---|
| Chicken | 21 days; 37.5 °C; single humidity value 55% | 21 days; 37.5 °C target; active 45–55%; lockdown 65–70%; lockdown Day 19 |
| Duck | 28 days; 37.5 °C; single humidity value 65% | 28 days; 37.5 °C target; active 55–60%; lockdown 70–75%; lockdown Day 26 |
| Quail | **18 days — corrected to confirmed duration**; 37.5 °C; single humidity value 58% | **18 days — matches confirmed duration**; 37.5 °C target; active 45–55%; lockdown 65–70%; lockdown Day 15 |

Other recorded implementation issues:

- `SpeciesData.fromPreset` has species-independent missing-value fallbacks.
- The legacy checklist settings write uses 55% humidity for all species.
- Controller presets contain a four-hour turning interval and heater-band
  constants. Their presence is not evidence those engineering choices were
  included in the approved species document.
- The manuscript copy named
  `SmartHatch-An-Automated-Multi-Species-Egg-Incubator-correction.docx` explicitly
  calls its table an initial reference. It must not be selected as Kath's final
  approved source merely because its filename says correction.

These are **implementation/source-alignment issues**, not grounds to repeatedly
question Kath's stated approval. Correct them later against the identified
approved source under the applicable implementation scope.

## 5. Approval is separate from hardware and data verification

- Approved targets are not sensor measurements.
- Species/document approval does not establish that a firmware image is flashed
  or that the physical incubator applies those settings correctly.
- No change to the selected HC-05 → Android → authorized Supabase architecture.
- The existing fresh-eggs-only scope and confirmed-Start/elapsed-day rules remain.
- The Chicken-first physical-pilot boundary remains unless separately changed;
  approved Duck/Quail content does not itself authorize their physical trials.
- Electrical clearance, hardware tests, acquisition validity, source/batch
  mapping and freshness rules remain separate integration requirements.

Creating versions 1.0/1.1 of this document alone changed no application or task
status. The later 1.2 continuation corrected Quail UI/preset duration to 18 days,
added tests and recorded the description approval in the portal. It did not
change firmware, database rows, physical state or production target-approval
flags. See dated reports in `docs/kath_execution/reports/` for actual task scope.

## 6. Relationship to older reports

Earlier audits and task reports saying approval was not available are historical
evidence of what those sessions had. Preserve their bodies and dates. For future
work, cite this **2026-10-31 confirmation** rather than repeating the obsolete
claim that Kath has not confirmed approval.

Profile-task completion must later distinguish:

1. Kath's final approval confirmation — recorded here.
2. Exact approved wording/value transcription — requires identification of the
   existing approved source, not new approval.
3. App/backend/firmware alignment — implementation and comparison work.
4. Physical behavior — requires its own authorized test evidence.

## Change log

| Version | Date | Change |
|---|---|---|
| 1.0 | 2026-10-31 | Recorded Kath's explicit final species approval; established one updateable reference; separated exact-source transcription, implementation mismatches and physical verification. |
| 1.1 | 2026-10-31 | Recorded Kath's team clarification: final Quail incubation duration is 18 days. The 17-day UI default is an implementation mismatch, not a pending approval. No other stage/control value changed. |
| 1.2 | 2026-10-31 | Quail UI/default/name-lookup and stale/missing preset duration corrected to 18; targeted regression 23/23 passed. Preserved the user's screen/model refactor. No other profile values, stage boundaries or hardware behavior changed. |
