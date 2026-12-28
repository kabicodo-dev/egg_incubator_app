// UART2 link to the Arduino Uno. This task owns Serial2; the network task owns
// WiFi/HTTP and consumes parsed readings from a FreeRTOS queue. No blocking
// while-loops: only bytes already available are read each pass.
#include "app.h"

#include <string.h>
#include <time.h>

static QueueHandle_t s_eventQueue = nullptr;
static uint32_t s_lastRtcSendMs = 0;
static uint32_t s_lastEggSendMs = 0;
static uint32_t s_lastSettingsCheckMs = 0;
static uint32_t s_lastUnknownLogMs = 0;
static char s_lastEggLine[40] = {0};
static char s_cfgErrCode[16] = {0};
static uint16_t s_cfgSeq = 0;
static uint32_t s_cfgLastHash = 0;
static bool s_cfgHasHash = false;
static bool s_cfgPending = false;
static bool s_cfgAcked = false;
static bool s_cfgLastSentMsSet = false;
static uint32_t s_cfgLastSentMs = 0;
static uint8_t s_cfgErrCount = 0;
static volatile uint32_t s_linesFromUno = 0;
static volatile uint32_t s_readings = 0;
static volatile uint32_t s_badReadings = 0;
static volatile uint32_t s_events = 0;
static volatile uint32_t s_unknownLines = 0;
static volatile uint32_t s_eventDrops = 0;

static void pushEvent(const UartEvent &event) {
  if (s_eventQueue == nullptr) return;
  if (xQueueSend(s_eventQueue, &event, 0) == pdTRUE) return;
  UartEvent dropped;
  if (xQueueReceive(s_eventQueue, &dropped, 0) == pdTRUE) {
    s_eventDrops++;
  }
  xQueueSend(s_eventQueue, &event, 0);
}

static uint16_t nextCfgSequence() {
  s_cfgSeq++;
  if (s_cfgSeq == 0) s_cfgSeq = 1;
  return s_cfgSeq;
}

static void refreshSettings() {
  smarthatch::DeviceSettings settings;
  if (!settingsGet(settings) || !settings.valid) {
    s_cfgPending = false;
    s_cfgHasHash = false;
    return;
  }
  smarthatch::CfgPayload payload;
  if (!smarthatch::settingsBuildCfg(settings, payload)) {
    s_cfgPending = false;
    s_cfgHasHash = false;
    return;
  }
  const uint32_t hash = smarthatch::settingsCfgSignature(payload);
  if (s_cfgHasHash && hash == s_cfgLastHash) return;

  s_cfgLastHash = hash;
  s_cfgHasHash = true;
  s_cfgSeq = nextCfgSequence();
  s_cfgPending = true;
  s_cfgAcked = false;
  s_cfgErrCount = 0;
  s_cfgErrCode[0] = '\0';
  s_cfgLastSentMs = 0;
  s_cfgLastSentMsSet = false;
  appLog("[UART] settings changed -> CFG seq %u (batch %s profile %s)\n",
         s_cfgSeq, settings.batchId, settings.profileCode);
}

static void serviceRtc(unsigned long now) {
  if (s_lastRtcSendMs != 0 && (now - s_lastRtcSendMs) < kRtcSendIntervalMs) {
    return;
  }
  s_lastRtcSendMs = now;

  TimeSnapshot snapshot;
  if (!timeSnapshotGet(snapshot)) return;
  if (snapshot.hasEpoch) {
    uint32_t epoch = snapshot.epoch + (now - snapshot.capturedMs) / 1000UL;
    time_t value = static_cast<time_t>(epoch);
    struct tm parts;
    if (gmtime_r(&value, &parts) != nullptr) {
      char buffer[40];
      snprintf(buffer, sizeof(buffer), "RTC,%d,%d,%d,%d,%d,%d",
               parts.tm_year + 1900, parts.tm_mon + 1, parts.tm_mday,
               parts.tm_hour, parts.tm_min, parts.tm_sec);
      Serial2.println(buffer);
    }
    return;
  }
  Serial2.println(snapshot.rtcFound ? "RTCERR,NOT_RUNNING" : "RTCERR,NOT_FOUND");
}

static bool s_eggSuppressed = false;

