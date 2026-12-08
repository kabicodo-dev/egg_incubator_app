# Cha — task sheet

**Date:** 8 December 2026  
**Role:** backend/database + app PR support  
**Status:** Working checklist. No apply, deploy or hosted write is authorized by
this sheet.  
**Read first:** `incubator_sessions.id = 5` is the first and only completed
batch. Do **not** renumber or rename it. Labelling it “First batch (record 5)”
is fine; the database ID stays 5.

---

## 1. Do these

| # | Task | Done when |
|---|---|---|
| C1 | Keep PR #78 as the active app PR | No more app changes unless review/build finds a defect |
| C2 | Read-only verify batch 5 ownership and History visibility | Exact owner account and batch fields reported; no writes |
| C3 | Keep PR #77 as draft | No apply, no deploy |
| C4 | Prepare the exact MAIN apply plan | Backup + restore gate, migration order, ACL/RLS checks, rollback |
| C5 | Run Deno tests if a runtime exists | Otherwise mark NOT RUN; no false PASS |
| C6 | If Kath approves TEST demo data, prepare it only on TEST | Clearly labelled test batch/readings; never MAIN |
| C7 | Report exact commits, commands and blockers | Written report |

---

## 2. Do not do

- Do not apply the migration or deploy `sensor-ingest`.
- Do not create a MAIN batch, device, link or reading.
- Do not use batch 5 as a live batch.
- Do not rename `incubator_sessions.id = 5`.
- Do not put fake readings into MAIN.
- Do not enable Start/Stop or add command code.
- Do not count `node --check` as a Deno test pass.

---

## 3. Paste-ready message for your OpenCode
Paste this into Cha’s OpenCode session:

```text
Please handle these database/read-only tasks. Do not apply or deploy anything
without Kath's explicit go-ahead.

1. Read-only verify batch 5 ownership and History visibility on MAIN. Report the
   owner account, the batch 5 fields, and whether that account can see it.
   No writes.
2. Keep PR #77 as draft. Prepare the exact MAIN apply plan:
   - backup + restore gate,
   - migration order,
   - ACL/RLS verification,
   - rollback,
   - post-apply read-only checks.
3. Run the Deno tests if a runtime exists. Otherwise keep them NOT RUN.
   node --check is not a Deno test.
4. If Kath approves a TEST-data demo, prepare it only on smarthatch-test:
   a clearly labelled test batch and sample incubation_sensor_readings rows.
   Never put fake rows in MAIN, never use batch 5 as live, never create a MAIN
   batch.
5. Do not deploy sensor-ingest and do not apply the migration until Kath gives
   the window and the backup/restore gate passes.
6. Report exact commits, commands, results and blockers.

Batch numbering: keep incubator_sessions.id = 5. Do not rename or renumber the
record. A display label like “First batch (record 5)” or “Batch #1” is fine.
```

---

## 4. Definition of done

- Batch 5 ownership confirmed read-only.
- PR #77 still draft.
- Apply plan ready, but not executed.
- Deno status honest (PASS or NOT RUN).
- No MAIN data created.
- Report sent to Kath.
