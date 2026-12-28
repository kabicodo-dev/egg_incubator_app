// Device-settings poll and last-good cache.
//
// POST /functions/v1/device-settings every poll_after_seconds (default 60),
// with the same per-device headers as ingest. The response is a flat JSON
// object. The whole object is validated; one bad field keeps the last-good
// settings in force. Only a complete, validated object is cached in NVS and
// handed to the UART link.
#include "app.h"

#include <HTTPClient.h>
#include <Preferences.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <esp_random.h>
#include <string.h>

static Preferences s_prefs;
static bool s_prefsOpen = false;
static uint32_t s_nextPollMs = 0;
static uint8_t s_failures = 0;
static bool s_authBlocked = false;
static volatile bool s_forcePollRequested = false;
static String s_lastRaw;
// True only when the current last-good settings carry a validated start_date.
// EGG is suppressed otherwise so the Uno never turns from a guessed date.
static bool s_startDateValid = false;

static uint32_t settingsJitter() {
  // +/-20 %, so many devices do not poll in lockstep after an outage.
  const int32_t jitter = static_cast<int32_t>(esp_random() % 41) - 20;
  return static_cast<uint32_t>(jitter);
}

static uint32_t settingsBackoffMs() {
  uint32_t delayMs = kSettingsRetryBaseMs;
  const uint8_t shifts = s_failures > 6 ? 6 : s_failures;
  for (uint8_t i = 0; i < shifts; i++) delayMs *= 2;
  if (delayMs > kSettingsRetryMaxMs) delayMs = kSettingsRetryMaxMs;
  const int32_t jitter = static_cast<int32_t>(settingsJitter());
  delayMs = static_cast<uint32_t>(
      (static_cast<int64_t>(delayMs) * (100 + jitter)) / 100);
  if (delayMs < 1000) delayMs = 1000;
  return delayMs;
}

static bool settingsStoreRaw(const char *raw) {
  if (!s_prefsOpen || raw == nullptr) return false;
  if (s_lastRaw == raw) return true;
  const size_t written = s_prefs.putString(kNvsSettingsJson, raw);
  if (written == 0 && strlen(raw) > 0) {
    appLog("[SETTINGS] NVS cache write failed\n");
    return false;
  }
  if (s_prefs.getString(kNvsSettingsJson, "") != raw) {
    appLog("[SETTINGS] NVS cache verify failed\n");
    return false;
  }
  s_lastRaw = raw;
  appLog("[SETTINGS] last-good cache updated\n");
  return true;
}

void settingsBegin() {
  s_prefsOpen = s_prefs.begin(kPrefsNamespace, false);
  if (!s_prefsOpen) {
    appLog("[SETTINGS] NVS open failed; no cached settings\n");
    s_nextPollMs = millis() + 5000;
    return;
  }

  const String raw = s_prefs.getString(kNvsSettingsJson, "");
  if (raw.length() == 0) {
    appLog("[SETTINGS] no cached settings\n");
    s_nextPollMs = millis() + 5000;
    return;
  }

  const char *badField = nullptr;
  smarthatch::DeviceSettings parsed;
  const smarthatch::SettingsParseResult result =
      smarthatch::settingsParseJson(raw.c_str(), parsed, &badField);
  smarthatch::CfgPayload payload;
  if (result == smarthatch::SettingsParseResult::Ok &&
      smarthatch::settingsBuildCfg(parsed, payload, &badField)) {
    settingsSet(parsed);
    s_lastRaw = raw;
    s_startDateValid = true;
    appLog("[SETTINGS] restored cache: batch=%s profile=%s days=%d start=%04d-%02d-%02d\n",
           parsed.batchId, parsed.profileCode, parsed.incubationDays,
           parsed.startYear, parsed.startMonth, parsed.startDay);
  } else {
    appLog("[SETTINGS] cached settings rejected (%s %s); ignoring\n",
           smarthatch::settingsParseResultName(result),
           badField != nullptr ? badField : "");
  }
  s_nextPollMs = millis() + 5000;
}

