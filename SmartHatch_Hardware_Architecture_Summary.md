# SmartHatch Hardware Architecture Summary

## Recommendation

Keep the **Arduino Uno**, add an **ESP32**, and retain **Supabase**. Remove the HC-05 Bluetooth module if Bluetooth is no longer required.

```text
Sensors, relays, servo, LCD and RTC
                 ↕
            Arduino Uno
     Local control and safety
                 ↕ Serial
               ESP32
                 ↕ Wi-Fi router / Internet
             Supabase
                 ↕
             Flutter app
```

No permanently connected laptop or nearby Bluetooth bridge phone is required. A working Wi-Fi router with internet access is needed for cloud monitoring. The Uno should continue controlling the incubator independently when the internet is unavailable.

## What Still Needs Checking

- **Available pins:** The hardware programmer must review the installed firmware and wiring before choosing an Uno-to-ESP32 serial connection. Uno pins D0/D1 are shared with USB programming/debugging.
- **Voltage compatibility:** Uno logic is generally 5 V; ESP32 GPIO is 3.3 V and is not 5-V tolerant. Appropriate level conversion and a suitable power arrangement are required. A development board accepting 5 V power does not mean its GPIO accepts 5 V.
- **Data messages:** The Uno must send machine-readable sensor/status messages to the ESP32. Displaying readings on the LCD alone does not make them available to the app. The ESP32-to-Supabase and cloud-to-app paths still need implementation and testing.
- **Timing:** The installed firmware reportedly uses `millis()`, which resets on restart. The DS1307 RTC must actually be integrated, and batch start time/state must be saved, for reliable timing recovery after restart. The RTC does not keep heaters or fans powered during an outage.
- **Power capacity:** The listed 12 V, 2 A adapter supplies only 24 W. It is insufficient if it powers the listed 25 W bulbs. Confirm whether the bulbs have a separate supply and check the complete system's power requirements, including servo current peaks.
- **Reading freshness:** The app should show timestamps and mark stale/offline readings instead of presenting old values as live. Uploading missed readings later requires explicit buffering and retry logic.

## Next Steps

1. Obtain the exact installed `.ino` firmware, including any additional sketch tabs, and the wiring/pin map from the hardware programmer.
2. Verify sensor readings, standalone control, safety behavior and RTC integration.
3. Agree on a structured serial message format for sensor readings and operating status.
4. Add the ESP32 with appropriate wiring, voltage conversion and power.
5. Connect ESP32 → Supabase → Flutter app using secure, restricted device access. Never embed a Supabase `service_role` key in firmware or the app.
6. Test Wi-Fi loss, reconnection, stale-reading indicators and power-restart recovery.

## Defense Priority

With the November 10–11 defense approaching, prioritize working monitoring and safe local operation. **Avoid migrating to Firebase or replacing the entire controller.** Supabase is suitable; the immediate gap is hardware-to-cloud-to-app integration.

This is a proposed architecture, not confirmation that the integration has been implemented or tested.
