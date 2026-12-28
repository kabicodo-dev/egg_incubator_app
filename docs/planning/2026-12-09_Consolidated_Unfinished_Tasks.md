# Consolidated unfinished tasks — all sessions

> **⚠️ SUPERSEDED (2026-12-08, later):** this file's build/PR plan is outdated —
> it says PR **#78** and "build v4 from v3". The current facts are:
> **#78 is closed; #79 is the canonical app PR**; build only from
> `development`; v3 = versionCode 4, "v4" = code 5 (superseded), **next build =
> code 6**. Use **`docs/handoff/2026-12-08/consolidation-handoff.md`** as the
> canonical handoff. The app/coordinator and blocked-task sections below remain
> useful reference.

**Date:** 8 December 2026  
**Prepared for:** Kath (single-session consolidation)  
**Status:** Working handoff. Not a deployment, apply, test or safety approval.

This file merges the unfinished work from the app, database, firmware and
coordinator lanes so one session can own the list. It also marks what must
**not** be executed from one session alone.

---

## 1. Current baseline

| Item | State |
|---|---|
| APK v3 branch | `preserve/apk-v3-website-20261208` |
| Active app PR | **#78**, commit `51000dd`, base v3 |
| PR #78 tests | 100 targeted passed; full suite NOT RUN; APK build NOT RUN |
| PR #75 | Closed; do not use |
| Backend PR | **#77**, draft; not applied/deployed |
| Batch 5 | First and only completed batch; `incubator_sessions.id = 5`; do not renumber |
| Display label | May say “First batch (record 5)” or “Batch #1”; DB ID stays 5 |
| Stage C + batch-5 claim | Applied to MAIN; do not re-run |
| MAIN readings | `incubation_sensor_readings` exists, **0 rows** |
| MAIN active batch | **None** |
| MAIN device/link | `trusted_devices` 0, `device_batch_links` 0 |
| MAIN RPC/functions | `latest_reading`, `ingest_sensor_reading` **absent** |
| Edge Functions | **None deployed** |
| Backup | No platform backup/PITR; logical backup + restore is a hard gate |
| Hardware | Attached firmware is telemetry-only, legacy table, anon key, `setInsecure()`, no token/commands |

---

## 2. Do not redo

- Do not re-run Stage C or the batch-5 claim.
- Do not renumber `incubator_sessions.id = 5`.
- Do not create a new MAIN batch or use batch 5 as a live batch.
- Do not insert fake readings into MAIN.
- Do not apply PR #77 or deploy `sensor-ingest` without Kath’s explicit window
  and a verified backup/restore.
- Do not merge PR #75; use #78.
- Do not enable Start or simulate Stop.
- Do not claim live readings or working Start/Stop.
- Do not use the legacy `sensor_readings` rows as batch 5 history.

---

## 3. Tasks executable now — app/coordinator lane

| # | Task | Owner | Status | Done when |
|---|---|---|---|---|
| A1 | Review PR #78 | Kath | Open | Base v3; only expected files; fallback; signed-out preserved; Start disabled |
| A2 | Run full Flutter suite | Kath/app lane | NOT RUN | Exact pass/fail count recorded; snapshot-only docs/.env failures separated |
| A3 | Merge PR #78 into v3 | Kath | Pending | Merge commit recorded |
| A4 | Build APK v4 from v3 | Coordinator/build | NOT RUN | Actual package/version/hash recorded |
| A5 | Install and smoke-test v4 | Kath | NOT RUN | Login, History, cloud card, Why action, Start disabled |
| A6 | Verify first batch in History | Kath | Pending | Chicken, 6 eggs, 4 hatched, 26 Oct–18 Nov 2026 |
| A7 | Display alias | App lane | Optional | “First batch (record 5)” or “Batch #1”; ID stays 5 |
| A8 | Defense script | Kath | Pending | History is shown as saved data; live readings labelled pending |
| A9 | Confirm Home/Start wording | Kath | Pending | Home opens setup; checklist Start disabled; no fake start |

---

## 4. Blocked / post-defense — database live readings

