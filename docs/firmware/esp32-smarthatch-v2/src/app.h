// Shared SmartHatch v2 firmware API and cross-task state.
#pragma once

#include <Arduino.h>
#include <freertos/FreeRTOS.h>
#include <freertos/semphr.h>
#include <freertos/queue.h>

#include "config.h"
#include "protocol.h"
#include "settings_model.h"

class HTTPClient;

enum class ClockStatus : uint8_t {
  Unknown = 0,
  Unsynced,
  Synced,
};

const char *clockStatusName(ClockStatus status);

struct TimeSnapshot {
  ClockStatus status = ClockStatus::Unknown;
  bool hasEpoch = false;
  uint32_t epoch = 0;
  uint32_t capturedMs = 0;
  bool rtcFound = false;
  bool rtcRunning = false;
};

struct UartEvent {
  enum class Type : uint8_t { Reading = 0, Completion } type = Type::Reading;
  bool temperatureValid = false;
  bool humidityValid = false;
  float temperatureC = 0.0f;
  float humidityPercent = 0.0f;
  char eggName[8] = {0};
  uint16_t day = 0;
};

// app.cpp
void appStateBegin();
void appLog(const char *format, ...);
bool timeSnapshotGet(TimeSnapshot &out);
void timeSnapshotSet(const TimeSnapshot &in);
bool settingsGet(smarthatch::DeviceSettings &out);
void settingsSet(const smarthatch::DeviceSettings &in);
void appSetWifiConnected(bool connected);
bool appWifiConnected();
void appSetPortalActive(bool active);
bool appPortalActive();
void appSetAuthError(bool present);
bool appAuthError();

// wifi_provision.cpp
void provisionBegin();
void provisionService(unsigned long now);
bool provisionIsComplete();
bool provisionPortalActive();
void provisionRequestPortal();
// Deferred NVS reset, applied by the network task. WiFi clears the STA
// credentials only; Factory clears device identity and the settings cache too.
void provisionRequestWifiReset();
void provisionRequestFactoryReset();
// USB serial provisioning, parsed by loop() and applied by the network task.
// The setters copy and validate only; they never log the key or password.
bool provisionSerialWifi(const char *ssid, const char *password, String &error);
bool provisionSerialIdentity(const char *deviceId, const char *deviceKey,
                             const char *baseUrl, const char *anonKey,
                             const char *batchId, String &error);
// Queues a WIFI? / PROV? status print on the network task. Never prints the
// password, device key or anon key.
bool provisionRequestSerialStatus(String &error);
bool provisionWifiConnected();
const String &provisionDeviceId();
const String &provisionDeviceKey();
const String &provisionBaseUrl();
const String &provisionAnonKey();
const String &provisionBatchId();
void provisionStatusLine(char *out, size_t capacity);

// time_sync.cpp
void timeBegin();
void timeService(unsigned long now);
void timeRequestSntp();
bool timeIsSynced();
bool timeHasPlausibleEpoch();
ClockStatus timeClockStatus();
bool timeIso8601Now(char *out, size_t capacity, bool withMillis);
bool timeRequestTimestamp(char *out, size_t capacity);
bool timeFormatEpoch(uint32_t epoch, char *out, size_t capacity, bool withMillis);
uint32_t timeLastSyncAgeMs();
bool timeRtcFound();
bool timeRtcRunning();

// settings_poll.cpp
void settingsBegin();
void settingsService(unsigned long now);
void settingsForcePoll();
void settingsStatusLine(char *out, size_t capacity);
// False until a response (or the restored cache) carries a valid start_date.
// When false the UART link must not send EGG.
bool settingsStartDateValid();

// ingest.cpp
void ingestBegin();
void ingestService(unsigned long now);
void ingestOnUartEvent(const UartEvent &event);
void ingestStatusLine(char *out, size_t capacity);
bool ingestIsAuthBlocked();
bool ingestAddDeviceHeaders(HTTPClient &http);
bool ingestMakeNonce(char *out, size_t capacity);
bool ingestMakeRequestTimestamp(char *out, size_t capacity);

// uart_link.cpp
void uartLinkBegin();
bool uartLinkTakeEvent(UartEvent &event, uint32_t waitTicks);
void uartLinkStatusLine(char *out, size_t capacity);
