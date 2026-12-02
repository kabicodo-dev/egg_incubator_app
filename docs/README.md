# Documentation index

## Current execution and release status

- [Consolidated backlog — statuses, owners, dependencies and pending choices](planning/CONSOLIDATED_BACKLOG.md)
- [2026-12-02 local release/preservation audit](planning/RELEASE_AUDIT_2026-12-02.md)

## Shared project instructions — read first

- **[All instructions and shareable ZIP — one folder](instructions/README.md)**

- [Repository AI/team working rules](instructions/GLOBAL.md)
- [Project context and ownership](instructions/PROJECT_CONTEXT.md)
- [Current standalone incubation and received Ally/Cha responses](handoff/2026-11-01/running-batch/README.md)
- [Decision register: settled answers and qualifications](instructions/DECISIONS.md)
- [Selected architecture versus current implementation](instructions/ARCHITECTURE.md)
- [UI design guide](instructions/DESIGN_GUIDE.md)
- [Pending Ally/Cha instruction review requests](instructions/INSTRUCTION_REVIEW.md)

## Finding application code

- [Project structure and screen-by-screen code lookup](instructions/PROJECT_STRUCTURE.md)
- [Project README and running instructions](../README.md)

## Browse by purpose

| Folder | Contents |
| --- | --- |
| [reference/](reference/) | Species approval and reference records |
| [contracts/](contracts/) | Versioned communication and decision contracts, including drafts |
| [ui/](ui/) | Farmer UI states, offline recovery and wire compatibility designs |
| [hardware/](hardware/) | Connection readiness, sensor validation and firmware confirmation |
| [security/](security/) | Session ownership audit and security task register |
| [planning/](planning/) | Remaining inputs and decision proposals |
| [reviews/flutter/](reviews/flutter/) | Flutter compatibility, UI and task-closure reviews |
| [reviews/ally/](reviews/ally/) | Reviews of Ally's packet and completion reports |
| [research/](research/) | ISO 25010 questionnaire in Markdown and Word formats |
| [contract-review/](contract-review/) | Existing contract-review package; preserved separately |
| [kath_execution/](kath_execution/) | Task execution reports, generators and local evidence |
| [review-evidence/](review-evidence/) | Review fixtures and archived evidence packages |
| [handoff/](handoff/) | Dated owner-specific requests, packets and packet builder |
| [video/](video/) | Video deliverables, captions, scripts and rendering assets |

## Common starting points

- [Final species reference](reference/SmartHatch_Final_Species_Reference.md)
- [Remaining non-species inputs](planning/SmartHatch_Remaining_NonSpecies_Inputs.md)
- [Hardware readiness](hardware/hardware_readiness.md)
- [Sensor validation](hardware/hardware_sensor_validation.md)
- [Firmware review — `bulb_fa_humifier.ino` and open questions for Ally](handoff/2026-11-09/bulb-fa-humifier-review/README.md)
- Data communication contract draft: separate amendment review pending
- Shared incubator access agreement: approved v0.2, preserved in the shared-access
  implementation PR (v0.1 draft preserved here)
- [Consolidated decision contract](contracts/SmartHatch_K06_Consolidated_17_Decision_Contract_v0.3.md)
- [Farmer UI state specification](ui/UI-02_Farmer_UI_State_Specification.md)
- [Offline start and recovery](ui/UI-02_Offline_Start_And_Recovery.md)
- [Security tasks](security/SECURITY-TASKS.md)

A document's own approval/version notes remain authoritative. Filing a document
under `contracts/` or linking it here does not approve a draft or change a decision.

## Generated reports

Generated task-report exports remain outside this documentation-preservation PR
until their provenance and publication scope are reviewed separately.

## Following older references

The 2026-10-31 documentation cleanup moved 25 formerly loose documents into the
folders above. [FILE_LOCATIONS.json](FILE_LOCATIONS.json) maps every old
repository-relative path to its new path. Search a filename there when an older
report, portal entry or ZIP manifest refers to `docs/<filename>`.

Historical prose, evidence hashes and existing ZIP contents were not rewritten.
Clickable relative links were adjusted where needed. Existing `contract-review/`
copies were retained; they are not silently merged with similarly named UI files.
Likewise, old `lib/main.dart` line numbers remain historical; use the code lookup
guide for current source locations.

## Adding documents

- Choose the matching purpose folder rather than adding a loose file here.
- Keep original filenames, version labels and dates for traceability.
- Keep new evidence beside the task/review it supports; do not overwrite old proof.
- Coordinate firmware documentation with Ally and database documentation with Cha.
- Keep scripts and their input/output assets together unless their path handling
  is updated and checked. In particular, existing video and evidence bundles stay intact.
