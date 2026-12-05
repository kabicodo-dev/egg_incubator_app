# SEC-03 / Task #50 — SmartHatch Repository Access & Exposure Assessment

**Mode:** READ-ONLY AUDIT (no files modified, staged, deleted, or rewritten; no credentials rotated/revoked; no remote/DB access).
**Repository:** `kabicodo-dev/egg_incubator_app` (local path `C:\EggIncubator\egg_incubator_app`)
**Remote:** `https://github.com/kabicodo-dev/egg_incubator_app.git` (origin)
**Audit date:** 2026-12-01
**Auditor note:** No secret values were read, printed, or reproduced. Findings rely on file names, commit metadata, and `git log -S` (pickaxe) change detection, which reports only *where* a byte string count changed, never its value.

---

## 1. Executive Summary

- The repository is **PUBLIC** on GitHub (`gh repo view` → `isPrivate:false`, `visibility:PUBLIC`). Any blob reachable from any branch is world-readable.
- A file named `.env` containing a **Supabase JWT (`eyJ…`)** was committed to Git history. It was added in `25641bc` (2026-09-10), removed from tracking in `77a815a` (2026-09-13, "Remove .env from tracking and add it to .gitignore for security"), and re-added in `0d25b17` (2026-09-28). P-5 confirms `.env` is present only at `25641bc` and `0d25b17` (same blob) and **absent** at `8db876d` (2026-10-14) and `035e842` (2026-10-30) — the `eyJ` in those commits' diffs is from deletion. The blob remains in history and is publicly retrievable.
- `.env` is **not tracked now**, and `.gitignore` now covers `.env` / `.env.*` (with `!.env.example`). Only `.env.example` (placeholders) is tracked — good.
- The JWT's **role claim was verified (P-5) as `anon`** (public publishable/anon key), consistent with the `SUPABASE_ANON_KEY` variable; **No `service_role` value was detected; privileged-key exposure was not confirmed**. (Role was classified via base64-value search, not full payload decode; see P-5 caveat.)
- Additional at-risk artifacts were **verified and resolved**: the tracked HTML report (`SmartHatch_Cha_Backend_Updated.html`, P-1) contains only incidental text — **not** a JWT or PEM credential; the schema-inventory Markdown file (`SmartHatch_Supabase_Actual_Schema_Inventory.md`, P-2) was a **false positive / misattribution** with **no `eyJ` indicator** in the file. **Both are resolved; no credential was confirmed.**
- Repo-hygiene issues (not secrets): a stray `egg_incubator_app` gitlink (submodule) in the current tree, and a large `.arduino/` toolchain committed in history (currently untracked).
- **Bottom line:** Confirmed exposure of a **public anon (publishable) Supabase key** in public history; **no privileged `service_role` exposure was confirmed**. No rotation is required solely on the basis of this evidence.

---

## 2. Confirmed Findings

| ID | Finding | Evidence |
|----|---------|----------|
| C-1 | Repository is **PUBLIC**. | `gh repo view kabicodo-dev/egg_incubator_app --json visibility,isPrivate` → `{"isPrivate":false,"visibility":"PUBLIC"}` |
| C-2 | A `.env` file containing a **Supabase JWT (`eyJ…`)** exists in Git history (multiple commits); P-5 verified its role as **`anon`** (public key). | `git log -S"eyJ" --all` lists `.env` in `035e842`, `8db876d`, `0d25b17`, `77a815a` (removal), `25641bc` (add). `git log --all --diff-filter=A --name-only` shows `.env` added in `25641bc` and `0d25b17`. P-5: single distinct blob `3d534175…` at `25641bc`/`0d25b17`; role `anon`; no `service_role` value was detected; privileged-key exposure was not confirmed. |
| C-3 | `.env` is **not currently tracked**; only `.env.example` is tracked (placeholders). | `git ls-files .env` → empty; `git ls-files .env.example` → `.env.example` |
| C-4 | `.gitignore` does **not** ignore `.vscode/` (line commented out); `.vscode/launch.json` is tracked. | `.gitignore` lines 32–35; `git ls-files .vscode` → `.vscode/launch.json` |
| C-5 | A stray **gitlink (submodule)** `egg_incubator_app` is present in current HEAD. | `git ls-tree HEAD egg_incubator_app` → `160000 commit 12122865… egg_incubator_app` (a fix `2f96f94` exists on another branch but is not on `cha-branch2`) |
| C-6 | Large **`.arduino/` toolchain binaries** (`.exe/.dll/.zip/.a`) were committed in history (repo bloat; not secrets). Currently untracked. | `git log -S"-----BEGIN"` / `--diff-filter=A` show `.arduino/…` added in `38232e9` (2026-10-29); `git ls-files .arduino` → empty |

---

## 3. Verification Findings and Resolution Status

