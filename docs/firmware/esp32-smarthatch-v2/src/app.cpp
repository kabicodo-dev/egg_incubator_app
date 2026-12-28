#include "app.h"

#include <stdarg.h>
#include <stdio.h>

static SemaphoreHandle_t s_stateMutex = nullptr;
static SemaphoreHandle_t s_logMutex = nullptr;
static smarthatch::DeviceSettings s_settings;
static TimeSnapshot s_time;
static volatile bool s_wifiConnected = false;
static volatile bool s_portalActive = false;
static volatile bool s_authError = false;

void appStateBegin() {
  if (s_stateMutex == nullptr) {
    s_stateMutex = xSemaphoreCreateMutex();
  }
  if (s_logMutex == nullptr) {
    s_logMutex = xSemaphoreCreateMutex();
  }
  if (s_stateMutex == nullptr || s_logMutex == nullptr) {
    Serial.println("FATAL: could not create RTOS mutexes");
    delay(1000);
    ESP.restart();
  }
}

void appLog(const char *format, ...) {
  char buffer[224];
  va_list args;
  va_start(args, format);
  vsnprintf(buffer, sizeof(buffer), format, args);
  va_end(args);

  if (s_logMutex != nullptr &&
      xSemaphoreTake(s_logMutex, pdMS_TO_TICKS(50)) == pdTRUE) {
    Serial.print(buffer);
    xSemaphoreGive(s_logMutex);
  } else {
    Serial.print(buffer);
  }
}

bool timeSnapshotGet(TimeSnapshot &out) {
  if (s_stateMutex == nullptr) return false;
  if (xSemaphoreTake(s_stateMutex, pdMS_TO_TICKS(50)) != pdTRUE) return false;
  out = s_time;
  xSemaphoreGive(s_stateMutex);
  return true;
}

void timeSnapshotSet(const TimeSnapshot &in) {
  if (s_stateMutex == nullptr) return;
  if (xSemaphoreTake(s_stateMutex, pdMS_TO_TICKS(50)) != pdTRUE) return;
  s_time = in;
  xSemaphoreGive(s_stateMutex);
}

bool settingsGet(smarthatch::DeviceSettings &out) {
  if (s_stateMutex == nullptr) return false;
  if (xSemaphoreTake(s_stateMutex, pdMS_TO_TICKS(50)) != pdTRUE) return false;
  out = s_settings;
  xSemaphoreGive(s_stateMutex);
  return true;
}

void settingsSet(const smarthatch::DeviceSettings &in) {
  if (s_stateMutex == nullptr) return;
  if (xSemaphoreTake(s_stateMutex, pdMS_TO_TICKS(50)) != pdTRUE) return;
  s_settings = in;
  xSemaphoreGive(s_stateMutex);
}

void appSetWifiConnected(bool connected) { s_wifiConnected = connected; }
bool appWifiConnected() { return s_wifiConnected; }

void appSetPortalActive(bool active) { s_portalActive = active; }
bool appPortalActive() { return s_portalActive; }

void appSetAuthError(bool present) { s_authError = present; }
bool appAuthError() { return s_authError; }

const char *clockStatusName(ClockStatus status) {
  switch (status) {
    case ClockStatus::Unknown: return "unknown";
    case ClockStatus::Unsynced: return "unsynced";
    case ClockStatus::Synced: return "synced";
    default: return "unknown";
  }
}