// Track whether the latest response gave a usable start date. A response with
// no start_date (or an invalid one) must not send EGG: the Uno would keep
// turning from a guessed or stale date.
static void settingsNoteStartDate(const smarthatch::DeviceSettings &parsed,
                                  smarthatch::SettingsParseResult result,
                                  const char *badField) {
  if (result == smarthatch::SettingsParseResult::Ok) {
    if (!s_startDateValid) {
      appLog("[settings] start_date recovered: %04d-%02d-%02d; EGG resumed\n",
             parsed.startYear, parsed.startMonth, parsed.startDay);
    }
    s_startDateValid = true;
    return;
  }
  if (result == smarthatch::SettingsParseResult::NoProfile ||
      (badField != nullptr && strcmp(badField, "start_date") == 0)) {
    if (s_startDateValid) {
      appLog("[settings] start_date missing (%s %s); EGG suppressed\n",
             smarthatch::settingsParseResultName(result),
             badField != nullptr ? badField : "");
    }
    s_startDateValid = false;
  }
}

bool settingsStartDateValid() { return s_startDateValid; }

void settingsForcePoll() { s_forcePollRequested = true; }

static void settingsScheduleNext(uint32_t now, int seconds) {
  const int clamped = smarthatch::settingsNextPollSeconds(seconds);
  int64_t delayMs = static_cast<int64_t>(clamped) * 1000;
  // +/-10 % jitter so many devices do not poll in lockstep after an outage.
  const int32_t jitter = static_cast<int32_t>(esp_random() % 21) - 10;
  delayMs = (delayMs * (100 + jitter)) / 100;
  if (delayMs < 15000) delayMs = 15000;
  if (delayMs > 3600000) delayMs = 3600000;
  s_nextPollMs = now + static_cast<uint32_t>(delayMs);
}

