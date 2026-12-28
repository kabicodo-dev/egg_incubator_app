# SmartHatch: An Automated Poultry Egg Incubator

Revised presentation: `SmartHatch_Final_Defense_REVISED.pptx`. The previous DRAFT file is preserved.

Design reference: the team’s `about smarthatch (final).mp4`. Poppins and colors match the Flutter app theme. Text, diagram nodes, connectors and captions are editable. Video excerpts are raster images.

The user’s title and objectives supersede the previous presentation wording only. The full supplied objectives are preserved in slide 4 speaker notes; the visible slide summarizes them. No implementation, contract adoption, native/physical readiness or test completion is implied.

Replace the cover details; align the methodology with the approved manuscript; add academic citations and measured results. App excerpts are historical demo previews, not verified current operation. No system/hardware tests were run.

Poppins must be available on the presentation computer; the exported PDF preserves the rendered appearance.

## Figures

1. Prototype chamber layout (actual photo; labels from the team video).
2. Selected system architecture.
3. Cloud-monitoring responsibilities (conceptual).
4. Development and verification flow.
5. Local feedback-control loop (conceptual).
6. Species-based stage management (conceptual).
7. Manual hatch-result recording (process, not an API contract).
8. Test levels and required evidence (plan, not results).

## 01 — SmartHatch: An Automated Poultry
Egg Incubator

- [Researchers • Program • Institution]
- [Adviser • Defense date]

**Speaker notes:** Use the user-confirmed title: SmartHatch: An Automated Poultry Egg Incubator. The layout follows the supplied about smarthatch (final).mp4. Development is ongoing; this is not a final results claim.

## 02 — Small-scale farming. Real challenges.

- Temperature and humidity can vary.
- Monitoring takes time and attention.
- Eggs need regular turning.

**Speaker notes:** Frame these as the problem addressed by the project, as in the video. Add the actual supporting literature from the approved manuscript; no farmer survey or measured labor reduction is claimed.

## 03 — Meet SmartHatch. Designed to help.

- Temperature and humidity regulation
- Scheduled automatic egg turning
- Species-based batch management

**Speaker notes:** These are the intended system capabilities, not proof of completed integration. The actual prototype photo documents appearance only. Explain why these functions were selected.

## 04 — Objectives of the Study

- Develop SmartHatch to let users select an egg type through a mobile app and automatically maintain its required temperature and humidity.

**Speaker notes:** User-supplied objectives; summarized on the slide without replacing their scope. General objective: To develop SmartHatch: An Automated Poultry Egg Incubator that allows users to select the egg type via a mobile application and automatically maintains the required temperature and humidity for their selected egg type.

Specific objectives:
1. To design and develop an automated multi-species egg incubator capable of supporting chicken, duck, and quail eggs using an Arduino-based control system and species-specific incubation parameters.
2. To implement an automated incubation control system that monitors and regulates temperature and humidity, performs scheduled egg turning, and automatically manages the lockdown period according to the selected egg species.
3. To develop an Android-based mobile application with cloud-based monitoring that allows users to select the egg species, remotely monitor incubation conditions and system status, and receive notifications regarding relevant system conditions or errors.

These are objectives, not claims of completed implementation or verification. Automatic lockdown does not mean automatic physical Stop or completion at the species duration. Notification and remote-monitoring delivery remain subject to implementation and testing.

## 05 — Different eggs. A defined scope.

- Chicken, Philippine Mallard Duck, and Japanese Quail in the app.
- Fresh, fertile eggs for new batches.
- Chicken-first physical pilot.

**Speaker notes:** Species content approval is recorded. This does not authorize physical Duck or Quail trials. Existing SmartHatch History must be preserved. Initial access is one designated authorized installation, not public registration.

## 06 — Three chambers. One prototype.

- Candling, incubation, and brooding spaces
- App-linked automation focuses on incubation.
- Photo shows the actual project enclosure.

**Speaker notes:** Figure 1 annotates the actual project photo using the chamber labels in the supplied video. Do not imply that all chambers have automated app control. Ally should confirm exact component and chamber labels before defense. A lit bulb in a photo is not validation of electrical safety or control behavior.

## 07 — Local control. Connected records.

- The Uno handles autonomous control.
- HC-05 links the controller to Android.
- The app connects to authorized Supabase records.

