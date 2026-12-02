# SmartHatch: An Automated Multi-Species Egg Incubator System
## System Evaluation Questionnaire
### Researcher-developed instrument aligned with ISO/IEC 25010:2023

**Draft for adviser and expert validation — 45 statements across nine quality characteristics.**

This questionnaire evaluates the demonstrated SmartHatch application and connected prototype. It is adapted from the existing SmartHatch questionnaire and informed by the ISO/IEC 25010:2023 product quality model. These are researcher-written items, not an official ISO questionnaire or a certification instrument. Five items per characteristic do not exhaustively measure every ISO subcharacteristic.

## Part I. Respondent and Evaluation Profile

Name (optional): ______________________________    Date: __________________

Respondent group: [ ] IT Expert  [ ] Agricultural Expert  [ ] Poultry Farmer  [ ] Other: __________

Relevant experience: [ ] Under 1 year  [ ] 1–3 years  [ ] 4–6 years  [ ] 7–10 years  [ ] Over 10 years

Have you personally participated in egg incubation? [ ] Yes  [ ] No

Evaluation activities (check all that apply):

[ ] Application used personally  [ ] Application demonstration observed

[ ] Connected physical prototype demonstrated  [ ] Historical records reviewed

[ ] Technical documentation/code reviewed  [ ] Controlled test results reviewed

[ ] Other: ______________________________________________________________

Application version/build: __________________    Device/OS: __________________

Hardware/firmware version, if applicable: ___________________________________

Demonstration date and duration: __________________________________________

Evidence/demo/test reference, if available: __________________________________

## Part II. System Evaluation

**Instructions:** Based on your use of SmartHatch, the demonstration, and the evidence provided, mark ONE response per statement using the five-point scale below. If you need clarification or further demonstration to judge a statement, ask the evaluator before answering. If a demonstrated function failed to meet the statement, use Disagree or Strongly Disagree. Neutral means neither agreement nor disagreement; it does not mean that the function was not observed or understood.

**Scale:** 5 = Strongly Agree (SA); 4 = Agree (A); 3 = Neutral (N); 2 = Disagree (D); 1 = Strongly Disagree (SD).

**Technical items [T]:** Intended for qualified technical reviewers using documentation, code, logs, or controlled tests. The evaluator should assign these items only to reviewers with the relevant expertise and provide the evidence needed to assess them. Agricultural experts may assess species-specific settings and safety evidence within their expertise.

A brief demonstration cannot establish full-cycle reliability, hatchability, energy efficiency, security assurance, or physical safety. Do not infer these outcomes from interface appearance. Any fault or hazard demonstration must be conducted by qualified personnel using simulation or a controlled, safe test setup; respondents must not create hazardous conditions.

### 1. Functional Suitability

Evaluates whether the demonstrated functions meet SmartHatch's intended incubation tasks and produce correct results.

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 1.1 | The application allows me to select the intended egg species: chicken, duck, or quail. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 1.2 | The application records the egg quantity I enter correctly. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 1.3 | When previously incubated eggs are selected, the application uses the entered completed incubation days correctly in the displayed batch progress. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 1.4 | The displayed temperature and humidity values match the reference readings supplied during the demonstration, within the stated acceptable tolerance. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 1.5 | The demonstrated automatic egg-turning schedule follows the requirements specified for the selected species and incubation stage. | [ ] | [ ] | [ ] | [ ] | [ ] |

### 2. Performance Efficiency

Evaluates responsiveness and resource use under the stated demonstration or test conditions. Resource-use claims require measurements.

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 2.1 | The application's main screen opens without a delay that interferes with my task. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 2.2 | The application responds promptly when I select a species or enter batch information. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 2.3 | Live sensor readings refresh within the update interval stated for the demonstration. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 2.4 | Incubation history opens within the stated acceptable response time at the tested record volume. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 2.5 | [T] Measured application resource use remains within the project's stated limits on the tested device. | [ ] | [ ] | [ ] | [ ] | [ ] |

### 3. Compatibility

Evaluates information exchange with connected components and operation alongside other software.

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 3.1 | The application successfully receives sensor data from the connected SmartHatch controller through the supported connection. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 3.2 | A demonstrated control command is correctly interpreted by the connected controller. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 3.3 | The controller's command acknowledgement is correctly reflected in the application's displayed control status. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 3.4 | Incubation records retrieved from the configured data service preserve the values originally saved. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 3.5 | [T] SmartHatch and the other applications included in the coexistence test continue to perform their required tasks while running together on the same device. | [ ] | [ ] | [ ] | [ ] | [ ] |

