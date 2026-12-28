// SmartHatch device-settings contract: flat JSON -> validated settings ->
// the exact CFG line the Uno accepts. Pure C++ (no Arduino/HTTP) so the same
// rules are unit-tested on the host.
//
// Safety envelope (every present field is checked; one bad field rejects the
// whole object and the last-good settings stay in force):
//   target_temperature  20.5 .. 44.5 C   (derived tOn/tOff stay 20.0 .. 45.0)
//   target_humidity      0 .. 100 %
//   incubation_days      1 .. 60
//   lockdown_day         1 .. incubation_days
//   turning_interval_h   0 .. 24 (parsed and cached; the Uno CFG line has no
//                                turning-interval field)
//   poll_after_seconds   clamped 15 .. 3600 (operational, not safety)
//
// Derived CFG values use the same shape as the Uno's egg table: a +/-0.4 C
// temperature band and a +/-2.5 % humidity band. The lockdown humidity band is
// shifted +15 points, matching the shipped CHICKEN/DUCK/QUAIL profiles.
#pragma once

#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "crc16.h"
#include "json_flat.h"

namespace smarthatch {

static constexpr int kSettingsApiVersion = 2;

static constexpr float kTargetTempMinC = 20.5f;
static constexpr float kTargetTempMaxC = 44.5f;
static constexpr float kTargetHumidityMinPct = 0.0f;
static constexpr float kTargetHumidityMaxPct = 100.0f;
static constexpr int kIncubationDaysMin = 1;
static constexpr int kIncubationDaysMax = 60;
static constexpr int kTurningHoursMin = 0;
static constexpr int kTurningHoursMax = 24;
static constexpr int kPollAfterMinS = 15;
static constexpr int kPollAfterMaxS = 3600;
static constexpr int kPollAfterDefaultS = 60;

static constexpr int kTempHysteresisX10 = 4;         // +/-0.4 C
static constexpr int kHumidityHalfBandX10 = 25;      // +/-2.5 %
static constexpr int kLockdownHumidityOffsetX10 = 150;  // +15 points

static constexpr int kCfgTempMinX10 = 200;
static constexpr int kCfgTempMaxX10 = 450;
static constexpr int kCfgHumidityMinX10 = 0;
static constexpr int kCfgHumidityMaxX10 = 1000;

enum class SettingsParseResult : uint8_t {
  Ok = 0,
  Incomplete,   // a required field was absent
  Malformed,    // wrong type or not valid JSON
  OutOfRange,   // a field is outside the safety envelope
  Unsupported,  // an api_version this firmware does not understand
  NoProfile,    // credentials valid, but the batch has no active profile
};

inline const char *settingsParseResultName(SettingsParseResult result) {
  switch (result) {
    case SettingsParseResult::Ok: return "ok";
    case SettingsParseResult::Incomplete: return "incomplete";
    case SettingsParseResult::Malformed: return "malformed";
    case SettingsParseResult::OutOfRange: return "out_of_range";
    case SettingsParseResult::Unsupported: return "unsupported";
    case SettingsParseResult::NoProfile: return "no_profile";
    default: return "unknown";
  }
}

struct DeviceSettings {
  bool valid = false;
  int apiVersion = 0;
  char batchId[24] = {0};
  char profileCode[8] = {0};
  bool profileCodeValid = false;
  char eggType[16] = {0};
  char batchStatus[16] = {0};
  char settingsVersion[48] = {0};
  int startYear = 0;
  int startMonth = 0;
  int startDay = 0;
  float targetTemperatureC = 0.0f;
  float targetHumidityPercent = 0.0f;
  int incubationDays = 0;
  int turningIntervalHours = 4;
  int lockdownDay = 0;
  char settingsSource[24] = {0};
  char settingsUpdatedAt[32] = {0};
  char serverTime[32] = {0};
  int pollAfterSeconds = kPollAfterDefaultS;
};

// The values carried by CFG,<NAME>,<seq>,... (seq is assigned by the UART
// link; the rest is derived from DeviceSettings).
struct CfgPayload {
  char name[8] = {0};
  uint16_t seq = 0;
  uint8_t totalDays = 0;
  uint8_t lockdownDay = 0;
  uint16_t tOnX10 = 0;
  uint16_t tOffX10 = 0;
  uint16_t hLoX10 = 0;
  uint16_t hHiX10 = 0;
  uint16_t lkLoX10 = 0;
  uint16_t lkHiX10 = 0;
};

inline bool settingsIsLeapYear(int year) {
  return (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
}

inline int settingsDaysInMonth(int year, int month) {
  static const uint8_t kDays[12] = {31, 28, 31, 30, 31, 30,
                                    31, 31, 30, 31, 30, 31};
  if (month < 1 || month > 12) return 0;
  if (month == 2 && settingsIsLeapYear(year)) return 29;
  return kDays[month - 1];
}

inline bool parseIsoDate(const char *text, int &year, int &month, int &day) {
  if (text == nullptr) return false;
  if (strlen(text) != 10 || text[4] != '-' || text[7] != '-') return false;
  for (int i = 0; i < 10; i++) {
    if (i == 4 || i == 7) continue;
    if (text[i] < '0' || text[i] > '9') return false;
  }
  year = (text[0] - '0') * 1000 + (text[1] - '0') * 100 +
         (text[2] - '0') * 10 + (text[3] - '0');
  month = (text[5] - '0') * 10 + (text[6] - '0');
  day = (text[8] - '0') * 10 + (text[9] - '0');
  if (year < 2000 || year > 2099) return false;
  if (month < 1 || month > 12) return false;
  if (day < 1 || day > settingsDaysInMonth(year, month)) return false;
  return true;
}

inline bool settingsBatchIdValid(const char *text) {
  if (text == nullptr || *text == '\0') return false;
  const size_t length = strlen(text);
  if (length < 1 || length > 19) return false;
  if (text[0] < '1' || text[0] > '9') return false;
  for (size_t i = 0; i < length; i++) {
    if (text[i] < '0' || text[i] > '9') return false;
  }
  return true;
}

inline bool settingsProfileNameValid(const char *text) {
  if (text == nullptr || *text == '\0') return false;
  const size_t length = strlen(text);
  if (length < 1 || length > 7) return false;
  for (size_t i = 0; i < length; i++) {
    const char c = text[i];
    if (!((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9'))) return false;
  }
  return true;
}

inline void settingsUppercaseAscii(char *text) {
  if (text == nullptr) return;
  for (; *text != '\0'; text++) {
    if (*text >= 'a' && *text <= 'z') *text = static_cast<char>(*text - 'a' + 'A');
  }
}

inline int settingsClampInt(int value, int low, int high) {
  if (value < low) return low;
  if (value > high) return high;
  return value;
}

inline int settingsRoundTenths(float value) {
  return static_cast<int>(lroundf(value * 10.0f));
}

inline int settingsNextPollSeconds(int requested) {
  return settingsClampInt(requested, kPollAfterMinS, kPollAfterMaxS);
}

// Copy an optional string field, truncating rather than rejecting: these are
// diagnostic labels, not safety inputs.
inline void settingsCopyOptionalString(const char *json, const char *key,
                                       char *out, size_t capacity) {
  if (out == nullptr || capacity == 0) return;
  char value[64];
  if (jsonFlatGetString(json, key, value, sizeof(value))) {
    strncpy(out, value, capacity - 1);
    out[capacity - 1] = '\0';
    // These labels are logged; never let a server string inject control
    // characters into the serial log.
    for (size_t i = 0; out[i] != '\0'; i++) {
      const unsigned char c = static_cast<unsigned char>(out[i]);
      if (c < 0x20 || c == 0x7F) out[i] = '?';
    }
  }
}

inline bool settingsJsonLooksLikeObject(const char *json) {
  if (json == nullptr) return false;
  const char *start = json;
  while (*start == ' ' || *start == '\t' || *start == '\r' || *start == '\n') {
    start++;
  }
  if (*start != '{') return false;
  const size_t length = strlen(start);
  size_t end = length;
  while (end > 0) {
    const char c = start[end - 1];
    if (c != ' ' && c != '\t' && c != '\r' && c != '\n') break;
    end--;
  }
  return end >= 2 && start[end - 1] == '}';
}

// Parse the flat device-settings response. Unknown keys are ignored. A
// present but malformed field rejects the whole object; a required field that
// is absent reports Incomplete. `badField` points at a static key name.
inline SettingsParseResult settingsParseJson(const char *json,
                                             DeviceSettings &out,
                                             const char **badField = nullptr) {
  out = DeviceSettings();
  if (badField != nullptr) *badField = nullptr;
  if (!settingsJsonLooksLikeObject(json)) return SettingsParseResult::Malformed;

  long apiVersion = 0;
  {
    JsonFlatValue value;
    if (!jsonFlatFind(json, "api_version", value)) {
      if (badField != nullptr) *badField = "api_version";
      return SettingsParseResult::Incomplete;
    }
    if (value.type != JsonFlatType::Number ||
        floor(value.number) != value.number) {
      if (badField != nullptr) *badField = "api_version";
      return SettingsParseResult::Malformed;
    }
    apiVersion = static_cast<long>(value.number);
  }
  if (apiVersion != kSettingsApiVersion) {
    if (badField != nullptr) *badField = "api_version";
    return SettingsParseResult::Unsupported;
  }
  out.apiVersion = static_cast<int>(apiVersion);

  // batch_id accepts a JSON string or an integral number.
  {
    char batch[24];
    if (!jsonFlatGetStringOrIntegral(json, "batch_id", batch, sizeof(batch))) {
      JsonFlatValue probe;
      if (badField != nullptr) *badField = "batch_id";
      return jsonFlatFind(json, "batch_id", probe)
                 ? SettingsParseResult::Malformed
                 : SettingsParseResult::Incomplete;
    }
    if (!settingsBatchIdValid(batch)) {
      if (badField != nullptr) *badField = "batch_id";
      return SettingsParseResult::OutOfRange;
    }
    strncpy(out.batchId, batch, sizeof(out.batchId) - 1);
  }

  // profile_code_valid decides whether the rest of the profile fields matter.
  bool profileValid = false;
  {
    if (!jsonFlatGetBool(json, "profile_code_valid", profileValid)) {
      JsonFlatValue probe;
      if (badField != nullptr) *badField = "profile_code_valid";
      return jsonFlatFind(json, "profile_code_valid", probe)
                 ? SettingsParseResult::Malformed
                 : SettingsParseResult::Incomplete;
    }
  }
  out.profileCodeValid = profileValid;
  if (!profileValid) {
    // Still carry a poll interval so the caller can schedule the next check.
    long poll = kPollAfterDefaultS;
    if (jsonFlatGetLong(json, "poll_after_seconds", poll)) {
      out.pollAfterSeconds = settingsNextPollSeconds(static_cast<int>(poll));
    }
    return SettingsParseResult::NoProfile;
  }

  {
    if (!jsonFlatGetString(json, "profile_code", out.profileCode,
                           sizeof(out.profileCode))) {
      JsonFlatValue probe;
      if (badField != nullptr) *badField = "profile_code";
      return jsonFlatFind(json, "profile_code", probe)
                 ? SettingsParseResult::Malformed
                 : SettingsParseResult::Incomplete;
    }
    settingsUppercaseAscii(out.profileCode);
    if (!settingsProfileNameValid(out.profileCode)) {
      if (badField != nullptr) *badField = "profile_code";
      return SettingsParseResult::OutOfRange;
    }
  }

  {
    char startDate[16];
    if (!jsonFlatGetString(json, "start_date", startDate, sizeof(startDate))) {
      JsonFlatValue probe;
      if (badField != nullptr) *badField = "start_date";
      return jsonFlatFind(json, "start_date", probe)
                 ? SettingsParseResult::Malformed
                 : SettingsParseResult::Incomplete;
    }
    if (!parseIsoDate(startDate, out.startYear, out.startMonth, out.startDay)) {
      if (badField != nullptr) *badField = "start_date";
      return SettingsParseResult::OutOfRange;
    }
  }

  {
    double temperature = 0.0;
    if (!jsonFlatGetDouble(json, "target_temperature", temperature)) {
      JsonFlatValue probe;
      if (badField != nullptr) *badField = "target_temperature";
      return jsonFlatFind(json, "target_temperature", probe)
                 ? SettingsParseResult::Malformed
                 : SettingsParseResult::Incomplete;
    }
    if (!isfinite(temperature) || temperature < kTargetTempMinC ||
        temperature > kTargetTempMaxC) {
      if (badField != nullptr) *badField = "target_temperature";
      return SettingsParseResult::OutOfRange;
    }
    out.targetTemperatureC = static_cast<float>(temperature);
  }

  {
    double humidity = 0.0;
    if (!jsonFlatGetDouble(json, "target_humidity", humidity)) {
      JsonFlatValue probe;
      if (badField != nullptr) *badField = "target_humidity";
      return jsonFlatFind(json, "target_humidity", probe)
                 ? SettingsParseResult::Malformed
                 : SettingsParseResult::Incomplete;
    }
    if (!isfinite(humidity) || humidity < kTargetHumidityMinPct ||
        humidity > kTargetHumidityMaxPct) {
      if (badField != nullptr) *badField = "target_humidity";
      return SettingsParseResult::OutOfRange;
    }
    out.targetHumidityPercent = static_cast<float>(humidity);
  }

  {
    long days = 0;
    if (!jsonFlatGetLong(json, "incubation_days", days)) {
      JsonFlatValue probe;
      if (badField != nullptr) *badField = "incubation_days";
      return jsonFlatFind(json, "incubation_days", probe)
                 ? SettingsParseResult::Malformed
                 : SettingsParseResult::Incomplete;
    }
    if (days < kIncubationDaysMin || days > kIncubationDaysMax) {
      if (badField != nullptr) *badField = "incubation_days";
      return SettingsParseResult::OutOfRange;
    }
    out.incubationDays = static_cast<int>(days);
  }

  {
    long lockdown = 0;
    if (!jsonFlatGetLong(json, "lockdown_day", lockdown)) {
      JsonFlatValue probe;
      if (badField != nullptr) *badField = "lockdown_day";
      return jsonFlatFind(json, "lockdown_day", probe)
                 ? SettingsParseResult::Malformed
                 : SettingsParseResult::Incomplete;
    }
    if (lockdown < 1 || lockdown > out.incubationDays) {
      if (badField != nullptr) *badField = "lockdown_day";
      return SettingsParseResult::OutOfRange;
    }
    out.lockdownDay = static_cast<int>(lockdown);
  }

  // turning_interval_hours is part of the settings contract but has no CFG
  // field; parse it and keep it for status/forward compatibility.
  {
    JsonFlatValue value;
    if (jsonFlatFind(json, "turning_interval_hours", value)) {
      if (value.type != JsonFlatType::Number ||
          floor(value.number) != value.number) {
        if (badField != nullptr) *badField = "turning_interval_hours";
        return SettingsParseResult::Malformed;
      }
      const int hours = static_cast<int>(value.number);
      if (hours < kTurningHoursMin || hours > kTurningHoursMax) {
        if (badField != nullptr) *badField = "turning_interval_hours";
        return SettingsParseResult::OutOfRange;
      }
      out.turningIntervalHours = hours;
    }
  }

  {
    long poll = kPollAfterDefaultS;
    if (jsonFlatGetLong(json, "poll_after_seconds", poll)) {
      out.pollAfterSeconds = settingsNextPollSeconds(static_cast<int>(poll));
    } else {
      JsonFlatValue probe;
      if (jsonFlatFind(json, "poll_after_seconds", probe) &&
          probe.type != JsonFlatType::Number) {
        if (badField != nullptr) *badField = "poll_after_seconds";
        return SettingsParseResult::Malformed;
      }
      out.pollAfterSeconds = kPollAfterDefaultS;
    }
  }

  settingsCopyOptionalString(json, "settings_source", out.settingsSource,
                             sizeof(out.settingsSource));
  settingsCopyOptionalString(json, "settings_updated_at", out.settingsUpdatedAt,
                             sizeof(out.settingsUpdatedAt));
  settingsCopyOptionalString(json, "server_time", out.serverTime,
                             sizeof(out.serverTime));
  settingsCopyOptionalString(json, "egg_type", out.eggType,
                             sizeof(out.eggType));
  settingsCopyOptionalString(json, "batch_status", out.batchStatus,
                             sizeof(out.batchStatus));

  // settings_version is the required dedupe key. It may be a string or an
  // integer. Requiring it keeps a server_time-only change from rewriting NVS.
  {
    JsonFlatValue value;
    if (!jsonFlatFind(json, "settings_version", value)) {
      if (badField != nullptr) *badField = "settings_version";
      return SettingsParseResult::Incomplete;
    }
    if (value.type == JsonFlatType::String) {
      if (value.length >= sizeof(out.settingsVersion) ||
          !jsonFlatGetString(json, "settings_version", out.settingsVersion,
                             sizeof(out.settingsVersion))) {
        if (badField != nullptr) *badField = "settings_version";
        return SettingsParseResult::Malformed;
      }
    } else if (value.type == JsonFlatType::Number && isfinite(value.number) &&
               floor(value.number) == value.number) {
      snprintf(out.settingsVersion, sizeof(out.settingsVersion), "%lld",
               static_cast<long long>(value.number));
    } else {
      if (badField != nullptr) *badField = "settings_version";
      return SettingsParseResult::Malformed;
    }
  }

  out.valid = true;
  return SettingsParseResult::Ok;
}

// Derive the Uno CFG values and reject the object if the derived values fall
// outside the Uno's own envelope. This guarantees the ESP32 never asks the Uno
// to reject settings for a range reason.
inline bool settingsBuildCfg(const DeviceSettings &settings, CfgPayload &out,
                             const char **badField = nullptr) {
  if (badField != nullptr) *badField = nullptr;
  if (!settings.valid || !settings.profileCodeValid) return false;
  if (!settingsProfileNameValid(settings.profileCode)) return false;
  if (!settingsBatchIdValid(settings.batchId)) return false;
  if (settings.incubationDays < kIncubationDaysMin ||
      settings.incubationDays > kIncubationDaysMax) {
    return false;
  }
  if (settings.lockdownDay < 1 ||
      settings.lockdownDay > settings.incubationDays) {
    return false;
  }

  const int tempCenter = settingsRoundTenths(settings.targetTemperatureC);
  const int tOn = tempCenter - kTempHysteresisX10;
  const int tOff = tempCenter + kTempHysteresisX10;
  if (tOn < kCfgTempMinX10 || tOff > kCfgTempMaxX10 || tOff < tOn + 1) {
    if (badField != nullptr) *badField = "target_temperature";
    return false;
  }

  const int humidityCenter = settingsRoundTenths(settings.targetHumidityPercent);
  int hLo = settingsClampInt(humidityCenter - kHumidityHalfBandX10,
                             kCfgHumidityMinX10, kCfgHumidityMaxX10);
  int hHi = settingsClampInt(humidityCenter + kHumidityHalfBandX10,
                             kCfgHumidityMinX10, kCfgHumidityMaxX10);
  if (hLo >= hHi) hLo = settingsClampInt(hHi - 10, kCfgHumidityMinX10, 990);
  if (hLo >= hHi) {
    if (badField != nullptr) *badField = "target_humidity";
    return false;
  }

  const int lockCenter = settingsClampInt(
      humidityCenter + kLockdownHumidityOffsetX10, kCfgHumidityMinX10,
      kCfgHumidityMaxX10);
  int lkLo = settingsClampInt(lockCenter - kHumidityHalfBandX10,
                              kCfgHumidityMinX10, kCfgHumidityMaxX10);
  int lkHi = settingsClampInt(lockCenter + kHumidityHalfBandX10,
                              kCfgHumidityMinX10, kCfgHumidityMaxX10);
  if (lkLo >= lkHi) lkLo = settingsClampInt(lkHi - 10, kCfgHumidityMinX10, 990);
  if (lkLo >= lkHi) {
    if (badField != nullptr) *badField = "target_humidity";
    return false;
  }

  CfgPayload payload;
  strncpy(payload.name, settings.profileCode, sizeof(payload.name) - 1);
  payload.name[sizeof(payload.name) - 1] = '\0';
  payload.totalDays = static_cast<uint8_t>(settings.incubationDays);
  payload.lockdownDay = static_cast<uint8_t>(settings.lockdownDay);
  payload.tOnX10 = static_cast<uint16_t>(tOn);
  payload.tOffX10 = static_cast<uint16_t>(tOff);
  payload.hLoX10 = static_cast<uint16_t>(hLo);
  payload.hHiX10 = static_cast<uint16_t>(hHi);
  payload.lkLoX10 = static_cast<uint16_t>(lkLo);
  payload.lkHiX10 = static_cast<uint16_t>(lkHi);
  out = payload;
  return true;
}

// CRC-16/CCITT-FALSE over the bytes between "CFG," and the comma before the
// CRC token. The CRC itself is decimal, so the Uno can parse it with the same
// strict integer parser as every other field.
inline bool settingsFormatCfg(const CfgPayload &payload, char *out,
                              size_t capacity) {
  if (out == nullptr || capacity == 0) return false;
  char body[112];
  const int bodyLength = snprintf(
      body, sizeof(body),
      "%s,%u,%u,%u,%u,%u,%u,%u,%u,%u", payload.name,
      static_cast<unsigned>(payload.seq), static_cast<unsigned>(payload.totalDays),
      static_cast<unsigned>(payload.lockdownDay),
      static_cast<unsigned>(payload.tOnX10),
      static_cast<unsigned>(payload.tOffX10),
      static_cast<unsigned>(payload.hLoX10),
      static_cast<unsigned>(payload.hHiX10),
      static_cast<unsigned>(payload.lkLoX10),
      static_cast<unsigned>(payload.lkHiX10));
  if (bodyLength <= 0 || static_cast<size_t>(bodyLength) >= sizeof(body)) {
    return false;
  }
  const uint16_t crc = crc16CcittFalse(
      reinterpret_cast<const uint8_t *>(body), static_cast<size_t>(bodyLength));
  const int written =
      snprintf(out, capacity, "CFG,%s,%u", body, static_cast<unsigned>(crc));
  return written > 0 && static_cast<size_t>(written) < capacity;
}

inline bool settingsFormatEgg(const DeviceSettings &settings, char *out,
                              size_t capacity) {
  if (out == nullptr || capacity == 0) return false;
  if (!settings.valid || !settings.profileCodeValid) return false;
  if (!settingsProfileNameValid(settings.profileCode)) return false;
  const int written =
      snprintf(out, capacity, "EGG,%s,%d,%d,%d", settings.profileCode,
               settings.startYear, settings.startMonth, settings.startDay);
  return written > 0 && static_cast<size_t>(written) < capacity;
}

// Signature used by the UART link to decide whether a new CFG sequence is
// needed. Excludes seq/crc; includes every field the Uno acts on.
inline uint32_t settingsCfgSignature(const CfgPayload &payload) {
  char body[112];
  const int length = snprintf(
      body, sizeof(body),
      "%s,%u,%u,%u,%u,%u,%u,%u,%u", payload.name,
      static_cast<unsigned>(payload.totalDays),
      static_cast<unsigned>(payload.lockdownDay),
      static_cast<unsigned>(payload.tOnX10),
      static_cast<unsigned>(payload.tOffX10),
      static_cast<unsigned>(payload.hLoX10),
      static_cast<unsigned>(payload.hHiX10),
      static_cast<unsigned>(payload.lkLoX10),
      static_cast<unsigned>(payload.lkHiX10));
  if (length <= 0) return 0;
  uint32_t hash = 2166136261UL;
  for (int i = 0; i < length; i++) {
    hash ^= static_cast<uint8_t>(body[i]);
    hash *= 16777619UL;
  }
  return hash;
}

}  // namespace smarthatch