static void serviceEgg(unsigned long now) {
  smarthatch::DeviceSettings settings;
  if (!settingsGet(settings) || !settings.valid) return;
  // No validated batch start date means no EGG: the Uno must keep its stored
  // (real) start date rather than adopt a guessed one.
  if (!settingsStartDateValid()) {
    if (!s_eggSuppressed) {
      s_eggSuppressed = true;
      appLog("[UART] EGG not sent: start_date missing (Uno keeps its stored date)\n");
    }
    return;
  }
  s_eggSuppressed = false;
  char line[40];
  if (!smarthatch::settingsFormatEgg(settings, line, sizeof(line))) return;
  if (strcmp(line, s_lastEggLine) == 0 &&
      (now - s_lastEggSendMs) < kEggSendIntervalMs) {
    return;
  }
  Serial2.println(line);
  strncpy(s_lastEggLine, line, sizeof(s_lastEggLine) - 1);
  s_lastEggLine[sizeof(s_lastEggLine) - 1] = '\0';
  s_lastEggSendMs = now;
  appLog("[UART] %s (day 1, UTC)\n", line);
}

static void serviceCfg(unsigned long now) {
  if (!s_cfgPending || s_cfgAcked) return;
  if (s_cfgLastSentMsSet &&
      (now - s_cfgLastSentMs) < kCfgRetryIntervalMs) {
    return;
  }

  smarthatch::DeviceSettings settings;
  if (!settingsGet(settings) || !settings.valid) return;
  smarthatch::CfgPayload payload;
  if (!smarthatch::settingsBuildCfg(settings, payload)) return;
  payload.seq = s_cfgSeq;
  char line[128];
  if (!smarthatch::settingsFormatCfg(payload, line, sizeof(line))) return;

  Serial2.println(line);
  s_cfgLastSentMs = now;
  s_cfgLastSentMsSet = true;
  appLog("[UART] CFG seq %u sent (retry every %lu ms until ACK)\n", s_cfgSeq,
         static_cast<unsigned long>(kCfgRetryIntervalMs));
}

static void handleCfgAck(const char *line) {
  uint16_t sequence = 0;
  if (!parseCfgAck(line, sequence)) {
    appLog("[UART] malformed ACK,CFG line ignored\n");
    return;
  }
  if (sequence != s_cfgSeq) {
    appLog("[UART] ACK,CFG seq %u ignored (current %u)\n", sequence, s_cfgSeq);
    return;
  }
  s_cfgAcked = true;
  s_cfgPending = false;
  s_cfgErrCount = 0;
  s_cfgErrCode[0] = '\0';
  appLog("[UART] CFG seq %u applied by Uno\n", sequence);
}

static void handleCfgErr(const char *line) {
  uint16_t sequence = 0;
  char code[16] = {0};
  if (!parseCfgErr(line, sequence, code, sizeof(code))) {
    appLog("[UART] malformed ERR,CFG line ignored\n");
    return;
  }
  if (sequence != s_cfgSeq) {
    appLog("[UART] ERR,CFG seq %u ignored (current %u)\n", sequence, s_cfgSeq);
    return;
  }
  strncpy(s_cfgErrCode, code, sizeof(s_cfgErrCode) - 1);
  s_cfgErrCode[sizeof(s_cfgErrCode) - 1] = '\0';
  s_cfgErrCount++;
  appLog("[UART] CFG seq %u rejected by Uno: %s (attempt %u/%u)\n", sequence,
         code, s_cfgErrCount, kCfgMaxErrRetries);
  if (s_cfgErrCount >= kCfgMaxErrRetries) {
    s_cfgPending = false;
    appLog("[UART] giving up on CFG seq %u until settings change\n", sequence);
    return;
  }
  // Retry the same sequence after the normal retry interval; a retry can
  // succeed if the previous frame was corrupted in transit.
  s_cfgLastSentMs = millis();
  s_cfgLastSentMsSet = true;
}