### 4. Interaction Capability

Evaluates how well the interface supports users in learning and completing tasks. This is the 2023 characteristic corresponding to the earlier product-model heading “Usability.”

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 4.1 | The application's screen layout and navigation make the next step in my task clear. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 4.2 | Text, labels, buttons, and important status information are easy to read on the tested device. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 4.3 | The instructions help me understand how to prepare an incubation batch. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 4.4 | Validation messages explain how to correct invalid incubation setup entries. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 4.5 | I can clearly distinguish target settings from actual sensor readings and unavailable readings. | [ ] | [ ] | [ ] | [ ] | [ ] |

### 5. Reliability

Evaluates consistent operation and recovery within the observed or tested period, not untested full-cycle performance.

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 5.1 | During the evaluation, the application operates without unexpectedly closing or freezing. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 5.2 | The selected species, egg quantity, and setup information remain consistent when I navigate between screens. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 5.3 | During the controlled app-connection interruption test, the physical controller continues the required automatic incubation functions. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 5.4 | After the demonstrated connection interruption is resolved, the application resumes displaying current sensor readings. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 5.5 | After the demonstrated application restart, previously saved incubation records remain retrievable without unintended changes. | [ ] | [ ] | [ ] | [ ] | [ ] |

### 6. Security

Evaluates protection against unauthorized access or alteration. These items require technical evidence, not assumptions based on the presence of a login screen. Identity may be managed through a session rather than a visible username/password login.

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 6.1 | [T] The configured access controls prevent an unauthorized user or session from reading protected incubation records. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 6.2 | [T] The configured access controls prevent unauthorized changes to protected incubation records. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 6.3 | [T] Requests to protected system functions are checked against a valid authorized identity or session. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 6.4 | [T] Network communication carrying protected SmartHatch data uses the encrypted transport required by the project's security specification. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 6.5 | [T] The system rejects the unauthorized control requests included in the security test without changing actuator states. | [ ] | [ ] | [ ] | [ ] | [ ] |

### 7. Maintainability

Evaluates how readily qualified maintainers can understand, diagnose, modify, and test SmartHatch. General users should not rate internal software structure without suitable expertise and evidence.

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 7.1 | [T] The reviewed separation of interface, incubation logic, and hardware communication allows a change to one component with limited impact on the others. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 7.2 | [T] Shared incubation or communication components can be reused without duplicating their implementation. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 7.3 | [T] The available diagnostic information is sufficient to locate the cause of the demonstrated fault. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 7.4 | [T] The reviewed configuration or code structure allows a species profile to be modified without unrelated code changes. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 7.5 | [T] The available tests allow a maintainer to verify that a demonstrated change has not broken the affected functions. | [ ] | [ ] | [ ] | [ ] | [ ] |

### 8. Flexibility

Evaluates adaptation, installation, scaling, and replacement in supported environments. The 2023 model uses “Flexibility” rather than the earlier characteristic “Portability.” A Flutter codebase alone does not prove support for every platform or hardware connection.

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 8.1 | SmartHatch can be configured for the demonstrated supported egg species without reinstalling the application. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 8.2 | [T] The functions declared for each supported device/operating-system configuration work in the tested configurations. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 8.3 | [T] The application can be installed successfully on the tested supported device by following the provided installation instructions. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 8.4 | [T] The system can accommodate the increased historical-record volume specified in the scaling test without changing its intended operation. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 8.5 | [T] In the documented replacement test, a replacement application version can use the existing saved incubation data without loss of required information. | [ ] | [ ] | [ ] | [ ] | [ ] |

### 9. Safety

Evaluates controls intended to reduce harm to people, property, or the environment during system operation. Incubation-quality checks alone do not establish physical safety. Use safe simulations or documented controlled test evidence for fault conditions.

| No. | Indicator / Statement | 5 SA | 4 A | 3 N | 2 D | 1 SD |
| --- | --- | --- | --- | --- | --- | --- |
| 9.1 | The demonstrated system rejects a control setting that exceeds the documented safe operating limits. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 9.2 | The system clearly identifies the sensor-failure condition used in the safe test as a condition requiring operator attention. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 9.3 | The demonstrated overheating warning clearly tells the operator what protective action to take. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 9.4 | [T] In the controlled fault test, the heating equipment enters the documented safe state to reduce the risk of injury or property damage. | [ ] | [ ] | [ ] | [ ] | [ ] |
| 9.5 | [T] When the app and controller are connected, app commands cannot override the controller's documented critical safety limits. | [ ] | [ ] | [ ] | [ ] | [ ] |

