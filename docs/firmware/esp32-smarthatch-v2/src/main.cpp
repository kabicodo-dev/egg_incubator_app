// SmartHatch ESP32 v2 - entry point.
//
// FreeRTOS split:
//   network task (core 0): WiFi/provisioning, SNTP, settings poll, ingest;
//   UART task (core 1): Serial2 to the Uno, RTC/EGG/CFG sends and parsing;
//   Arduino loop(): USB console, provisioning button, status LED, status log.
#include "app.h"

#include <WiFi.h>
#include <esp_mac.h>
#include <esp_system.h>
#include <string.h>

static uint32_t s_lastStatusPrintMs = 0;
static bool s_statusPrintedOnce = false;
static volatile bool s_statusRequested = false;

static uint32_t s_ledPeriodMs = 0;
static uint32_t s_ledLastToggleMs = 0;
static bool s_ledOn = false;

static void setStatusLed(bool on) {
  if (kPinStatusLed < 0) return;
  digitalWrite(kPinStatusLed,
               kStatusLedActiveHigh ? (on ? HIGH : LOW) : (on ? LOW : HIGH));
  s_ledOn = on;
}

static void statusLedBegin() {
  if (kPinStatusLed < 0) return;
  pinMode(kPinStatusLed, OUTPUT);
  setStatusLed(false);
  s_ledLastToggleMs = millis();
}

static void statusLedService() {
  if (kPinStatusLed < 0) return;
  uint32_t period = 0;
  if (provisionPortalActive()) {
    period = kStatusLedPortalPeriodMs;
  } else if (!provisionWifiConnected()) {
    period = kStatusLedWifiPeriodMs;
  } else if (!timeIsSynced()) {
    period = kStatusLedClockPeriodMs;
  } else if (appAuthError()) {
    period = kStatusLedAuthPeriodMs;
  }

  if (period != s_ledPeriodMs) {
    s_ledPeriodMs = period;
    s_ledLastToggleMs = millis();
  }
  if (period == 0) {
    if (!s_ledOn) setStatusLed(true);
    return;
  }
  if (millis() - s_ledLastToggleMs >= period) {
    s_ledLastToggleMs = millis();
    setStatusLed(!s_ledOn);
  }
}

static bool provisionButtonDown() {
  if (kPinProvisionButton < 0) return false;
  const int value = digitalRead(kPinProvisionButton);
  return kProvisionButtonActiveLow ? value == LOW : value == HIGH;
}

static void provisionButtonBegin() {
  if (kPinProvisionButton < 0) return;
  pinMode(kPinProvisionButton, kProvisionButtonActiveLow ? INPUT_PULLUP : INPUT);
}

static void handleProvisionButton() {
  if (kPinProvisionButton < 0) return;
  static bool armed = false;
  static bool wasDown = false;
  static bool fired = false;
  static uint32_t downAtMs = 0;

  const unsigned long now = millis();
  if (!armed) {
    if (!provisionButtonDown() && now >= kProvisionButtonGraceMs) {
      armed = true;
    }
    return;
  }

  const bool down = provisionButtonDown();
  if (down && !wasDown) {
    downAtMs = now;
    fired = false;
  }
  if (down && !fired && (now - downAtMs) >= kPortalButtonHoldMs) {
    fired = true;
    appLog("[BTN] long press: opening setup portal (credentials kept)\n");
    provisionRequestPortal();
  }
  wasDown = down;
}

static bool parseProvFields(const String &rest, String out[5]) {
  int start = 0;
  for (int i = 0; i < 5; i++) {
    const int comma = rest.indexOf(',', start);
    if (i < 4) {
      if (comma < 0) return false;
      out[i] = rest.substring(start, comma);
      start = comma + 1;
    } else {
      if (comma >= 0) return false;  // too many fields
      out[i] = rest.substring(start);
    }
  }
  return true;
}