**Speaker notes:** Selected route: autonomous Uno → HC-05 Classic SPP → Android Flutter → authorized Supabase. The full Android Bluetooth bridge is not established in this checkout; the existing interface is a preparation seam. USB implementation is not Android Bluetooth evidence.

## 08 — Near the controller. Connected to the cloud.

- Android bridges the local Bluetooth connection.
- Cloud-backed views support remote monitoring.
- System notifications are an objective to implement and verify.

**Speaker notes:** Figure 3 is a logical responsibility diagram for objective 3, not an implemented notification service or a connection test. Cloud access requires internet and authorized access. The Android bridge must be near the HC-05 for Bluetooth; cloud monitoring does not extend Bluetooth range. The cloud-backed app view is a logical role, not approval for additional user installations. Initial scope remains one designated authorized installation. Notification transport, background behavior, delivery, and permissions are not selected by this diagram.

## 09 — Build. Check. Then integrate.

- Start with requirements and component design.
- Develop the hardware and app in parallel.
- Verify the integrated system before evaluation.

**Speaker notes:** This is an engineering workflow summary, not an assertion of a completed methodology. Align the formal research method and procedures with the approved manuscript. Physical testing needs separate readiness authorization.

## 10 — Your batch. Your overview.

- Start from the Home screen.
- See the current batch and connection state.
- Open the monitoring view when needed.

**Speaker notes:** Visual extracted from the supplied video at 55 seconds. It is an app preview with demo data, not a fresh screenshot or a live connected demonstration. Explain the navigation rather than claiming successful hardware Start.

## 11 — Choose the egg. Know the species.

- Browse Chicken, Duck, or Quail.
- Read the species information before setup.
- Use the approved profile for that species.

**Speaker notes:** Use the project’s actual species illustrations. The video has an obsolete 17-day Quail label; it has intentionally not been reused. The confirmed Quail duration is 18 days. Do not infer other approved numeric values from legacy screenshots.

## 12 — A profile first. A batch next.

- Show duration, temperature, and humidity clearly.
- Keep species information easy to find.
- Do not confuse a target with a sensor reading.

**Speaker notes:** The right-hand layout is an editable presentation diagram, not an app screenshot. Quail duration is confirmed as 18 days. The exact already-approved numeric source must be transcribed for remaining settings; do not use conflicting defaults as authority.

## 13 — A focused 12-egg prototype.

- Choose a preset quantity or enter a custom value.
- Review the number before continuing.
- Keep the batch within the prototype’s stated capacity.

**Speaker notes:** The 12-egg capacity and quantity screen are shown in the supplied video at 75 seconds. Attribute this as the prototype’s stated design capacity; it is not a measured hatch-performance result. Confirm the final physical capacity with Ally.

## 14 — Check first. Then begin.

- Check cleanliness and egg placement.
- Check the water supply.
- Review temperature and humidity before Start.

**Speaker notes:** Preview extracted at 88 seconds. A user checklist is not an automatic component diagnosis or a safety certification. Completing it does not prove physical readiness or confirm that a Start command was applied.

## 15 — Follow the batch. Not just the screen.

- Display the incubation day from confirmed Start.
- Monitor temperature and humidity when available.
- Keep targets separate from actual readings.

**Speaker notes:** The right-hand video excerpt at 104 seconds shows waiting-for-data readings, not fabricated live values. Day N must use original confirmed Start and trustworthy elapsed time: floor(elapsed / 24 hours) + 1. App launch and cloud insertion do not establish Start.

## 16 — Information. Not guesswork.

- Keep the connection state visible.
- Show unavailable readings as unavailable.
- Do not treat an acknowledgement as Running.

**Speaker notes:** These are evidence distinctions, not an assertion that every production adapter is complete. Acquisition time differs from receipt time. Cloud Active, command ACK, confirmed Running, and physical operation are separate claims.

## 17 — Automation. Where it belongs.

- Local sensing and control stay with the Uno.
- Turning follows the selected approved schedule.
- The app presents information and records.

**Speaker notes:** The graphic represents selected responsibility boundaries. It is not a completed disconnect/recovery test. Do not claim that offline behavior or recovery is verified without matching firmware and actual test evidence.

## 18 — The right stage. For the selected species.