| # | Task | Owner | Blocker | Done when |
|---|---|---|---|---|
| D1 | Apply `latest_reading` RPC | Cha | No backup/restore; no explicit apply window | Function exists; read-only verification passes |
| D2 | Apply `ingest_sensor_reading` RPC | Cha | Same | Function exists; ACL/RLS verified |
| D3 | Deploy `sensor-ingest` | Cha | No deploy approval | Function accepts one authenticated reading |
| D4 | Per-device token | Cha + Ally | Firmware does not send it | Device token hash verified |
| D5 | Register a device | Cha + Ally | No device record | `trusted_devices` row enabled |
| D6 | Active batch + link | Kath/Cha | No active batch; batch 5 completed | One authorized Active batch + active `device_batch_links` row |
| D7 | Send one real reading | Ally | No firmware/device path | Correct row appears in `incubation_sensor_readings` |
| D8 | Verify in app | Kath | Needs D1–D7 | App shows that exact reading for that batch |
| D9 | Deno tests | Cha | No Deno runtime | Executed; otherwise NOT RUN |
| D10 | Backup + restore proof | Cha/Kath | MAIN has no platform backup/PITR | Restore verified in isolated target |

---

## 5. Blocked / post-defense — firmware and hardware

| # | Task | Owner | Blocker | Done when |
|---|---|---|---|---|
| H1 | New ingest endpoint, not legacy table | Ally | Firmware change | Device posts to `sensor-ingest` |
| H2 | `X-Device-Token` | Ally | Token not implemented | Device authenticated |
| H3 | Payload: device/batch/sample/time/status | Ally | Firmware change | Contract fields sent |
| H4 | TLS verification | Ally | `setInsecure()` still present | Verified TLS |
| H5 | Durable retry/queue | Ally | Current single RAM slot | No silent loss/overwrite |
| H6 | Start/Stop listener + ACK | Ally | No command path | Request, received, running/stopped confirmed |
| H7 | Automatic turning | Ally | Servo home only | Schedule + lockdown + evidence |
| H8 | Heater/fan/humidifier fault behavior | Ally | Safety issues | Reviewed and corrected |
| H9 | Independent over-temperature protection | Ally | Not demonstrated | Present and reviewed |
| H10 | Power arrangement review | Ally | Not done | Reviewed before powered tests |

---

## 6. What “everyone done” means

If everyone finishes only the **current task sheets**, you will have:

- APK v4,
- login and History,
- first-batch saved data (Chicken, 6 eggs, 4 hatched, dates),
- cloud card with “No readings received yet,”
- Why-can’t-I-start explanation,
- Start disabled.

You will **not** have:

- live sensor readings,
- Start/Stop,
- species application by the device,
- a real end-to-end reading.

The database and firmware sections above are deliberately blocked; they are not
part of tomorrow’s app demo.

---

## 7. Recommended order for the single session

1. Review and merge PR #78 after the full suite.
2. Build v4 from v3.
3. Install and test.
4. Verify the first batch in History with the owner account.
5. Prepare the defense script.
6. Stop. Do not apply the database, create a batch/device link, or flash
   firmware tonight.

---

## 8. Paste-ready message for the single session

```text
You are consolidating the remaining SmartHatch tasks. Do not execute database,
firmware or hardware changes. Only the app/coordinator lane is executable now.

Baseline:
- APK v3 branch: preserve/apk-v3-website-20261208
- Active app PR: #78, commit 51000dd, base v3
- PR #75 closed; do not use
- Backend PR #77 is draft; do not apply/deploy
- Batch 5 is the first and only completed batch; incubator_sessions.id = 5.
  Do not renumber it. A display label “First batch (record 5)” or “Batch #1”
  is allowed; the ID stays 5.

Executable now:
1. Review PR #78 (base v3, fallback, signed-out state, Start disabled).
2. Run the full Flutter suite.
3. Merge PR #78 into v3.
4. Build APK v4 from v3; record actual version/package/hash.
5. Install and smoke-test: login, History, first-batch details, cloud card,
   Why action, Start disabled.
6. Verify first batch: Chicken, 6 eggs, 4 hatched, 26 Oct–18 Nov 2026.
7. Prepare the defense script using History as saved data.
8. Optionally add a display-only label “First batch (record 5)” or “Batch #1”.

Do not do:
- Do not apply the migration or deploy sensor-ingest.
- Do not create a batch, device, link or reading.
- Do not use batch 5 as a live batch.
- Do not insert fake readings into MAIN.
- Do not enable Start or simulate Stop.
- Do not claim live telemetry.

Blocked until after defense:
- database apply/deploy,
- per-device token,
- device registration/link,
- active batch,
- firmware ingest path,
- real end-to-end reading,
- Start/Stop listener/ACK,
- automatic turning and safety fixes.
```

---

## 9. Tomorrow’s honest demo

1. History → first batch → Chicken, 6 eggs, 4 hatched, dates.
2. Batch details → saved result.
3. Cloud card → “No readings received yet.”
4. Checklist → “Why can’t I start?” → Start disabled.
5. Say: “The app and records are working. Live readings and control await the
   corrected firmware and trusted ingest.”