static void handleUsbSerial() {
  // PROV can carry a 512-character device key and a 512-character anon key.
  static char line[1600];
  static size_t length = 0;
  static bool overflow = false;

  while (Serial.available() > 0) {
    const int value = Serial.read();
    if (value < 0) break;
    const char c = static_cast<char>(value);
    if (c == '\n') {
      line[length] = '\0';
      if (!overflow && length > 0) {
        String text(line);
        const int comma = text.indexOf(',');
        String command = comma < 0 ? text : text.substring(0, comma);
        String rest = comma < 0 ? String("") : text.substring(comma + 1);
        command.trim();
        command.toUpperCase();

        if (command == "PORTAL") {
          appLog("[CMD] setup portal requested\n");
          provisionRequestPortal();
        } else if (command == "STATUS") {
          s_statusRequested = true;
        } else if (command == "POLL") {
          appLog("[CMD] settings poll requested\n");
          settingsForcePoll();
        } else if (command == "WIFI") {
          const int split = rest.indexOf(',');
          if (split < 0) {
            appLog("[CMD] usage: WIFI,<ssid>,<password> (password may be empty)\n");
          } else {
            String error;
            const String ssid = rest.substring(0, split);
            const String pass = rest.substring(split + 1);
            if (provisionSerialWifi(ssid.c_str(), pass.c_str(), error)) {
              appLog("[CMD] WIFI queued for ssid=\"%s\" (password hidden)\n",
                     ssid.c_str());
            } else {
              appLog("[CMD] WIFI rejected: %s\n", error.c_str());
            }
          }
        } else if (command == "PROV") {
          String fields[5];
          if (!parseProvFields(rest, fields)) {
            appLog("[CMD] usage: PROV,<device_id>,<device_key>,<base_url>,"
                   "<anon_key>,<batch_id>\n");
          } else {
            String error;
            if (provisionSerialIdentity(
                    fields[0].c_str(), fields[1].c_str(), fields[2].c_str(),
                    fields[3].c_str(), fields[4].c_str(), error)) {
              appLog("[CMD] PROV queued for device_id=%s (key hidden)\n",
                     fields[0].c_str());
            } else {
              appLog("[CMD] PROV rejected: %s\n", error.c_str());
            }
          }
        } else if (command == "WIFI?" || command == "PROV?") {
          String error;
          if (!provisionRequestSerialStatus(error)) {
            appLog("[CMD] status rejected: %s\n", error.c_str());
          }
        } else if (command == "RESET") {
          provisionRequestWifiReset();
        } else if (command == "FACTORY") {
          provisionRequestFactoryReset();
        } else if (command == "HELP") {
          appLog("[CMD] PORTAL, STATUS, POLL, WIFI,<ssid>,<pass>, "
                 "PROV,<id>,<key>,<url>,<anon>,<batch>, WIFI?, PROV?, RESET, "
                 "FACTORY, HELP\n");
        } else {
          appLog("[CMD] unknown command (try HELP)\n");
        }
      } else if (overflow) {
        appLog("[CMD] line too long; ignored\n");
      }
      // Do not leave credentials in the line buffer.
      memset(line, 0, sizeof(line));
      length = 0;
      overflow = false;
    } else if (c != '\r') {
      if (length < sizeof(line) - 1) {
        line[length++] = c;
      } else {
        overflow = true;
      }
    }
  }
}

static void printStatus() {
  char provisionLine[192];
  char settingsLine[256];
  char ingestLine[256];
  char uartLine[256];
  provisionStatusLine(provisionLine, sizeof(provisionLine));
  settingsStatusLine(settingsLine, sizeof(settingsLine));
  ingestStatusLine(ingestLine, sizeof(ingestLine));
  uartLinkStatusLine(uartLine, sizeof(uartLine));

  const uint32_t syncAge = timeLastSyncAgeMs();
  char timeLine[160];
  if (syncAge == 0xFFFFFFFFUL) {
    snprintf(timeLine, sizeof(timeLine), "clock=%s rtc=%s/%s sync=never",
             clockStatusName(timeClockStatus()), timeRtcFound() ? "found" : "none",
             timeRtcRunning() ? "running" : "stopped");
  } else {
    snprintf(timeLine, sizeof(timeLine), "clock=%s rtc=%s/%s syncAgeMs=%lu",
             clockStatusName(timeClockStatus()), timeRtcFound() ? "found" : "none",
             timeRtcRunning() ? "running" : "stopped",
             static_cast<unsigned long>(syncAge));
  }

  appLog("[status] %s\n", provisionLine);
  appLog("[status] %s\n", timeLine);
  appLog("[status] %s\n", settingsLine);
  appLog("[status] %s\n", ingestLine);
  appLog("[status] %s\n", uartLine);
  appLog("[status] freeHeap=%lu authError=%s\n",
         static_cast<unsigned long>(ESP.getFreeHeap()),
         appAuthError() ? "yes" : "no");
}

