# SEC-05 Phase A — `sensor_readings` Writer Architecture Decision Audit (READ-ONLY)

Branch `cha-branch2`. Read-only: no files changed, no SQL, no Supabase connection, no auth/API calls, checklists untouched.

## Files inspected
- Firmware: `arduino/SmartHatch_Combined/SmartHatch_Combined.ino` (selected source per Ally), `arduino/SmartHatch_Uno/SmartHatch_Uno.ino`, `arduino/arduino_usb_monitor.py`.
- Flutter hardware: `lib/controllers/arduino_controller.dart`, `lib/services/arduino_serial_service.dart`, `arduino_serial_io.dart`, `arduino_serial_factory.dart`, `arduino_protocol.dart`.
- Supabase service: `lib/services/supabase_service.dart` (`getLatestReading()` only).
- Edge Functions: `supabase/functions/bridge-sync/index.ts`, `README.md`, `_shared/bridge-sync-*.mjs`.
- Migrations: `supabase/migrations/20260929070513_remote_schema.sql`, `20261130110000_privilege_hardening.sql`, `20261130120000_sec01_user_id_column.sql`.
- Docs: `SmartHatch_Hardware_Architecture_Summary.md`, `SmartHatch_K06_..._v0.3.md`, `..._v0.4_Bluetooth_Android_Bridge.md`, `docs/OCT26_K-03B-02_Ally_Firmware_Confirmation_80971f9.txt`, `docs/SECURITY-TASKS.md`, `docs/BE-01-session-ownership-audit.md`, `docs/UI-02_Wire_Compatibility_Review.md`.

## VERIFIED facts
- Firmware is **Arduino Uno, wired USB serial, 9600-baud NDJSON, no network stack** (`SmartHatch_Combined.ino:10-31`); Ally confirms this is the selected source, commit `80971f9`, and explicitly **no RTC** (`OCT26_K-03B-02...:18-19,104`).
- Flutter transport is **USB serial only** via `flutter_libserialport` on `dart:io` (`arduino_serial_io.dart:5-18`, `arduino_serial_factory.dart:1-10`); **no Bluetooth/RFCOMM code exists**; Android serial support is unverified (`UI-02_Wire_Compatibility_Review.md:24-28`).
- **No `sensor_readings` write path anywhere**: `supabase_service.dart:325-336` exposes only `getLatestReading()`; no insert/upsert in `lib/` or `supabase/functions/` (grep).
- Edge function `bridge-sync` is a **candidate, NOT deployed, fails closed**, uses **unimplemented RPCs** (`bridge_sync_authorize_v1`/`_ingest_v1`/`_reconcile_v1`), and **refuses the MAIN project ref** (`bridge-sync/index.ts:1-18`, `README.md:6-7,43-73`).
- DB: `sensor_readings` has permissive `INSERT WITH CHECK (true)` (`20260929070513_remote_schema.sql:174`) and public `SELECT USING (true)` (`:190`); RLS enabled (`:227`); C-4 revoked TRUNCATE/DELETE (MAIN only) (`20261130110000_privilege_hardening.sql:68-78`).
- Conflicting, **unimplemented** architecture records: v0.3 ESP8266 conditional; **v0.4 HC-05 Bluetooth + Android bridge (approved design, supersedes ESP8266)**; `SmartHatch_Hardware_Architecture_Summary.md` recommends **ESP32 + Wi-Fi, remove HC-05**. None is implemented or physically tested.

## Comparison matrix