| ID | Artifact | Why flagged | Status |
|----|----------|-------------|--------|
| P-1 | `SmartHatch_Cha_Backend_Updated.html` (tracked, 1,389,246 B, blob `4424e7f…`) | **Verified (see `1796093401651-sec03-p1-p2-verification.md`):** `eyJ` present but **not** a JWT (no dot-separated segments); `-----BEGIN` matches **no** standard PEM key/cert marker. | **Resolved — not a credential.** Incidental/documentation text. |
| P-2 | `SmartHatch_Supabase_Actual_Schema_Inventory.md` (tracked, 37,956 B, blob `cdb3bd4d…`) | **Verified:** contains **no `eyJ`** on any ref; original indicator was a **misattribution** (the `035e842` `eyJ` was in `.env`, not this file). | **Resolved — false positive.** |
| P-3 | `SmartHatch_Hardware_Architecture_Summary.md` (tracked, 3,247 B, blob `e230c9be…`) | **Verified (see `1796095609651-sec03-p3-p4-verification.md`):** `service_role` / `role` present but **no** JWT/PEM/credential of any kind. | **Resolved — documentation only.** |
| P-4 | `SmartHatch_Cha_Backend_Handoff.md` (125,156 B), `SmartHatch_Cha_Backend_Task_Reports.md` (196,642 B), `SmartHatch_Cha_Reports_Import.json` (106,904 B) | **Verified:** no credential and no pattern PII (email/phone/paths); `secret` / `token` / `anon` / `service_role` are documentation vocabulary. | **Resolved — no credential/PII.** |
| P-5 | Historical `.env` JWT **role** | **Resolved (high confidence):** role = **`anon`** (public key); no `service_role` value was detected; privileged-key exposure was not confirmed. Single distinct blob `3d534175…` at `25641bc`/`0d25b17`; `.env` absent at `8db876d`/`035e842`. Caveat: classified via base64-value search, not full payload decode; no signature/validity test. | **Resolved — anon/public, not privileged.** |

> **Verification update (2026-12-01):** P-1 and P-2 were re-checked read-only (see `.kilo/plans/1796093401651-sec03-p1-p2-verification.md`). P-1 is **not** a JWT/PEM (incidental `eyJ` / `-----BEGIN`); P-2 contains **no `eyJ`** (original indicator was a misattribution). P-3 and P-4 were also re-checked (see `.kilo/plans/1796095609651-sec03-p3-p4-verification.md`): P-3's `service_role` is documentation; the P-4 files contain no credential and no pattern PII. **All of P-1…P-4 resolved — no credential confirmed.** P-5 was also resolved (high confidence): the historical `.env` JWT role is **`anon`** (public key); no `service_role` value was detected and privileged-key exposure was not confirmed; classified via base64-value search (not full payload decode), no signature/validity test.

---

## 4. False Positives / Items That Are NOT Secrets

| Item | Reason |
|------|--------|
| `.env.example` | Placeholders only (`your-project-ref`, `your-publishable-or-anon-key`). |
| `lib/config/supabase_config.dart` | Reads `String.fromEnvironment(...)`; no embedded values. |
| `.github/workflows/deploy.yml` | Uses `${{ secrets.SUPABASE_URL }}` / `${{ secrets.SUPABASE_ANON_KEY }}` (GitHub Actions secrets), not hardcoded. |
| `supabase/functions/bridge-sync/index.ts`, `supabase/dev/serve-bridge-sync.mjs` | Use `Deno.env` / `process.env`; explicitly "No service-role key needed". |
| `supabase/config.toml` | Local dev config; no secrets. |
| `.vscode/launch.json` | No secrets (but tracked — see C-4). |
| `.arduino/…libiconv-2.dll`, `arduinoOTA.exe`, `lib_ucr*.a` | `eyJ` / `-----BEGIN` are incidental binary byte sequences, not credentials. |
| `test/supabase_config_test.dart` | `eyJ` is a synthetic test fixture (fake JWT), not a real key. |
| Public Supabase URL / publishable (anon) key | Per task rules, **not** treated as a secret. |

---

## 5. Affected File Paths & Git Commit References