static void printStatusIfDue() {
  const unsigned long now = millis();
  if (!s_statusRequested && s_statusPrintedOnce &&
      (now - s_lastStatusPrintMs) < kStatusPrintIntervalMs) {
    return;
  }
  s_statusRequested = false;
  s_statusPrintedOnce = true;
  s_lastStatusPrintMs = now;
  printStatus();
}

static const char *resetReasonName(esp_reset_reason_t reason) {
  switch (reason) {
    case ESP_RST_POWERON: return "power-on";
    case ESP_RST_EXT: return "external-pin";
    case ESP_RST_SW: return "software";
    case ESP_RST_PANIC: return "panic";
    case ESP_RST_INT_WDT: return "interrupt-wdt";
    case ESP_RST_TASK_WDT: return "task-wdt";
    case ESP_RST_WDT: return "other-wdt";
    case ESP_RST_BROWNOUT: return "brownout";
    case ESP_RST_SDIO: return "sdio";
    case ESP_RST_DEEPSLEEP: return "deepsleep";
    default: return "unknown";
  }
}

static void networkTask(void *argument) {
  (void)argument;
  appLog("[NET] task started on core %d\n", kNetTaskCore);

  for (;;) {
    const unsigned long now = millis();
    timeService(now);
    provisionService(now);

    UartEvent event;
    while (uartLinkTakeEvent(event, 0)) {
      ingestOnUartEvent(event);
    }

    // Keep the setup portal responsive: no cloud poll or ingest while the
    // unit is unprovisioned or the portal owns the radio.
    if (provisionIsComplete() && !provisionPortalActive()) {
      settingsService(now);
      ingestService(now);
    }

    printStatusIfDue();
    vTaskDelay(pdMS_TO_TICKS(provisionPortalActive() ? 5 : 20));
  }
}

void setup() {
  Serial.begin(kUsbBaud);
  delay(250);

  uint8_t mac[6] = {0};
  char macText[18] = "unknown";
  if (esp_read_mac(mac, ESP_MAC_WIFI_STA) == ESP_OK) {
    snprintf(macText, sizeof(macText), "%02X:%02X:%02X:%02X:%02X:%02X", mac[0],
             mac[1], mac[2], mac[3], mac[4], mac[5]);
  }

  appStateBegin();
  appLog("\n\nSMARTHATCH ESP32 v2\n");
  appLog("firmware=%s\n", kFirmwareVersion);
  appLog("chip MAC=%s resetReason=%d (%s)\n", macText,
         static_cast<int>(esp_reset_reason()),
         resetReasonName(esp_reset_reason()));

  provisionBegin();
  timeBegin();
  settingsBegin();
  ingestBegin();
  uartLinkBegin();
  statusLedBegin();
  provisionButtonBegin();

  const BaseType_t created = xTaskCreatePinnedToCore(
      networkTask, "network", kNetTaskStackBytes, nullptr, 2, nullptr,
      kNetTaskCore);
  if (created != pdPASS) {
    appLog("FATAL: could not create network task\n");
    delay(1000);
    ESP.restart();
  }

  appLog("[BOOT] setup complete; use PORTAL for setup, STATUS for diagnostics\n");
}

void loop() {
  handleUsbSerial();
  handleProvisionButton();
  statusLedService();
  vTaskDelay(pdMS_TO_TICKS(20));
}
