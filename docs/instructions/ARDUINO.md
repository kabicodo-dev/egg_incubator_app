# Arduino instructions — Ally review draft

Status: source-grounded working safeguards; **Ally's review is pending**.
This does not select firmware, adopt a wire contract or authorize hardware use.
Read `docs/instructions/GLOBAL.md`, `docs/instructions/ARCHITECTURE.md`, `docs/instructions/DECISIONS.md` and
`docs/instructions/INSTRUCTION_REVIEW.md`.

- Ally owns firmware/hardware interpretation and supplies exact source/image,
  build, wire and test evidence. Do not claim an owner approval not recorded.
- Kath confirms Ally programmed the Arduino; that batch **completed 2026-11-18
  with 4 of 6 eggs hatched** (owner-reported, received 2026-12-07). Do not ask
  who programmed it again. Read
  `docs/handoff/2026-11-01/running-batch/README.md`: review NOT FLASHED statements
  do not negate prior programming; match the actual uploaded version from existing
  records before applying candidate-specific behavior/defect claims.
- No development/review-driven USB/Bluetooth/serial connection, reset, reflash,
  power-cycle, wiring/module addition or command test without separately
  authorized scope: the flashed image is still unmatched and safety
  prerequisites (independent overtemperature protection, power-arrangement
  review) are outstanding. RTC/Bluetooth physical testing is pending.
  Read-only code cannot rule out a
  port-open reset. Escalate actual safety concerns to the responsible owner and
  qualified guidance; this is not a blanket assurance that the equipment is safe.
- Preserve Arduino sketch folder/primary `.ino` naming and relative build/tool
  paths. Both `SmartHatch_Uno/` and `SmartHatch_Combined/` exist; do not delete or
  choose one as production solely from its name. Confirm the selected revision.
- Selected direction (D41, 2026-12-03) is autonomous Uno with ESP32 Wi-Fi
  telemetry (Uno -> UART -> ESP32 -> Wi-Fi -> Supabase), not HC-05/Android
  bridge, ESP8266-first or Windows-authoritative control. Legacy source
  existence is not proof the selected route has been built/flashed/verified.
- Organization work must not alter pins, voltage assumptions, timing, sensor
  validity, actuator polarity, turning, profile values, fail-safes or recovery.
- Exact command/framing/identity/ACK/current-state semantics require the selected
  matching contract and source. Never translate competing command families by guess.
- Preserve batch/original-Start evidence; no automatic command retry or fabricated
  clock validity. ACK/telemetry alone do not verify physical load behavior.
- Keep host fixtures/captures and historical evidence intact. Review-model PASS
  is not a hardware PASS. Do not edit logs to imply a new test occurred.
- Use local/static/host/compile checks where available; state board/toolchain,
  exact command/result and limitations. Compile success does not prove safe wiring.
- Do not flash, wire, energize loads, run eggs or claim electrical clearance
  without separately authorized scope and required safety prerequisites.
- No privileged Supabase credentials in firmware. Coordinate wire/API changes
  with Kath and Cha; record only attributable decisions.

Ally should return corrections and exact source references using the review
checklist; this draft is not a claim that she has already reviewed it.
