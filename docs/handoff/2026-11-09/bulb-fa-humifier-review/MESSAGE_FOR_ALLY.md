# Message for Ally — `bulb_fa_humifier.ino`

Draft forwardable message. Adjust the sender line if needed. Nothing was connected,
reset, reflashed or powered to write this; it is a static read of the file.

---

Hi Ally,

Kath here. Thanks for sending `bulb_fa_humifier.ino`. My understanding is that this
is the image already flashed on the running incubator. We read it line by line
(static read only — we did not connect to or touch the board). I need to check a few
things with you, because what the code actually does is not what the header says.

**What the file does, as written:**

- It reads **no sensors**. There is no DHT call anywhere, so it is not controlling
  temperature or humidity at all.
- **Fan:** 1 minute on, then about **35 minutes off** (~3% duty).
- **Humidifier:** about **31 minutes on, 5 minutes off** (~86%), on a timer, not on
  humidity.
- **D10:** switched on in `setup()` and never switched off.
- The `delay()` calls mean the Uno is blind to serial for about **31 of every 36
  minutes**, so it can't take a command or send a reading in that window.

**The two I'm most concerned about:**

1. **D10 is held on with no software cutoff.** In our project wiring
   (`SmartHatch_Uno`, `SmartHatch_Combined`, `arduino_protocol.dart`) **D10 is the
   incubator heater** and D11 is the brooder bulb. If the running build uses that
   wiring, the heater never de-energises in software. Can you confirm what is
   physically wired to D10 and D11, and whether there is any independent thermostat,
   thermal fuse or over-temperature cutoff in the build?
2. **There is no closed loop at all**, so nothing in software is holding the chamber
   at temperature or humidity.

**Can you also confirm:**

- Is this really the flashed image, or a bench relay test? If it's a test, which
  sketch (and upload date) is actually running?
- Which file is meant to be production: `SmartHatch_Uno` (plain text),
  `SmartHatch_Combined` (JSON v6), or a new image written for the app's JSON
  protocol in `lib/services/arduino_protocol.dart`?
- Could you send one captured sample of what the board prints, plus the firmware
  version if you have it?
- Which command starts a batch, and which one stops it? The app currently sends
  actuator on/off and an LCD update only — there is no Start command on our side
  yet.

To be clear, this is not a criticism of the relay test itself — for checking which
relay clicks which load it's fine. The problem is that it can't run a batch, and if
it's live I don't want us guessing about the heater.

How do you want to handle the running batch? We will **not** connect, reset or
reflash anything from our side. And please tell me if this should be raised with
anyone else.

The full written review, with the line references and all eight questions, is at
`docs/handoff/2026-11-09/bulb-fa-humifier-review/README.md`.

— Kath
