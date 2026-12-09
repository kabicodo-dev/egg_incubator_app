# Bench firmware: egg-profile Uno + ESP32 bridge

**Added:** 2026-12-09
**Origin:** Ally handoff sketches (`arduino-smarthatch.ino`, `esp32-smarthatch.ino`)
**Scope:** bench / legacy controller pair. This is **not** the deployed v2 cloud
ingest firmware; see [Relationship to the v2 ingest path](#relationship-to-the-v2-ingest-path).

## Files

| Path | Target | Purpose |
| --- | --- | --- |
| `arduino-smarthatch/src/main.cpp` | Arduino Uno (ATmega328P) | Incubator control: DHT22, relays, servo egg turner, LCD, buzzer, ESP32 UART. |
| `arduino-smarthatch/platformio.ini` | PlatformIO | Reproducible Uno build (`env:uno`, COM3, pinned libraries). |
| `esp32-smarthatch/esp32-smarthatch.ino` | ESP32 (Arduino core) | DS1307 RTC, UART2 bridge to the Uno, Supabase REST uploads, egg-settings poll, completion events. |

The Uno source is the attached sketch copied byte-for-byte into PlatformIO's
`src/main.cpp` layout. The ESP32 sketch is copied unchanged.

## Wiring

### Arduino Uno pin map

| Function | Pin | Notes |
| --- | --- | --- |
| DHT22 data | D2 | 10 kΩ pull-up to 3.3 V/5 V per module |
| Servo (egg turner) | D3 | Detached when idle to avoid jitter and holding current |
| Humidifier 1 relay | D5 | Active LOW; disabled by default (`HUMIDIFIER1_ENABLED = false`) |
| Humidifier relay | D6 | Active LOW |
| Buzzer | D7 | Active HIGH |
| Bulb relay | D10 | Active LOW |
| Fan relay | D12 | Active LOW |
| LCD I²C | A4 (SDA), A5 (SCL) | `LiquidCrystal_I2C lcd(0x27, 16, 2)`; use `0x3F` if the display stays blank |
| ESP32 RX (Uno TX) | A3 | Uno A3 → 1 kΩ → ESP32 GPIO16, 2 kΩ from GPIO16 to GND |
| ESP32 TX (Uno RX) | A0 | ESP32 GPIO17 → Uno A0 |
| USB serial | 9600 baud | Same baud as the ESP32 link |

> **Level shifting:** the Uno is 5 V and the ESP32 is 3.3 V. The 1 kΩ/2 kΩ
> divider is required on the Uno TX → ESP32 RX line. Common GND is required.

### ESP32 pin map

| Function | Pin |
| --- | --- |
| DS1307 SDA | GPIO21 |
| DS1307 SCL | GPIO22 |
| UART2 RX (from Uno) | GPIO16 |
| UART2 TX (to Uno) | GPIO17 |
| USB serial monitor | 115200 baud |

## UART protocol (9600 8N1, newline-terminated ASCII)

ESP32 → Uno, every 5 s unless noted:

- `RTC,YYYY,M,D,H,M,S` — current RTC time; the Uno derives the incubation day from it.
- `RTCERR,NOT_FOUND` / `RTCERR,NOT_RUNNING` — RTC fault reported to the Uno.
- `EGG,<NAME>,YYYY,M,D` — selected egg profile and Day-1 date, sent every 30 s
  and whenever the cloud setting changes. `<NAME>` must match an `EGG_TABLE`
  entry (`CHICKEN`, `DUCK`, `QUAIL`); max 7 characters, A–Z/0–9.
- `EGG,NONE` — clear the selection.
- `ACK,COMPLETE` — acknowledges the Uno's completion event.

Uno → ESP32:

- `{"t1":36.80,"h1":55.20}` — temperature °C and relative humidity %, every 30 s
  (skipped while the DHT22 is faulted).
- `EVT,COMPLETE,<EGG>,<DAY>` — incubation complete; repeated every 30 s until
  `ACK,COMPLETE` arrives.

The protocol has no checksum. A DHT22 read masks interrupts for several
milliseconds, so an occasional inbound line can be truncated; both sides
retransmit their important messages.

## Uno control behaviour

- **Bulb:** ON at or below `tempOn`, OFF at or above `tempOff`, otherwise holds
  its current state (per-profile hysteresis).
- **Humidifier:** ON below the humidity band, OFF at the top of the band.
  Pre-lockdown band `humLow..humHigh`; from `lockdownDay` on,
  `lockHumLow..lockHumHigh`.
- **Fan:** ON when `temperature >= tempOff + 0.2` or humidity is more than
  3 points above the band; OFF once temperature is back at/below `tempOff` and
  humidity is within 1 point of the band top.
- **Servo:** turns every 4 hours between 45° and 135°, returns to 90° and stops
  at lockdown or when no egg is selected. Moves one degree per 40 ms.
- **Completion:** on `day >= totalDays`, a 5-minute buzzer pattern plus
  `EVT,COMPLETE` retransmission until ACK.
- **Fail-safe:** three consecutive DHT22 read failures turn bulb, fan, and both
  humidifiers OFF and start the fault beep. Control resumes on a good reading.
- **Persistence:** egg selection and Day-1 date are stored in EEPROM
  (`magic 0xE6` at address 0) and survive power loss.

## Building and flashing (PlatformIO)

```powershell
cd docs\firmware\arduino-smarthatch
pio run                 # compile
pio run -t upload       # flash to the board on COM3
pio device monitor -b 9600
```

`platformio.ini` pins:

- `platform = atmelavr`, `board = uno`, `framework = arduino`
- `adafruit/DHT sensor library@1.4.6`
- `adafruit/Adafruit Unified Sensor@1.1.14`
- `marcoschwartz/LiquidCrystal_I2C@1.1.4`
- `arduino-libraries/Servo@1.2.2` (PlatformIO's AVR framework does not bundle `Servo.h`)

Close any other serial monitor before uploading. If PlatformIO's `pio` is not
on `PATH`, use `%USERPROFILE%\.platformio\penv\Scripts\pio.exe`.

### ESP32 sketch

The ESP32 sketch is distributed as a plain `.ino` for the Arduino IDE because
it depends on the installed ESP32 core and `RTClib`. It has **no** PlatformIO
environment in this folder.

Before flashing it, replace the placeholder credentials at the top of
`esp32-smarthatch.ino` (`YOUR_WIFI_NAME`, `YOUR_WIFI_PASSWORD`,
`YOUR-PROJECT.supabase.co`, `YOUR_SUPABASE_ANON_KEY`) or, preferably, move them
to a gitignored `secrets.h`. Never commit real keys.

First-time RTC setup (pick one):

- Serial Monitor at 115200 baud: `SET,2026,12,9,14,30,00`
- Set `SET_RTC_FROM_COMPILE_TIME` to `1`, upload once, then set it back to `0` and
  upload again.

Bench-test egg selection from the USB monitor: `EGG,QUAIL,2026,12,8` or
`EGG,NONE`.

## Relationship to the v2 ingest path

This pair speaks the **legacy** Supabase contract:

- posts to `public.sensor_readings` with only `apikey` and `Authorization`;
- polls `public.incubator_settings` (row `id = 1`);
- inserts completion events into `public.incubator_events`.

The current repo firmware (`arduino/SmartHatch_ESP32_Ingest/` and
`arduino/SmartHatch_ESP32_V2/`) targets the per-device Edge Function
`/functions/v1/sensor-ingest` with `X-Device-Id`, `X-Device-Key`,
`X-Request-Nonce`, `X-Request-Timestamp`, and writes through
`ingest_sensor_reading_v2`. Do not mix the two: pair this Uno sketch only with
the ESP32 bridge in this folder, and expect the legacy tables/policies to be
absent on a project that only has the v2 schema.

Known limitations carried over from the handoff:

- `setInsecure()` disables TLS certificate validation (test-only).
- One pending reading is kept in RAM on the ESP32; a reboot loses it.
- The Uno prints a full status block every 4 s on USB serial; the LCD is the
  primary local display.
- `HUMIDIFIER1_ENABLED` is `false`, so D5 stays OFF even if wired.

## Safety

Bench only. Flash with the heater/bulb load disconnected and no eggs in the
incubator until the relay polarity, sensor readings, and LCD are verified. Do
not interrupt a running incubation batch to flash this firmware.