| File | Commit | Date | Category |
|------|--------|------|----------|
| `.env` | `25641bc` (add) | 2026-09-10 | Supabase JWT (anon/public) |
| `.env` | `77a815a` (remove from tracking) | 2026-09-13 | Supabase JWT (anon/public) |
| `.env` | `0d25b17` (re-add) | 2026-09-28 | Supabase JWT (anon/public) |
| `.env` | `8db876d` (absent; deletion in diff) | 2026-10-14 | — |
| `.env` | `035e842` (absent; deletion in diff) | 2026-10-30 | — |
| `SmartHatch_Cha_Backend_Updated.html` | `52d3abf` (add) | 2026-11-04 | Verified: not a JWT/PEM (incidental) |
| `SmartHatch_Supabase_Actual_Schema_Inventory.md` | `035e842` (add) | 2026-10-30 | Verified: no `eyJ` (false positive) |
| `SmartHatch_Hardware_Architecture_Summary.md` | `738ee0c` | 2026-11-24 | `service_role` text (likely doc) |
| `.arduino/**` (binaries) | `38232e9` (add) | 2026-10-29 | Repo bloat (not secret) |
| `egg_incubator_app` (gitlink) | present in HEAD | current | Stray submodule |
| `.vscode/launch.json` | tracked | current | IDE config (no secret) |

Note: commit `738ee0c` is titled "Remove sensitive Supabase credentials from .env file" but its actual diff only adds lines to two Markdown files — the message is misleading and does not itself remove a `.env` secret.

---

## 6. Severity & Potential Impact

| ID | Severity | Impact |
|----|----------|--------|
| C-2 (Supabase JWT in public history) | **LOW** | P-5 verified role = `anon` (public key); public by design, minimal impact. No privileged-key exposure confirmed. |
| P-1 / P-2 | **Resolved — LOW/INFO** | Verified: no JWT/PEM/credential in either file (P-2 was a misattribution). No action. |
| P-3 / P-4 | **Resolved — LOW/INFO** | Verified: documentation vocabulary only; no credential and no pattern PII. No action. |
| C-1 (public repo) | Amplifier | Makes every historical blob publicly accessible. |
| C-4 (.vscode tracked) | LOW | Local IDE config disclosure; no secrets observed. |
| C-5 (stray gitlink) | LOW | Broken/confusing clones; not a secret. |
| C-6 (.arduino bloat) | LOW | Repo size/history bloat; not a secret. |

---

## 7. Recommended Remediation (NOT performed)

1. **Historical `.env` JWT role — RESOLVED (P-5):** role = `anon` (public key); no `service_role` value was detected; privileged-key exposure was not confirmed. No rotation required solely on the basis of this evidence.
2. **History purge (optional hygiene):** the `.env` blob is a public `anon` key, so purging history is optional, not a security necessity.
3. **P-1 through P-4 — RESOLVED:** all four artifacts were verified read-only and no credentials were confirmed (P-1 incidental `eyJ`/`-----BEGIN`, not a JWT/PEM; P-2 misattribution with no `eyJ`; P-3 documentation-only `service_role` text; P-4 documentation vocabulary with no credential or pattern PII). No further manual inspection or redaction of these four findings is required.
4. **`.gitignore` hardening:** add `.vscode/`, `.arduino/`, `*.key`, `*.pfx`, `*.crt`, `*.cer`, `*.der`, `*.keystore`, `*service-account*.json`, `*.dump`, `*.bak`, `*.sql.gz`, `*.sqlite`, `*.db`.
5. **Remove the stray `egg_incubator_app` gitlink** (apply the `2f96f94` fix on this branch).
6. **History rewrite** (e.g., `git filter-repo`/BFG) to purge `.env` and large binaries — **destructive, requires explicit approval**, coordinate across all branches/PRs, force-push.
7. **Enable GitHub secret scanning + push protection**; add a pre-commit secret scanner (e.g., gitleaks) and a CI secret-scan step.
8. **Confirm** GitHub Actions secrets `SUPABASE_URL` / `SUPABASE_ANON_KEY` are set and scoped to the intended project.

---

## 8. Remaining Dependencies / Approvals

- (Resolved) Historical `.env` JWT role classified as `anon` (P-5); no rotation approval required on this basis.
- **Supabase dashboard access** (not used in this read-only audit) to verify/rotate keys.
- Explicit approval for any **history rewrite / force-push** (destructive, multi-branch impact).
- Approval to **modify `.gitignore` / remove the gitlink** (code change → implementation-capable agent).
- Approval to change **GitHub repository/secret settings**.

---

## Explicit Conclusions

- **Actual secret exposure confirmed?** A **Supabase JWT key in `.env` is confirmed present in PUBLIC Git history**; P-5 verified its role as **`anon` (public/publishable key)**. Confirmed *privileged* (`service_role`) exposure = **none confirmed**.
- **Does Git history contain sensitive material?** **Yes.** The `.env` (public `anon` Supabase JWT) remains in history and the repository is public; P-1…P-4 were verified as non-credentials. (This does not assert the repository is free of all possible secrets.)
- **Should immediate credential rotation be considered?** **No — not on the basis of this evidence.** The historical key is a public `anon` key; rotation is not required. (A role classification is not proof of current token validity.)
- **Remediation steps requiring separate approval:** key rotation/revocation; history rewrite/force-push; `.gitignore`/gitlink edits (commits); GitHub settings/secret changes.