| Criterion | 1. USB-connected local bridge | 2. Supabase Edge Function | 3. Authenticated device-originated |
|---|---|---|---|
| Actual hardware compatibility | **VERIFIED: yes** (Uno USB serial) | None by itself; needs a caller | **No** — Uno has no network; ESP32 only proposed; ESP8266 historical |
| Current Flutter compatibility | **VERIFIED: partial** — serial stack exists, write path missing | App would need to call it (none exists) | N/A (device→cloud direct) |
| New components required | Bridge write path + restricted server ingestion + device/installation ID | Deploy fn + implement RPCs + device binding + caller | Network device + per-device credential + provisioning/revocation |
| Auth / identity | Device/installation identity (not user) | Caller device/installation identity verified server-side | Device identity (not user) |
| Forged/replay prevention | Local-only; needs signed device ID + server validation + unique sample IDs | Canonical content + unique sample IDs + receipts; must not trust caller hash | Device credential + server validation; firmware extraction risk |
| Credential exposure risk | Low (public key + restricted RPC; no service-role) | Low (server env; no service-role in client) | **High** if key embedded; needs per-device revocable creds |
| Firmware changes needed | **None** | Yes if device is caller | **Yes, substantial** |
| Flutter changes needed | Yes (write path) or separate local process | Yes (invoke fn) | Minimal (read-only) |
| Edge/DB changes needed | Yes (RPC + policy narrowing) | Yes (deploy + RPCs + schema) | Yes (endpoint/RPC + policy) |
| Operational complexity | Moderate (needs connected host; phone-away stops uploads) | Higher (Deno runtime, network, RPCs, isolated env) | Highest (hardware + electrical safety + provisioning) |

## Recommendation (requires Cha approval; not an implementation)
- **Phase A safest practical writer: the USB-connected local bridge**, because it is the **only implemented transport** and needs **no firmware change**. It must write via a **restricted server-side ingestion path** (Edge/RPC) using a **device/installation identity distinct from the user session**, and the `sensor_readings` INSERT policy must be **narrowed to that path** (remove `WITH CHECK (true)`).
- **Phase B (trusted device-originated ingestion) is NOT implementable today** — no network-capable device or device identity exists; blocked on Ally.
- Transport caveat: v0.4 approves **HC-05 + Android bridge** (unimplemented); USB is the current fallback. The USB-vs-HC-05 choice is a transport decision for Ally/Cha, but **both are "local bridge" writers** for Phase A, so the Phase A policy design is the same.

## INFERENCES
- A local bridge is the only candidate that can be built without new hardware; Edge Function and device-originated both depend on a network-capable device that does not exist.
- The ordinary `authenticated` role must not be granted `sensor_readings` INSERT; the writer must be a distinct server-side identity/RPC.

## UNRESOLVED questions
- Which transport is final (USB fallback vs HC-05 v0.4 vs ESP32 summary)? Conflicting records.
- What exact device/installation identity and binding mechanism will be used (RPC `bridge_sync_authorize_v1` design)?
- How are `sensor_readings` rows attributed to a batch/device (table has no `session_id`/`device_id`; `BE-01...:21,148`)?
- Will the `sensor_readings` INSERT policy move to an RPC-only path, and what SELECT policy applies to public vs verified users?

## Decisions requiring Cha's approval
- Approve the Phase A writer model (local bridge + restricted server ingestion + device identity).
- Approve narrowing `sensor_readings` INSERT (remove public `WITH CHECK (true)`) and the replacement RPC/role.
- Approve the per-table RLS matrix and exact migration (TEST-first, separate MAIN approval; MAIN-compatible, no TEST-only promotion).

## Questions requiring Ally's hardware input
- Final transport and module (HC-05 vs USB vs ESP32), exact module/firmware, voltage/interfacing.
- Device identity provisioning and whether any network-capable device will exist for Phase B.
- Actual sensor sample cadence and provenance fields available from firmware.

## Smallest safe next step
- Obtain Cha's decision on the Phase A writer model and Ally's transport confirmation; then draft (in a separately authorized task) the `sensor_readings` RLS/RPC policy + per-table matrix against the approved 7-point model. No DB/DDL changes until G-6/G-7 approval.

## Label summary
- VERIFIED: USB-only Uno firmware/app; no sensor write path; edge fn not deployed/fails closed/refuses MAIN; permissive DB policies; conflicting unimplemented transport docs.
- INFERENCE: local bridge is the only buildable Phase A writer; Edge/device options need nonexistent network hardware.
- UNRESOLVED: final transport, device identity/binding, batch/device attribution, SELECT/INSERT policy split.

## Confirmation
No files were created, edited, deleted, staged, or committed; no SQL/migrations were executed; neither MAIN nor TEST was contacted; no authentication or API operations were performed; the authoritative checklists were not updated. Strictly read-only.