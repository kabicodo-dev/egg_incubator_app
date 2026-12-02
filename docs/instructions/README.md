# SmartHatch instructions — one maintained file per subject

All maintained shared instructions are in this folder. There is no combined
`ALL_INSTRUCTIONS.md` and no second editable copy elsewhere.

## Read separately

| File | Purpose |
| --- | --- |
| [GLOBAL.md](GLOBAL.md) | Project-wide working rules and safeguards |
| [PROJECT_CONTEXT.md](PROJECT_CONTEXT.md) | Product, owners and current operating situation |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Selected system direction, responsibilities and implementation gaps |
| [DECISIONS.md](DECISIONS.md) | Recorded answers, approval qualifications and supersession |
| [FLUTTER.md](FLUTTER.md) | Kath's Flutter implementation instructions |
| [ARDUINO.md](ARDUINO.md) | Ally's hardware/firmware guidance; owner review pending |
| [BACKEND.md](BACKEND.md) | Cha's backend guidance; owner review pending |
| [DESIGN_GUIDE.md](DESIGN_GUIDE.md) | App theme, presentation and accessibility guidance |
| [PROJECT_STRUCTURE.md](PROJECT_STRUCTURE.md) | Screen-by-screen code lookup |
| [INSTRUCTION_REVIEW.md](INSTRUCTION_REVIEW.md) | Owner review prompts, received-context references and review status |

Start with GLOBAL, PROJECT_CONTEXT and DECISIONS, then your role and applicable
guides. These documents share responsibilities, not duplicate authorities.

Current execution status is maintained in the
[consolidated backlog](../planning/CONSOLIDATED_BACKLOG.md), not inferred from
dated task counts or preserved PR titles.

## Why four AGENTS.md pointers remain outside this folder

The root, `lib/`, `arduino/` and `supabase/` `AGENTS.md` files are short discovery
pointers for OpenCode. They contain no second copy of the substantive rules.
Edit the files above, not the pointers, when updating project guidance.

## Shareable ZIP

[SmartHatch_Shared_Instructions_2026-11-01.zip](SmartHatch_Shared_Instructions_2026-11-01.zip)
is a generated snapshot of the separate files and supporting records, not another
maintained instruction source. It contains no combined instructions document.
Review differences before applying to another checkout; do not overwrite others'
work. This dated ZIP predates the 2026-12-02 corrections and is not current
guidance. A refreshed shareable package needs a reviewed manifest; this audit
does not rewrite the historical snapshot.

The earlier duplicated reading exports and old-location ZIP were removed. Old
document paths can be resolved through [FILE_LOCATIONS.json](../FILE_LOCATIONS.json).
Dated owner responses/evidence remain in their original handoff/review folders;
they are evidence, not competing instruction files. No hardware/app/database
behavior or approval is changed by this reorganization.
