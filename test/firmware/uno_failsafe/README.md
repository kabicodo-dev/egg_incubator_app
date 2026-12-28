# Uno sensor-failsafe host regression

This harness **includes and executes the actual production `src/main.cpp`**
from `docs/firmware/arduino-v20-stable` and `docs/firmware/arduino-smarthatch`.
There is no substitute controller model. It does not open ports, connect
hardware, use external Arduino libraries, or access a network/cloud service.

## Run

Requires Python 3 and a **host** GCC/Clang C++11 compiler (not `avr-g++`).
No Python packages are needed.

```sh
python test/firmware/uno_failsafe/run_tests.py
python test/firmware/uno_failsafe/run_tests.py --compiler "C:\path\to\bin\g++.exe"
```

For the isolated Windows toolchain prepared for this task:

```powershell
python test/firmware/uno_failsafe/run_tests.py --compiler "C:\Users\ACER\AppData\Local\Temp\opencode\smarthatch-firmware-core\packages\toolchain-gccmingw32\bin\g++.exe"
```

Optional: `--variant stable|advanced|both`, `--build-dir PATH` (retain binaries),
and repeatable `--extra-cxxflag=FLAG`. On compatible host toolchains, flags such
as `--extra-cxxflag=-fsanitize=undefined` can be supplied explicitly.
Compiler commands and scenario labels are printed. Compile errors, assertions,
crashes and missing executables all produce a nonzero exit code. Without
`--build-dir`, host artifacts are held in a temporary directory and removed.

## Coverage

The runner launches **38 fresh processes** (18 stable, 20 advanced):

- Startup: heater/humidifiers stay OFF before a valid sample, including a
  missing sensor from startup; no transient active writes; relays preload HIGH
  before OUTPUT, and stable does so before the first startup delay.
- NaN, positive infinity, negative infinity, and absent DHT, with each channel
  independently faulted and both in-band and high-temperature recovery.
- Low-temperature heater ON, fault OFF with state synchronized, telemetry
  suppressed after confirmed fault, repeated fault remains OFF, recovery in
  the hysteresis band stays OFF until a subsequent low-temperature sample.
- Stable: humidifier cycle starts/restarts only following a valid sample;
  configured timing, disabled D5 and existing fan pulse behavior remain intact.
  Sensor-failure diagnostics explicitly report the heater OFF, not ON.
- Advanced: both bench flags false; the first two failed attempts preserve
  prior control/readings, third attempt shuts loads OFF; 4 s normal / 2.1 s
  retry scheduling through the actual `loop()`; missing `dht.read(true)` returns
  false and prevents getter calls; valid samples reset the retry state.
- Advanced: normal humidity/fan hysteresis responds to real production profile
  values rather than forced-ON behavior; a fan already ON also shuts down on
  the third failed sensor attempt.

The advanced startup home/write/attach/detach servo behavior is recorded and
asserted as **unchanged existing behavior**, not treated as a failsafe failure
or evidence that real movement is safe.

## Mock boundaries and limitations

`fakes/` supplies only the Arduino API surface these sources use. Pins start
with the AVR-like LOW latch and INPUT mode; writes, mode changes and delays
are recorded in order. DHT data/presence and `millis()` are injectable. Serial
and LCD output are captured in strings; Servo records calls; EEPROM is an
erased (`0xff`) bounds-checked 1024-byte RAM array.

`EEPROM.get/put` copy native objects using `memcpy`, not reinterpret casts.
Tests do not seed AVR byte-layout images or claim persistence compatibility:
native `int`, `long`, padding and `SavedEgg` layout can differ from AVR.
Compile-time checks ensure native `SavedEgg` fits before the next journal and
the packed, fixed-width journals retain their defined sizes. PROGMEM word and
dword helpers explicitly use 16/32-bit types and `memcpy`, avoiding 64-bit
host-width and unaligned-access bugs.
The Windows runner disables MinGW's MS-compatible bitfield layout so the
production `packed` journal declarations retain their defined byte sizes.

This is local/mock regression evidence only. It does not emulate MCU timing,
interrupt interactions, electrical relay behavior, brownouts, actual DHT
protocol transactions, physical servo safety or every unrelated firmware
feature. It is neither AVR build evidence nor permission to flash, power,
wire, operate loads or run eggs.
