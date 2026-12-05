# SEC-03 / Task #50 — Tracking-Document Update Plan (READ-ONLY PREPARATION)

**Mode:** Preparation only. No files edited, staged, or committed by this plan.
**Authoritative evidence:** `.kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md`
**Targets:** `docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md`, `docs/SECURITY-IMPLEMENTATION-TRACKER.md`

## 1. Git state findings

- `git status --short`: both targets are **staged as new files** (`A  docs/SECURITY-IMPLEMENTATION-TRACKER.md`, `A  docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md`).
- `git diff --cached --stat` (targets): 686 insertions total (checklist 413, tracker 273) — the full new-file content is staged.
- `git diff --stat` (targets): **no unstaged changes.** Neither target has changed since it was staged.
- Implication: any edit now creates an **unstaged modification on top of a staged new file**. Do not unstage/re-stage/reset; leave staging exactly as-is unless separately approved.

## 2. Existing SEC-03 / Task #50 entries found

Checklist (`docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md`), Phase G → `### SEC-03 — Exposed key classification and rotation assessment` (lines 200–211):
- `[x]` Confirm historical anon/publishable key exposure.
- `[x]` Establish anon/publishable key is a public client key, not service-role.
- `[x]` Identify the historical shared commit containing the key.
- `[ ]` Complete repository and deployment exposure assessment.  ← now satisfied by the assessment
- `[ ]` Assess RLS impact; `[ ]` Decide rotation; `[ ]` Coordinate with team; `[ ]` Complete SEC-01 before rotation; `[ ]` Obtain approval before rotating; `[ ]` Verify functionality after rotation.  ← all genuinely outstanding / approval-gated; preserve.
- No `**Status:**` line exists under SEC-03 (unlike SEC-01/SEC-04).

Tracker (`docs/SECURITY-IMPLEMENTATION-TRACKER.md`):
- §B `#50 — SEC-03 key exposure and rotation` (lines 49–67): Status `PLANNING`; "Completed (read-only)" bullets; line 61 states key type **not confirmed** (now superseded by P-5).
- §D dependency diagram + key corrections (lines 163–185): `#50` repository-access review independent; rotation follows SEC-01 + team decision. Preserve.
- §F gate `G-8` (line 213): SEC-03 rotate-or-accept team decision — **Pending**. Preserve.
- §G Central Progress Table row `#50` (line 226): Status `PLANNING`; evidence cites only commit `0d25b17`. Update evidence.
- §"Evidence-Based Completed Work" line 236: SEC-03 historical exposure documented. Append assessment reference.
- §Limitations line 268: "Key type … not confirmed … blocked by permission rules." Superseded by P-5.

No completion entry for SEC-03 exists yet in either document; no duplicate items should be created.

## 3. Completion evidence verified (from finalized assessment)

- P-1 through P-5 **resolved**; no credential confirmed for P-1–P-4.
- Historical `.env` JWT classified **high confidence = `anon`** (public/publishable key).
- **No `service_role` value detected; privileged-key exposure not confirmed.**
- Severity **LOW**; **no rotation required solely on this evidence.**
- P-5 caveat retained: classification via base64-value search, not full payload decode; no signature/current-validity test.
- No credential rotation, history rewrite, or GitHub/Supabase changes performed.
- Repo-hygiene items (`.gitignore` hardening, gitlink removal, history purge, secret scanning, GitHub Actions secret confirmation) remain **separate and approval-gated**.

## 4. Exact proposed changes (minimal)

### 4a. `docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md` — SEC-03 section only

1. Insert a status line directly under the `### SEC-03 …` heading (matches SEC-01/SEC-04 structure):
   `**Status: Investigation complete — repository exposure assessment finalized (P-1–P-5 resolved); rotation decision and approvals remain outstanding.**`
2. Change line 205 from `- [ ] Complete repository and deployment exposure assessment.` to:
   `- [x] Complete repository and deployment exposure assessment (see \`.kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md\`; P-1–P-5 resolved, no credential confirmed; deployment workflow inspected — no hardcoded secrets; confirming GitHub Actions secrets are set/scoped remains approval-gated).`
3. Leave all other SEC-03 checkboxes unchanged (RLS impact, rotation decision, team coordination, SEC-01-before-rotation, approval, post-rotation verification all stay `[ ]`).
4. Do not touch any other phase/section; do not add duplicate items.

### 4b. `docs/SECURITY-IMPLEMENTATION-TRACKER.md` — #50 references only

1. §B `#50` Status field (line 53): `PLANNING` → `PLANNING — repository exposure assessment complete; rotation decision pending`.
2. §B `#50` "Completed (read-only)" — append one bullet:
   `- Repository exposure assessment finalized (\`.kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md\`): P-1–P-5 resolved; historical \`.env\` JWT classified high-confidence \`anon\` (public key); no \`service_role\` value detected, privileged-key exposure not confirmed; LOW severity; no rotation required solely on this evidence.`
3. §B `#50` line 61 — replace "Key type (anon vs service-role) not confirmed without inspecting the commit diff (blocked by permission rules)." with:
   `Key type confirmed (P-5, high confidence) as \`anon\` (public key) via base64-value search — not full payload decode; no signature/current-validity test performed.`
4. §G row `#50` (line 226) — Status → `PLANNING — exposure assessment complete`; Evidence → append `; finalized assessment P-1–P-5 resolved, anon key, no privileged exposure confirmed (see .kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md)`. Keep Next Gate `G-8`.
5. §"Evidence-Based Completed Work" line 236 — append: `; finalized in .kilo/plans/1796092666651-smarthatch-repository-exposure-assessment.md (P-1–P-5 resolved).`
6. §Limitations line 268 — replace the "not confirmed / blocked by permission rules" sentence with:
   `Key type in \`.env\` history confirmed (P-5, high confidence) as \`anon\` via base64-value search, not full payload decode; no signature/current-validity test performed.`
7. Leave §A, §C, §D, §F (incl. G-8 Pending), and all other issues unchanged.

## 5. Conflicts / risks

- **Staged-new-file baseline:** edits land as unstaged diffs over staged content. Do not restage/reset; preserve existing staged state.
- **Overclaim risk:** "deployment exposure assessment" annotated so it does not imply GitHub Actions secrets were verified as set/scoped (remains approval-gated).
- **No "free of secrets" claim:** wording must not assert the repo is free of all possible secrets.
- **No reopening:** P-1–P-5 stay resolved; rotation/approval items stay open.
- **Outdated "blocked by permission rules" text** in tracker (lines 61, 268) must be superseded, not duplicated.

## 6. Execution handoff

Implementation requires editing two documentation files (currently staged new files). This plan agent cannot edit them — switch to an implementation-capable agent to apply §4a/§4b exactly, then report diffs. No Git staging/commit, no other files, no external contact.

## Validation

- After edits: `git diff -- docs/SMARTHATCH-MASTER-REVIEW-CHECKLIST.md docs/SECURITY-IMPLEMENTATION-TRACKER.md` shows only the §4a/§4b changes.
- Confirm staged (`--cached`) content unchanged and no new files staged.
- Re-read SEC-03 section and tracker #50/G-8/limitations to confirm consistency and no duplicate items.