void settingsService(unsigned long now) {
  if (s_forcePollRequested) {
    s_forcePollRequested = false;
    s_nextPollMs = 0;
  }
  if (s_authBlocked) return;
  if (!provisionIsComplete() || provisionPortalActive() ||
      !provisionWifiConnected()) {
    return;
  }
  if (!timeIsSynced()) return;  // the request timestamp must be trustworthy
  if (now < s_nextPollMs) return;

  const String url = provisionBaseUrl() + kSettingsPath;
  WiFiClientSecure client;
  client.setCACert(kRootCaPem);
  HTTPClient http;
  http.setConnectTimeout(kHttpConnectTimeoutMs);
  http.setTimeout(kHttpTimeoutMs);
  if (!http.begin(client, url)) {
    appLog("[SETTINGS] http.begin failed\n");
    s_failures++;
    s_nextPollMs = now + settingsBackoffMs();
    return;
  }

  if (!ingestAddDeviceHeaders(http)) {
    http.end();
    s_nextPollMs = now + 5000;
    return;
  }
  http.addHeader("User-Agent", String("SmartHatch/") + kFirmwareVersion);

  const int code = http.POST(kSettingsRequestBody);
  const String body = http.getString();
  http.end();

  if (code == 200) {
    const char *badField = nullptr;
    smarthatch::DeviceSettings parsed;
    const smarthatch::SettingsParseResult result =
        smarthatch::settingsParseJson(body.c_str(), parsed, &badField);
    if (result == smarthatch::SettingsParseResult::NoProfile) {
      appLog("[SETTINGS] server reports no valid profile; keeping last-good\n");
      settingsNoteStartDate(parsed, result, nullptr);
      s_failures = 0;
      settingsScheduleNext(now, 60);
      return;
    }
    if (result != smarthatch::SettingsParseResult::Ok) {
      appLog("[SETTINGS] response rejected (%s %s); keeping last-good\n",
             smarthatch::settingsParseResultName(result),
             badField != nullptr ? badField : "");
      settingsNoteStartDate(parsed, result, badField);
      s_failures++;
      settingsScheduleNext(now, 60);
      return;
    }

    smarthatch::CfgPayload payload;
    if (!smarthatch::settingsBuildCfg(parsed, payload, &badField)) {
      appLog("[SETTINGS] derived CFG rejected (%s); keeping last-good\n",
             badField != nullptr ? badField : "");
      s_failures++;
      settingsScheduleNext(now, 60);
      return;
    }

    smarthatch::DeviceSettings previous;
    const bool sameVersion =
        settingsGet(previous) && previous.valid &&
        parsed.settingsVersion[0] != '\0' &&
        previous.settingsVersion[0] != '\0' &&
        strcmp(parsed.settingsVersion, previous.settingsVersion) == 0;

    if (!sameVersion) {
      settingsSet(parsed);
      settingsStoreRaw(body.c_str());
      settingsNoteStartDate(parsed, result, badField);
      appLog("[SETTINGS] applied version=%s batch=%s profile=%s temp=%.1f "
             "hum=%.1f days=%d lock=%d start=%04d-%02d-%02d poll=%ds\n",
             parsed.settingsVersion[0] ? parsed.settingsVersion : "-",
             parsed.batchId, parsed.profileCode, parsed.targetTemperatureC,
             parsed.targetHumidityPercent, parsed.incubationDays,
             parsed.lockdownDay, parsed.startYear, parsed.startMonth,
             parsed.startDay, parsed.pollAfterSeconds);
    } else {
      settingsNoteStartDate(parsed, result, badField);
      appLog("[SETTINGS] version=%s unchanged; poll interval refreshed\n",
             parsed.settingsVersion);
    }
    s_failures = 0;
    settingsScheduleNext(now, parsed.pollAfterSeconds);
    return;
  }

  if (code == 401 || code == 403) {
    s_authBlocked = true;
    appSetAuthError(true);
    appLog("[SETTINGS] device credential rejected (HTTP %d); re-provision the unit\n",
           code);
    return;
  }
  if (code == 409) {
    appLog("[SETTINGS] no active batch linked (HTTP 409); keeping last-good\n");
    s_failures++;
    settingsScheduleNext(now, 300);
    return;
  }
  if (code == 400) {
    if (body.indexOf("REPLAY_WINDOW") >= 0) {
      appLog("[SETTINGS] replay window rejected; retrying after a time resync\n");
      s_failures++;
      settingsScheduleNext(now, 60);
    } else {
      appLog("[SETTINGS] request rejected (HTTP 400); keeping last-good\n");
      s_failures++;
      settingsScheduleNext(now, 300);
    }
    return;
  }
  if (code == 404) {
    appLog("[SETTINGS] device-settings endpoint not found; retrying later\n");
    s_failures++;
    settingsScheduleNext(now, 300);
    return;
  }
  if (code == 0 || code == 408 || code == 429 || code >= 500) {
    s_failures++;
    const uint32_t delayMs = settingsBackoffMs();
    s_nextPollMs = now + delayMs;
    appLog("[SETTINGS] transient HTTP %d; retry in %lu ms\n", code,
           static_cast<unsigned long>(delayMs));
    return;
  }

  appLog("[SETTINGS] unexpected HTTP %d; keeping last-good\n", code);
  s_failures++;
  settingsScheduleNext(now, 300);
}

void settingsStatusLine(char *out, size_t capacity) {
  if (out == nullptr || capacity == 0) return;
  smarthatch::DeviceSettings settings;
  if (!settingsGet(settings) || !settings.valid) {
    snprintf(out, capacity, "settings=invalid authBlocked=%s nextPollMs=%lu",
             s_authBlocked ? "yes" : "no",
             static_cast<unsigned long>(s_nextPollMs));
    return;
  }
  snprintf(out, capacity,
           "settings=valid version=%s batch=%s profile=%s temp=%.1f hum=%.1f "
           "days=%d lock=%d start=%04d-%02d-%02d egg=%s poll=%ds src=%s",
           settings.settingsVersion[0] ? settings.settingsVersion : "-",
           settings.batchId, settings.profileCode, settings.targetTemperatureC,
           settings.targetHumidityPercent, settings.incubationDays,
           settings.lockdownDay, settings.startYear, settings.startMonth,
           settings.startDay, s_startDateValid ? "on" : "suppressed",
           settings.pollAfterSeconds,
           settings.settingsSource[0] ? settings.settingsSource : "-");
}