- Apply the selected species profile.
- Manage turning and lockdown by the approved stage rules.
- Expected duration does not trigger automatic Stop.

**Speaker notes:** Figure 6 is a conceptual stage-management flow for specific objective 2. Use the exact approved species parameters and trustworthy original Start/elapsed evidence. Do not invent numerical lockdown thresholds, temperature/humidity targets or turning-stop boundaries. Stage transition is not a hatch event and does not automatically mark Completed or physically Stop the controller. This diagram is not an implemented lifecycle wire contract.

## 19 — The hatch count. Recorded by the farmer.

- Enter the number of eggs that hatched.
- Keep the result with its original batch.
- Saving a result is not a physical Stop.

**Speaker notes:** The video’s legacy Finish Batch dialog implies completion behavior and includes a simulated 75 percent result. Neither is reused here. The design rule is manual hatch-count recording; do not infer physical Stop or automatic batch completion from saving a result.

## 20 — Every batch leaves a record.

- Review previous SmartHatch batches.
- Keep species, dates, and outcomes together.
- Use recorded outcomes—not assumed success.

**Speaker notes:** History visual is from the supplied video at 130 seconds and contains sample records. It is labeled demo data, not a real hatch trial. Preserve existing History. Legacy completion statuses in this preview do not prove physical Stop.

## 21 — Test the parts. Then the whole system.

- Check app behavior and data validation.
- Verify the Android–controller–cloud path.
- Measure the physical prototype under controlled conditions.

**Speaker notes:** Planned tests, not executed results. Specify exact acceptance tolerances, instruments, versions, durations, and observed outcomes with owners. Chicken pilot requires separate clearance. This presentation-generation task runs no system or hardware tests.

## 22 — Let users evaluate what they actually see.

- Use the draft ISO/IEC 25010:2023-aligned instrument.
- Include qualified reviewers for technical items.
- Report feedback only after data collection.

**Speaker notes:** Existing draft: 45 researcher-written items across nine quality characteristics. Not an official ISO instrument or certification. Adviser/expert validation, sampling and scoring remain to be confirmed. Item 1.3 currently mentions previously incubated eggs; align it with fresh-eggs-only scope before use. No respondent counts or ratings are invented.

## 23 — What is here. What comes next.

- App screens and component source are present.
- The selected architecture is documented.
- Full integration and physical evidence are still needed.

**Speaker notes:** Snapshot is limited to the inspected checkout and dated project records, not other team members’ work. ClassicSppByteTransport explicitly is not a Bluetooth implementation. Local firmware and migration files do not prove flashed firmware or deployed database state.

## 24 — Results belong here. After testing.

- Insert measured sensor and control results.
- Add integration outcomes and evaluator feedback.
- Explain failures and limitations alongside successes.

**Speaker notes:** This slide is intentionally marked pending and must not be presented as completed findings. Replace the right-hand rows with real results, methods and test references after testing. Include firmware, build, device, dates and sample sizes. No hatchability, energy savings or reliability claims can be made from a brief interface demo.

## 25 — The design is defined. Validation comes next.

- Complete the selected system integration.
- Run the authorized Chicken-first evaluation.
- Base final conclusions on the evidence collected.

**Speaker notes:** This is a provisional development conclusion. Update after actual results. It does not claim improved hatchability, reduced labor, security assurance, energy efficiency, or completed physical safety verification.

## 26 — SmartHatch. Thank you.

- An Automated Poultry Egg Incubator
- Questions and discussion

**Speaker notes:** Title: SmartHatch: An Automated Poultry Egg Incubator. Invite panel questions. Be ready to distinguish what works in the current build, what is planned, and what has been measured. Do not describe planned integration or recovery as a proven feature.

## 27 — Sources behind the presentation.

- Visual reference: about smarthatch (final).mp4
- Project records and source inform the status slides.
- Add the manuscript’s complete academic references.

**Speaker notes:** Internal sources: docs/PROJECT_CONTEXT.md; docs/DECISIONS.md; docs/ARCHITECTURE.md; docs/PROJECT_STRUCTURE.md; docs/reference/SmartHatch_Final_Species_Reference.md; docs/research/SmartHatch_ISO25010_2023_Questionnaire.md; lib/services/classic_spp_byte_transport.dart. Academic references and exact approved manuscript text must be added; no literature citations are fabricated.