## Part III. Open-Ended Questions

1. Which SmartHatch function was most helpful or easiest to use? Why?

________________________________________________________________________

2. Which function or screen needs improvement or was unclear?

________________________________________________________________________

3. Did you observe any incorrect information, unexpected behavior, or safety concern? Please describe what happened.

________________________________________________________________________

4. Other remarks or recommendations:

________________________________________________________________________

**Thank you for your participation!**

## Researcher / Adviser Notes — Not Part of the Respondent Rating Form

### Administration and evidence

- Retains the original respondent groups and uses the adviser's requested five-point agreement scale, with Neutral as the midpoint and no Not Observed response option. The original 19 statements have been expanded and revised into 45 statements: five per characteristic.
- The original “Usability” heading becomes “Interaction Capability.” The five added characteristics are Compatibility, Security, Maintainability, Flexibility, and Safety.
- Define the tested build, supported platforms, expected sensor-update interval, reference instruments/tolerances, resource limits, record volumes, security requirements, and safety limits BEFORE administration. Record the criteria and test references; do not choose thresholds after seeing results.
- Give respondents a common task sequence: select species; enter quantity and prior incubation days; review validation and progress; view live readings; observe a supported control command and its acknowledgement; revisit records. Add safely supervised connection-loss/recovery and safety demonstrations where available.
- For prior-incubation questions, compare the displayed progress against a worked example. For temperature/humidity questions, provide an independently checked reference and stated tolerance. A plausible-looking value is not evidence of correctness.
- Collect technical ratings from qualified reviewers. Provide architecture/configuration documents, diagnostic logs, test results, installation/replacement procedures, and scoped security/safety evidence as relevant. Do not substitute a farmer's confidence for a technical review.
- Features that are absent are not assumed to exist by inclusion in this draft. If a required feature is tested and fails, respondents should disagree. Provide sufficient demonstration and evidence before requesting ratings. If an item still cannot be judged, do not force a rating or substitute Neutral; record the coverage gap separately and handle any unanswered item under the predefined missing-data rule. Agree on reviewer assignments and any non-applicable-item revisions with the adviser before the final study, not after collecting responses.
- Physical operation is not identical across platforms. Distinguish application availability from USB hardware-control support, and distinguish live sensor data from simulated or disconnected states.
- Treat these as evidence-based agreement ratings, not objective proof that a security or safety control is adequate. Supplement ratings with test outcomes and incident records.

### Scoring and reporting

- Code SA = 5, A = 4, N = 3, D = 2, SD = 1. Neutral is a valid midpoint rating. Treat unanswered or unassigned items as missing, never as zero or automatically as Neutral.
- For an individual respondent, compute a characteristic mean as the sum of valid ratings divided by the number of valid rated items in that characteristic.
- A proposed rule for adviser approval is to report a respondent's characteristic mean only when at least 4 of its 5 items have valid ratings. Apply the chosen rule consistently and state it in the methodology.
- Report each item's valid response count and any unanswered or unassigned item counts, alongside characteristic summaries and respondent-group breakdowns. If no valid rating exists, report “Not evaluated,” not a numerical score.
- Do not silently compare characteristic means based on different respondent groups or item coverage. Security and Maintainability will often rely primarily on IT experts.
- Do not automatically combine all nine characteristics into a single overall score. If an overall composite is required, predefine its weighting, missing-data rule, and rationale with the adviser.
- No verbal mean-score bands are prescribed by this draft. If the institution requires bands, agree on them before analysis; they are not ISO-prescribed pass/fail thresholds.

### Validation before deployment

Have the adviser and relevant software-quality, agricultural, and hardware/safety reviewers assess item relevance, clarity, category alignment, and evidence requirements. Pilot the form with representative respondents. Assess reliability for intended scales using an appropriate sample and method; do not claim the instrument is validated merely because it is aligned with ISO/IEC 25010. This short instrument samples each characteristic and does not cover every subcharacteristic.

### Reference

ISO/IEC. (2023). *ISO/IEC 25010:2023: Systems and software engineering — Systems and software Quality Requirements and Evaluation (SQuaRE) — Product quality model.*

Publisher overview: https://webstore.iec.ch/en/publication/90024

Edition-change reference: https://assets.vde-verlag.de/iec-normen/preview-pdf/info_isoiec25010%7Bed2.0%7Den.pdf