static void processLine(char *line) {
  s_linesFromUno++;
  if (line == nullptr || *line == '\0') return;

  if (line[0] == '{') {
    const UnoReading reading = parseUnoReading(line);
    UartEvent event;
    event.type = UartEvent::Type::Reading;
    event.temperatureValid = reading.temperatureValid;
    event.humidityValid = reading.humidityValid;
    event.temperatureC = reading.temperatureC;
    event.humidityPercent = reading.humidityPercent;
    if (reading.temperatureValid || reading.humidityValid) {
      s_readings++;
    } else {
      s_badReadings++;
      appLog("[UART] invalid reading from Uno: %s\n", line);
    }
    pushEvent(event);
    return;
  }

  if (strncmp(line, "EVT,", 4) == 0) {
    char egg[8] = {0};
    uint16_t day = 0;
    if (!parseCompletionEvent(line, egg, sizeof(egg), day)) {
      appLog("[UART] malformed completion event ignored: %s\n", line);
      return;
    }
    UartEvent event;
    event.type = UartEvent::Type::Completion;
    strncpy(event.eggName, egg, sizeof(event.eggName) - 1);
    event.day = day;
    s_events++;
    pushEvent(event);
    return;
  }

  if (strncmp(line, "ACK,CFG,", 8) == 0) {
    handleCfgAck(line);
    return;
  }

  if (strncmp(line, "ERR,CFG,", 8) == 0) {
    handleCfgErr(line);
    return;
  }

  if (strncmp(line, "ACK,COMPLETE", 12) == 0) {
    appLog("[UART] unexpected ACK,COMPLETE from Uno ignored\n");
    return;
  }

  const unsigned long now = millis();
  if (now - s_lastUnknownLogMs >= 30000UL) {
    s_lastUnknownLogMs = now;
    appLog("[UART] unknown line from Uno: %s\n", line);
  }
  s_unknownLines++;
}

static void uartTask(void *argument) {
  (void)argument;
  char line[128];
  size_t length = 0;
  bool overflow = false;

  appLog("[UART] task started on core %d\n", kUartTaskCore);
  for (;;) {
    const unsigned long now = millis();

    while (Serial2.available() > 0) {
      const int value = Serial2.read();
      if (value < 0) break;
      const char c = static_cast<char>(value);
      if (c == '\n') {
        line[length] = '\0';
        if (!overflow && length > 0) {
          processLine(line);
        } else if (overflow) {
          appLog("[UART] line too long; discarded\n");
        }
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

    if ((now - s_lastSettingsCheckMs) >= 1000UL) {
      s_lastSettingsCheckMs = now;
      refreshSettings();
    }
    serviceRtc(now);
    serviceEgg(now);
    serviceCfg(now);
    vTaskDelay(pdMS_TO_TICKS(20));
  }
}

void uartLinkBegin() {
  Serial2.begin(kUartBaud, SERIAL_8N1, kPinUartRx, kPinUartTx);
  s_eventQueue = xQueueCreate(8, sizeof(UartEvent));
  if (s_eventQueue == nullptr) {
    appLog("[UART] could not create event queue\n");
    return;
  }
  const BaseType_t created = xTaskCreatePinnedToCore(
      uartTask, "uart-link", kUartTaskStackBytes, nullptr, 1, nullptr,
      kUartTaskCore);
  if (created != pdPASS) {
    appLog("[UART] could not create task\n");
  }
}

bool uartLinkTakeEvent(UartEvent &event, uint32_t waitTicks) {
  if (s_eventQueue == nullptr) return false;
  return xQueueReceive(s_eventQueue, &event, waitTicks) == pdTRUE;
}

void uartLinkStatusLine(char *out, size_t capacity) {
  if (out == nullptr || capacity == 0) return;
  snprintf(out, capacity,
           "lines=%lu readings=%lu bad=%lu events=%lu unknown=%lu drops=%lu "
           "cfgSeq=%u pending=%s acked=%s err=%s",
           static_cast<unsigned long>(s_linesFromUno),
           static_cast<unsigned long>(s_readings),
           static_cast<unsigned long>(s_badReadings),
           static_cast<unsigned long>(s_events),
           static_cast<unsigned long>(s_unknownLines),
           static_cast<unsigned long>(s_eventDrops),
           static_cast<unsigned>(s_cfgSeq), s_cfgPending ? "yes" : "no",
           s_cfgAcked ? "yes" : "no", s_cfgErrCode[0] ? s_cfgErrCode : "-");
}
