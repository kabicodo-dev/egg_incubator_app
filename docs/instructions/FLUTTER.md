# Flutter instructions — Kath's area

Read `docs/instructions/GLOBAL.md`, `docs/instructions/DECISIONS.md` and `docs/instructions/DESIGN_GUIDE.md`.

- Keep `main.dart` for startup, `app.dart` for root setup, pages under
  `screens/<feature>/`, and reusable UI under `widgets/`.
- Put shared data/presentation models in `models/`; use services/controllers
  consistent with existing code. Do not move transport/database implementation
  into a new shared widget. Import owning files directly for new code.
- Reuse theme tokens and Poppins styling. Preserve species images and tested
  browsing, History, quantity-validation and manual-count flows.
- Quail duration is confirmed as 18; other profile discrepancies require exact
  approved-source alignment, not guessed values or another species approval round.
- Preserve actual/target, receipt/acquisition, ACK/Running, simulator/physical and
  recorded-result/Stop distinctions. Use verified original Start/time adapters.
- Never add automatic Start retries or infer commands from navigation/reconnect.
- Kath's standalone batch (Ally-programmed Arduino) **completed 2026-11-18,
  4 of 10 hatched** (owner-reported, received 2026-12-07); the app was never
  connected. Read `docs/handoff/2026-11-01/running-batch/README.md`.
  Do not connect the unfinished app for development, replay Start/create a new
  batch to catch up, or treat operator-only dates as verified controller time.
  Recording/reconciling the completed result needs separate review/
  authorization; work with isolated fixtures or a separately authorized test
  setup instead.
- The Classic SPP interface is a preparation seam, not a working Android driver;
  under D41 the selected telemetry path is Uno -> ESP32 -> Wi-Fi -> Supabase.
  Do not invent a production wire schema to fill missing integration contracts.
- Proposed storage/auth/result API designs require their own scoped implementation
  authorization; documentation/review fixtures do not supply it.
- Check `dart analyze lib test` and relevant `flutter test --no-pub` cases; run
  the full suite for broad UI refactors when practical. Report real results and
  remaining Android/native/physical verification separately.
- Kath now owns future backend development as well as Flutter (explicit
  2026-11-04 acceptance). Shared firmware contracts still need Ally coordination;
  retain Cha's historical contribution/reference context. Do not change backend
  or firmware implementations merely to make a UI fixture pass.
