// Self-hosted WiFi + identity setup portal.
//
// Trust model:
//   * first boot / missing credentials: AP+STA captive portal starts;
//   * a long press on GPIO0 or the USB command PORTAL reopens it without
//     erasing a working configuration;
//   * the entered WiFi is joined and the entered device credential is checked
//     against /functions/v1/device-settings before anything is written to NVS.
//     A failed join or a 401/403/409/5xx leaves the old NVS values untouched;
//   * the device key is never printed, never rendered back into the page, and
//     never used as a compile-time fallback.
#include "app.h"

#include <DNSServer.h>
#include <HTTPClient.h>
#include <Preferences.h>
#include <WebServer.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <esp_mac.h>
#include <esp_wifi.h>

#include <new>
#include <string.h>

static Preferences s_prefs;
static bool s_prefsOpen = false;
static String s_wifiSsid;
static String s_wifiPass;
static String s_deviceId;
static String s_deviceKey;
static String s_baseUrl;
static String s_anonKey;
static String s_batchId;
static bool s_provisioned = false;

static volatile bool s_portalRequested = false;
static bool s_portalActive = false;
static WebServer s_server(80);
static DNSServer s_dns;
static bool s_routesRegistered = false;
static String s_apName;
static uint32_t s_bootMs = 0;
static uint32_t s_portalStartedMs = 0;
static uint32_t s_lastPortalActivityMs = 0;
static uint32_t s_lastPortalStartAttemptMs = 0;
static bool s_fallbackPortalStarted = false;
static uint32_t s_lastWifiAttemptMs = 0;
static uint8_t s_wifiFailures = 0;
static bool s_everConnected = false;
static bool s_wifiWasConnected = false;
static bool s_wifiStarted = false;
// Only a unit that was provisioned at boot gets the manual-portal idle
// timeout. A unit that still needs setup keeps its AP until it is set up.
static bool s_bootProvisioned = false;
static uint32_t s_lastApCheckMs = 0;
static uint32_t s_apStartCount = 0;
static bool s_wifiEventsRegistered = false;
// 1 = WiFi credentials only, 2 = WiFi + device identity. Set from the USB
// console task and applied by the network task, which owns s_prefs.
static volatile uint8_t s_resetRequest = 0;
static uint32_t s_restartAtMs = 0;
static char s_restartReason[40] = {0};
// A validated form is answered first and joined on a later service pass, so
// the 303/status page leaves the socket before the radio changes channel.
static bool s_savePending = false;
static bool s_saveSkipJoin = false;
static uint32_t s_savePendingAtMs = 0;
static uint32_t s_scanRequestAtMs = 0;
static uint32_t s_lastScanStartMs = 0;

struct ScannedNetwork {
  String ssid;
  int32_t rssi = 0;
  bool secure = false;
};

static constexpr int kMaxScannedNetworks = 20;
static ScannedNetwork s_networks[kMaxScannedNetworks];
static int s_networkCount = 0;
static int s_scanRawCount = 0;
static int s_scanLastError = 0;
static bool s_scanRetried = false;
static uint32_t s_scanStartedMs = 0;
static uint32_t s_scanRetryAtMs = 0;

enum class ScanState : uint8_t { Idle = 0, Running, RetryWait };
static ScanState s_scanState = ScanState::Idle;

// USB serial provisioning is parsed in loop() and applied by the network task,
// which owns NVS, HTTP and the radio. Fixed buffers keep the queue copyable.
struct SerialCommand {
  enum class Kind : uint8_t { Wifi = 1, Identity = 2, Status = 3 } kind = Kind::Wifi;
  char ssid[33] = {0};
  char pass[64] = {0};
  char deviceId[129] = {0};
  char deviceKey[513] = {0};
  char baseUrl[201] = {0};
  char anonKey[513] = {0};
  char batchId[20] = {0};
};

static QueueHandle_t s_serialQueue = nullptr;
enum class SerialState : uint8_t {
  Idle = 0,
  WaitingWifi,
  WaitingTime,
  Verifying,
};
static SerialState s_serialState = SerialState::Idle;
static String s_serialSsid;
static String s_serialPass;
static String s_serialDeviceId;
static String s_serialDeviceKey;
static String s_serialBaseUrl;
static String s_serialAnonKey;
static String s_serialBatchId;
static uint32_t s_serialStartedMs = 0;
static uint32_t s_serialJoinAttemptMs = 0;
// After a serial provisioning command, keep the setup AP down briefly so the
// STA join is not competing with portal clients.
static uint32_t s_serialQuietUntilMs = 0;

enum class JoinState : uint8_t {
  Idle = 0,
  Joining,
  WaitingTime,
  Verifying,
  Verified,
  Failed,
};

static JoinState s_joinState = JoinState::Idle;
static String s_pendingSsid;
static String s_pendingPass;
static String s_pendingDeviceId;
static String s_pendingDeviceKey;
static String s_pendingBaseUrl;
static String s_pendingAnonKey;
static String s_pendingBatchId;
static String s_joinFailure;
static String s_joinDetail;
static uint32_t s_joinStartedMs = 0;
static uint32_t s_joinConnectedMs = 0;
static uint32_t s_verifyStartedMs = 0;
static uint32_t s_verifiedMs = 0;

// ---------------------------------------------------------------------------
// Validation helpers
// ---------------------------------------------------------------------------

static String trimCopy(const String &value) {
  String result = value;
  result.trim();
  return result;
}

static bool containsControlChars(const String &value) {
  for (size_t i = 0; i < value.length(); i++) {
    const unsigned char c = static_cast<unsigned char>(value[i]);
    if (c < 0x20 || c == 0x7F) return true;
  }
  return false;
}

static bool deviceIdValid(const String &value) {
  if (value.length() < 1 || value.length() > kDeviceIdMaxLength) return false;
  for (size_t i = 0; i < value.length(); i++) {
    const char c = value[i];
    const bool ok = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
                    (c >= '0' && c <= '9') || c == '_' || c == '-';
    if (!ok) return false;
  }
  return true;
}

static bool secretValid(const String &value, int minLength, int maxLength) {
  if (value.length() < static_cast<size_t>(minLength) ||
      value.length() > static_cast<size_t>(maxLength)) {
    return false;
  }
  return !containsControlChars(value);
}

static bool baseUrlValid(String &value) {
  value.trim();
  while (value.endsWith("/")) value.remove(value.length() - 1);
  if (value.length() < 12 || value.length() > kBaseUrlMaxLength) return false;
  if (!value.startsWith("https://")) return false;
  if (value.indexOf(' ') >= 0 || value.indexOf('\t') >= 0) return false;
  if (value.indexOf('?') >= 0 || value.indexOf('#') >= 0) return false;
  const String host = value.substring(8);
  return host.length() > 0 && host.indexOf('/') != 0;
}

static bool batchIdValid(const String &value) {
  return smarthatch::settingsBatchIdValid(value.c_str());
}

static bool identityComplete() {
  return s_deviceId.length() >= 1 && s_deviceId.length() <= kDeviceIdMaxLength &&
         deviceIdValid(s_deviceId) &&
         s_deviceKey.length() >= kDeviceKeyMinLength &&
         s_deviceKey.length() <= kDeviceKeyMaxLength &&
         secretValid(s_deviceKey, kDeviceKeyMinLength, kDeviceKeyMaxLength) &&
         baseUrlValid(s_baseUrl) &&
         s_anonKey.length() >= kAnonKeyMinLength &&
         s_anonKey.length() <= kAnonKeyMaxLength &&
         secretValid(s_anonKey, kAnonKeyMinLength, kAnonKeyMaxLength) &&
         batchIdValid(s_batchId);
}

static void htmlEscapeInto(String &out, const String &value) {
  for (size_t i = 0; i < value.length(); i++) {
    const char c = value[i];
    switch (c) {
      case '&': out += F("&amp;"); break;
      case '<': out += F("&lt;"); break;
      case '>': out += F("&gt;"); break;
      case '"': out += F("&quot;"); break;
      case '\'': out += F("&#39;"); break;
      default: out += c; break;
    }
  }
}

static String htmlEscape(const String &value) {
  String out;
  out.reserve(value.length() + 16);
  htmlEscapeInto(out, value);
  return out;
}

static void jsonEscapeInto(String &out, const String &value) {
  for (size_t i = 0; i < value.length(); i++) {
    const unsigned char c = static_cast<unsigned char>(value[i]);
    switch (c) {
      case '"': out += F("\\\""); break;
      case '\\': out += F("\\\\"); break;
      case '\n': out += F("\\n"); break;
      case '\r': out += F("\\r"); break;
      case '\t': out += F("\\t"); break;
      default:
        if (c < 0x20) {
          char buffer[7];
          snprintf(buffer, sizeof(buffer), "\\u%04x", c);
          out += buffer;
        } else {
          out += static_cast<char>(c);
        }
        break;
    }
  }
}

static String jsonEscape(const String &value) {
  String out;
  out.reserve(value.length() + 16);
  jsonEscapeInto(out, value);
  return out;
}

static String macSuffix() {
  uint8_t mac[6] = {0};
  if (esp_read_mac(mac, ESP_MAC_WIFI_STA) != ESP_OK) {
    return String(F("0000"));
  }
  char buffer[5];
  snprintf(buffer, sizeof(buffer), "%02X%02X", mac[4], mac[5]);
  return String(buffer);
}

// ---------------------------------------------------------------------------
// NVS
// ---------------------------------------------------------------------------

static void loadProvisioning() {
  s_wifiSsid = s_prefs.getString(kNvsWifiSsid, "");
  s_wifiPass = s_prefs.getString(kNvsWifiPass, "");
  s_deviceId = s_prefs.getString(kNvsDeviceId, "");
  s_deviceKey = s_prefs.getString(kNvsDeviceKey, "");
  s_baseUrl = s_prefs.getString(kNvsBaseUrl, "");
  s_anonKey = s_prefs.getString(kNvsAnonKey, "");
  s_batchId = s_prefs.getString(kNvsBatchId, "");
  s_provisioned = s_prefs.getBool(kNvsProvisioned, false);
  s_wifiSsid.trim();
  s_baseUrl.trim();
  s_deviceId.trim();
  s_deviceKey.trim();
  s_anonKey.trim();
  s_batchId.trim();
}

static bool writeStringVerified(const char *key, const String &value) {
  const size_t written = s_prefs.putString(key, value);
  if (written == 0 && value.length() > 0) return false;
  if (!s_prefs.isKey(key)) return false;
  return s_prefs.getString(key, "\x01") == value;
}

static bool writeProvisionedFlag(bool value);

static bool saveProvisioning(const String &ssid, const String &pass,
                             const String &deviceId, const String &deviceKey,
                             const String &baseUrl, const String &anonKey,
                             const String &batchId) {
  if (!s_prefsOpen) return false;

  bool ok = true;
  ok = writeStringVerified(kNvsWifiSsid, ssid) && ok;
  ok = writeStringVerified(kNvsWifiPass, pass) && ok;
  ok = writeStringVerified(kNvsDeviceId, deviceId) && ok;
  ok = writeStringVerified(kNvsDeviceKey, deviceKey) && ok;
  ok = writeStringVerified(kNvsBaseUrl, baseUrl) && ok;
  ok = writeStringVerified(kNvsAnonKey, anonKey) && ok;
  ok = writeStringVerified(kNvsBatchId, batchId) && ok;
  if (ok) {
    ok = s_prefs.putBool(kNvsProvisioned, true);
  }
  if (!ok) {
    appLog("[PROV] NVS write verification failed; keeping the portal open\n");
    return false;
  }

  s_wifiSsid = ssid;
  s_wifiPass = pass;
  s_deviceId = deviceId;
  s_deviceKey = deviceKey;
  s_baseUrl = baseUrl;
  s_anonKey = anonKey;
  s_batchId = batchId;
  s_provisioned = true;
  appLog("[PROV] WiFi and device identity verified and saved to NVS\n");
  return true;
}

static bool saveWifiOnly(const String &ssid, const String &pass) {
  if (!s_prefsOpen) {
    appLog("[PROV] NVS not open; WiFi credentials not saved\n");
    return false;
  }
  bool ok = writeStringVerified(kNvsWifiSsid, ssid);
  ok = writeStringVerified(kNvsWifiPass, pass) && ok;
  if (!ok) {
    appLog("[PROV] NVS WiFi write verification failed\n");
    return false;
  }
  s_wifiSsid = ssid;
  s_wifiPass = pass;
  const bool complete = ssid.length() >= 1 && ssid.length() <= 32 &&
                        identityComplete();
  s_provisioned = complete;
  const bool flagOk = writeProvisionedFlag(complete);
  if (!flagOk) appLog("[PROV] provisioned flag write failed\n");
  return true;
}

static bool scanInProgress();

static bool clearNvsKeys(const char *const *keys, size_t count) {
  if (!s_prefsOpen) {
    appLog("[PROV] NVS not open; cannot clear keys\n");
    return false;
  }
  bool ok = true;
  for (size_t i = 0; i < count; i++) {
    if (!s_prefs.isKey(keys[i])) continue;
    if (!s_prefs.remove(keys[i]) || s_prefs.isKey(keys[i])) {
      appLog("[PROV] could not clear NVS key %s\n", keys[i]);
      ok = false;
    }
  }
  return ok;
}

static bool writeProvisionedFlag(bool value) {
  if (!s_prefsOpen) return false;
  if (!s_prefs.putBool(kNvsProvisioned, value)) return false;
  return s_prefs.getBool(kNvsProvisioned, !value) == value;
}

// Stop any in-flight setup work and drop the saved values from RAM. The NVS
// keys are cleared by the caller so a reset is all-or-nothing per surface.
static void resetRuntimeState() {
  s_wifiSsid = "";
  s_wifiPass = "";
  s_provisioned = false;
  s_bootProvisioned = false;
  s_joinState = JoinState::Idle;
  s_joinFailure = "";
  s_joinDetail = "";
  s_pendingSsid = "";
  s_pendingPass = "";
  s_pendingDeviceId = "";
  s_pendingDeviceKey = "";
  s_pendingBaseUrl = "";
  s_pendingAnonKey = "";
  s_pendingBatchId = "";
  s_savePending = false;
  s_scanRequestAtMs = 0;
  if (scanInProgress()) {
    esp_wifi_scan_stop();
    WiFi.scanDelete();
    s_scanState = ScanState::Idle;
  }
  WiFi.disconnect(false, false);
  WiFi.setAutoReconnect(false);
  appSetWifiConnected(false);
}

static void applyWifiReset(const char *origin) {
  appLog("[PROV] WiFi reset (%s): clearing WiFi credentials only; device identity kept\n",
         origin);
  static const char *keys[] = {kNvsWifiSsid, kNvsWifiPass};
  clearNvsKeys(keys, sizeof(keys) / sizeof(keys[0]));
  const bool flagOk = writeProvisionedFlag(false);
  resetRuntimeState();
  s_deviceId = s_prefsOpen ? s_prefs.getString(kNvsDeviceId, "") : s_deviceId;
  s_deviceKey = s_prefsOpen ? s_prefs.getString(kNvsDeviceKey, "") : s_deviceKey;
  s_baseUrl = s_prefsOpen ? s_prefs.getString(kNvsBaseUrl, "") : s_baseUrl;
  s_anonKey = s_prefsOpen ? s_prefs.getString(kNvsAnonKey, "") : s_anonKey;
  s_batchId = s_prefsOpen ? s_prefs.getString(kNvsBatchId, "") : s_batchId;
  appLog("[PROV] WiFi reset stored=%s; setup portal required\n",
         flagOk ? "yes" : "unverified");
}

static void applyFactoryReset(const char *origin) {
  appLog("[PROV] factory reset (%s): clearing WiFi and device identity\n", origin);
  static const char *keys[] = {
      kNvsWifiSsid,   kNvsWifiPass, kNvsDeviceId, kNvsDeviceKey,
      kNvsBaseUrl,    kNvsAnonKey,  kNvsBatchId,  kNvsSettingsJson,
  };
  clearNvsKeys(keys, sizeof(keys) / sizeof(keys[0]));
  const bool flagOk = writeProvisionedFlag(false);
  resetRuntimeState();
  s_deviceId = "";
  s_deviceKey = "";
  s_baseUrl = "";
  s_anonKey = "";
  s_batchId = "";
  smarthatch::DeviceSettings blank;
  settingsSet(blank);
  appLog("[PROV] factory reset stored=%s; device identity and settings cache cleared\n",
         flagOk ? "yes" : "unverified");
}

// ---------------------------------------------------------------------------
// Portal logging helpers
// ---------------------------------------------------------------------------

static void logHttpRequest(const char *method) {
  s_lastPortalActivityMs = millis();
  appLog("[HTTP] %s %s\n", method, s_server.uri().c_str());
}

static void sendLogged(int code, const char *contentType, const String &body) {
  appLog("[HTTP] %d %s %u bytes\n", code, contentType,
         static_cast<unsigned>(body.length()));
  s_server.sendHeader("Cache-Control", "no-store");
  s_server.send(code, contentType, body);
}

static void sendJsonLogged(const String &json, int code) {
  sendLogged(code, "application/json", json);
}

static void sendRedirectToPortal(int code) {
  const String target = String(F("http://")) + WiFi.softAPIP().toString() + "/";
  appLog("[HTTP] %d -> /\n", code);
  s_server.sendHeader("Location", target, true);
  s_server.sendHeader("Cache-Control", "no-store");
  s_server.send(code, "text/plain", "");
}


// ---------------------------------------------------------------------------
// Scan (non-blocking)
// ---------------------------------------------------------------------------

static bool scanInProgress() { return s_scanState == ScanState::Running; }

static void settleStationForScan() {
  if (WiFi.status() != WL_CONNECTED) {
    WiFi.setAutoReconnect(false);
    WiFi.disconnect(false, false);
  }
  WiFi.mode(WIFI_AP_STA);
}

static void collectScannedNetworks(int found) {
  s_networkCount = 0;
  const int limit = found > kMaxScannedNetworks * 2 ? kMaxScannedNetworks * 2 : found;
  for (int i = 0; i < limit; i++) {
    String ssid = WiFi.SSID(i);
    if (ssid.length() == 0 || ssid.length() > 32) continue;
    const int32_t rssi = WiFi.RSSI(i);
    const bool secure = WiFi.encryptionType(i) != WIFI_AUTH_OPEN;

    int existing = -1;
    for (int j = 0; j < s_networkCount; j++) {
      if (s_networks[j].ssid == ssid) {
        existing = j;
        break;
      }
    }
    if (existing >= 0) {
      if (rssi > s_networks[existing].rssi) {
        s_networks[existing].rssi = rssi;
        s_networks[existing].secure = secure;
      }
      continue;
    }
    if (s_networkCount >= kMaxScannedNetworks) continue;

    ScannedNetwork entry;
    entry.ssid = ssid;
    entry.rssi = rssi;
    entry.secure = secure;
    int pos = s_networkCount;
    while (pos > 0 && s_networks[pos - 1].rssi < entry.rssi) {
      s_networks[pos] = s_networks[pos - 1];
      pos--;
    }
    s_networks[pos] = entry;
    s_networkCount++;
  }
  WiFi.scanDelete();
  appLog("[PROV] scan done: %d raw, %d shown, clients=%u\n", found, s_networkCount,
         static_cast<unsigned>(WiFi.softAPgetStationNum()));
}

static void finishScanAttempt(int count, bool failed) {
  if (!failed && count > 0) {
    s_scanState = ScanState::Idle;
    return;
  }
  if (!s_scanRetried) {
    s_scanRetried = true;
    s_scanState = ScanState::RetryWait;
    s_scanRetryAtMs = millis() + kScanRetryMs;
    appLog("[PROV] scan failed (%d); retrying in %lu ms\n", count,
           static_cast<unsigned long>(kScanRetryMs));
    return;
  }
  s_scanState = ScanState::Idle;
}

static void startScan(bool userInitiated) {
  if (s_scanState == ScanState::Running) return;
  const uint32_t now = millis();
  if (userInitiated && s_lastScanStartMs != 0 &&
      (now - s_lastScanStartMs) < kScanMinIntervalMs) {
    appLog("[PROV] scan skipped (cooldown)\n");
    return;
  }
  s_lastScanStartMs = now;
  if (userInitiated) s_scanRetried = false;
  settleStationForScan();
  WiFi.scanDelete();
  s_scanLastError = 0;
  s_scanStartedMs = now;
  s_scanState = ScanState::Running;
  appLog("[PROV] scan start (async, %lu ms/channel, clients=%u)\n",
         static_cast<unsigned long>(kScanMaxMsPerChannel),
         static_cast<unsigned>(WiFi.softAPgetStationNum()));
  // Async scan: serviceScan() polls scanComplete() between DNS/HTTP passes, so
  // the setup page is never held for the whole scan.
  const int16_t result = WiFi.scanNetworks(true, true, false, kScanMaxMsPerChannel);
  if (result == WIFI_SCAN_RUNNING) return;
  if (result >= 0) {
    s_scanRawCount = result;
    collectScannedNetworks(result);
    finishScanAttempt(result, false);
    return;
  }
  s_scanLastError = result;
  appLog("[PROV] scan start failed (%d)\n", result);
  finishScanAttempt(0, true);
}

static void serviceScan() {
  if (s_scanState == ScanState::Running) {
    const int16_t count = WiFi.scanComplete();
    if (count == WIFI_SCAN_RUNNING) {
      if (millis() - s_scanStartedMs >= kScanTimeoutMs) {
        esp_wifi_scan_stop();
        WiFi.scanDelete();
        s_scanLastError = WIFI_SCAN_FAILED;
        finishScanAttempt(0, true);
      }
      return;
    }
    if (count >= 0) {
      s_scanRawCount = count;
      collectScannedNetworks(count);
      finishScanAttempt(count, false);
      return;
    }
    s_scanLastError = count;
    finishScanAttempt(0, true);
    return;
  }
  if (s_scanState == ScanState::RetryWait && millis() >= s_scanRetryAtMs) {
    s_scanState = ScanState::Idle;
    startScan(false);
  }
}

// ---------------------------------------------------------------------------
// Join + credential verification state machine
// ---------------------------------------------------------------------------

static const char *joinMessage(const String &detail) {
  if (detail == "no_ssid") {
    return "Network not found. Check the name (2.4 GHz only) and that the router is on.";
  }
  if (detail == "no_wifi") {
    return "No WiFi credentials are saved. Send WIFI,<ssid>,<password> first.";
  }
  if (detail == "wrong_password") {
    return "Wrong password, or the router refused the connection.";
  }
  if (detail == "connection_lost") {
    return "The connection dropped during setup. Move closer and try again.";
  }
  if (detail == "invalid_config") {
    return "The radio rejected these WiFi settings. Check the password and try again.";
  }
  if (detail == "no_time") {
    return "Connected, but the clock could not be synchronized. Check the network's "
           "NTP access and try again.";
  }
  if (detail == "invalid_credentials") {
    return "The device ID or device key was rejected. Check both values and try again.";
  }
  if (detail == "no_active_batch") {
    return "The credential was accepted, but no active batch is linked to this device. "
           "Link an active batch first; nothing was saved.";
  }
  if (detail == "clock_skew") {
    return "The server rejected the request time. The clock is not synchronized; try again.";
  }
  if (detail == "settings_missing") {
    return "The device-settings endpoint was not found. Check the Supabase URL and deployment.";
  }
  if (detail == "backend_unavailable") {
    return "The backend is unavailable, so the credential could not be verified. Nothing was saved; try again.";
  }
  if (detail == "bad_contract") {
    return "The server returned an unexpected settings contract. Nothing was saved.";
  }
  if (detail == "save_failed") {
    return "The credential was verified, but NVS could not save it. Try again.";
  }
  if (detail == "http_begin") {
    return "Could not open the HTTPS request. Check the Supabase URL.";
  }
  return "Could not verify the device credential. Check the values and try again.";
}

// A STA join can move the shared radio to the router's channel, which drops AP
// clients. After a failed join, put the AP back on its fixed channel.
static void restoreApChannel() {
  if (!s_portalActive) return;
  const uint8_t current = WiFi.channel();
  if (current == kPortalApChannel) return;
  const esp_err_t result = esp_wifi_set_channel(kPortalApChannel, WIFI_SECOND_CHAN_NONE);
  appLog("[AP] channel restored %u -> %d (%s)\n", static_cast<unsigned>(current),
         kPortalApChannel, result == ESP_OK ? "ok" : "failed");
}

static void failJoin(const String &detail) {
  s_joinDetail = detail;
  s_joinFailure = joinMessage(detail);
  s_joinState = JoinState::Failed;
  WiFi.disconnect(false, false);
  WiFi.setAutoReconnect(false);
  appSetWifiConnected(false);
  restoreApChannel();
  appLog("[PROV] setup failed (%s); NVS not changed\n", detail.c_str());
}

enum class CredentialResult : uint8_t {
  Ok = 0,
  NoTime,
  HttpBegin,
  BadContract,
  InvalidCredentials,
  NoActiveBatch,
  ClockSkew,
  Rejected,
  SettingsMissing,
  BackendUnavailable,
  HttpError,
};

static const char *credentialResultDetail(CredentialResult result) {
  switch (result) {
    case CredentialResult::Ok: return "";
    case CredentialResult::NoTime: return "no_time";
    case CredentialResult::HttpBegin: return "http_begin";
    case CredentialResult::BadContract: return "bad_contract";
    case CredentialResult::InvalidCredentials: return "invalid_credentials";
    case CredentialResult::NoActiveBatch: return "no_active_batch";
    case CredentialResult::ClockSkew: return "clock_skew";
    case CredentialResult::Rejected: return "rejected";
    case CredentialResult::SettingsMissing: return "settings_missing";
    case CredentialResult::BackendUnavailable: return "backend_unavailable";
    default: return "http_error";
  }
}

// Single fail-closed credential check shared by the portal and the USB serial
// path. The device key is used only as a request header and is never logged.
static CredentialResult checkDeviceCredential(const String &baseUrl,
                                              const String &anonKey,
                                              const String &deviceId,
                                              const String &deviceKey,
                                              String &bodyOut) {
  const String url = baseUrl + kSettingsPath;
  WiFiClientSecure client;
  client.setCACert(kRootCaPem);
  HTTPClient http;
  http.setConnectTimeout(kPortalHttpConnectTimeoutMs);
  http.setTimeout(kPortalHttpTimeoutMs);
  if (!http.begin(client, url)) {
    appLog("[PROV] credential check: http.begin failed\n");
    return CredentialResult::HttpBegin;
  }

  char nonce[33];
  char timestamp[32];
  if (!ingestMakeNonce(nonce, sizeof(nonce)) ||
      !ingestMakeRequestTimestamp(timestamp, sizeof(timestamp))) {
    http.end();
    appLog("[PROV] credential check: clock not ready\n");
    return CredentialResult::NoTime;
  }

  http.addHeader("Authorization", String("Bearer ") + anonKey);
  http.addHeader("X-Device-Id", deviceId);
  http.addHeader("X-Device-Key", deviceKey);
  http.addHeader("X-Request-Nonce", nonce);
  http.addHeader("X-Request-Timestamp", timestamp);
  http.addHeader("Content-Type", "application/json");
  http.addHeader("Accept", "application/json");
  http.addHeader("User-Agent", String("SmartHatch/") + kFirmwareVersion);

  // The TLS POST is synchronous. The setup AP is already on the router's
  // channel here (clients were re-associated), and the page retries /status.
  appLog("[PROV] credential check start (portal/console paused up to %lu ms)\n",
         static_cast<unsigned long>(kPortalHttpConnectTimeoutMs + kPortalHttpTimeoutMs));
  const int code = http.POST(kSettingsRequestBody);
  bodyOut = http.getString();
  http.end();

  appLog("[PROV] credential check HTTP %d\n", code);
  if (code == 200) {
    long apiVersion = 0;
    if (!jsonFlatGetLong(bodyOut.c_str(), "api_version", apiVersion) ||
        apiVersion != smarthatch::kSettingsApiVersion) {
      appLog("[PROV] credential check: unexpected api_version\n");
      return CredentialResult::BadContract;
    }
    return CredentialResult::Ok;
  }

  if (code == 401 || code == 403) return CredentialResult::InvalidCredentials;
  if (code == 409) return CredentialResult::NoActiveBatch;
  if (code == 400) {
    return bodyOut.indexOf("REPLAY_WINDOW") >= 0 ? CredentialResult::ClockSkew
                                                 : CredentialResult::Rejected;
  }
  if (code == 404) return CredentialResult::SettingsMissing;
  if (code == 0 || code == 408 || code == 429 || code >= 500) {
    return CredentialResult::BackendUnavailable;
  }
  return CredentialResult::HttpError;
}

static bool verifyCredentialAgainstServer(unsigned long now) {
  String body;
  const CredentialResult result = checkDeviceCredential(
      s_pendingBaseUrl, s_pendingAnonKey, s_pendingDeviceId,
      s_pendingDeviceKey, body);
  if (result != CredentialResult::Ok) {
    failJoin(credentialResultDetail(result));
    return false;
  }
  if (!saveProvisioning(s_pendingSsid, s_pendingPass, s_pendingDeviceId,
                        s_pendingDeviceKey, s_pendingBaseUrl, s_pendingAnonKey,
                        s_pendingBatchId)) {
    failJoin("save_failed");
    return false;
  }
  s_verifiedMs = now;
  s_joinState = JoinState::Verified;
  s_joinFailure = "";
  s_joinDetail = "";
  s_pendingPass = "";
  s_pendingDeviceKey = "";
  appLog("[PROV] device credential verified; restarting with saved settings\n");
  return true;
}

static void startJoin() {
  if (scanInProgress()) {
    esp_wifi_scan_stop();
    WiFi.scanDelete();
    s_scanState = ScanState::Idle;
  }
  WiFi.mode(WIFI_AP_STA);
  WiFi.setAutoReconnect(false);
  WiFi.disconnect(false, false);
  s_joinState = JoinState::Joining;
  s_joinStartedMs = millis();
  s_joinConnectedMs = 0;
  s_joinFailure = "";
  s_joinDetail = "";
  appLog("[PROV] testing WiFi \"%s\" before saving (AP clients may drop while "
         "the radio moves to the router's channel)\n", s_pendingSsid.c_str());
  const wl_status_t result = WiFi.begin(s_pendingSsid.c_str(), s_pendingPass.c_str());
  if (result == WL_CONNECT_FAILED) failJoin("invalid_config");
}

static void serviceJoin(unsigned long now) {
  if (s_joinState == JoinState::Joining) {
    const wl_status_t status = WiFi.status();
    if (status == WL_CONNECTED) {
      s_joinState = JoinState::WaitingTime;
      s_joinConnectedMs = now;
      s_verifyStartedMs = now;
      appSetWifiConnected(true);
      timeRequestSntp();
      appLog("[PROV] WiFi joined, IP %s; waiting for time before credential check\n",
             WiFi.localIP().toString().c_str());
      return;
    }
    const unsigned long elapsed = now - s_joinStartedMs;
    const bool answered = status == WL_NO_SSID_AVAIL ||
                          status == WL_CONNECT_FAILED ||
                          status == WL_CONNECTION_LOST;
    if (answered && elapsed >= kPortalJoinQuickFailMs) {
      failJoin(status == WL_NO_SSID_AVAIL ? "no_ssid"
               : status == WL_CONNECT_FAILED ? "wrong_password"
                                             : "connection_lost");
      return;
    }
    if (elapsed >= kPortalJoinTimeoutMs) {
      failJoin(status == WL_NO_SSID_AVAIL ? "no_ssid"
               : status == WL_CONNECT_FAILED ? "wrong_password"
                                             : "no_time");
    }
    return;
  }

  if (s_joinState == JoinState::WaitingTime) {
    if (timeHasPlausibleEpoch()) {
      s_joinState = JoinState::Verifying;
      verifyCredentialAgainstServer(now);
      return;
    }
    if (now - s_verifyStartedMs >= kPortalTimeWaitMs) {
      failJoin("no_time");
    }
    return;
  }
}

// ---------------------------------------------------------------------------
// Portal page
// ---------------------------------------------------------------------------

static String buildNetworkDatalist() {
  String out;
  for (int i = 0; i < s_networkCount; i++) {
    out += F("<option value=\"");
    out += htmlEscape(s_networks[i].ssid);
    out += F("\">");
    out += htmlEscape(s_networks[i].ssid);
    out += F(" (");
    out += String(s_networks[i].rssi);
    out += F(" dBm)");
    out += F("</option>");
  }
  return out;
}

static String buildFormPage(const String &error) {
  String currentSsid = s_pendingSsid.length() > 0 ? s_pendingSsid : s_wifiSsid;
  String currentDeviceId =
      s_pendingDeviceId.length() > 0 ? s_pendingDeviceId : s_deviceId;
  String currentBaseUrl =
      s_pendingBaseUrl.length() > 0 ? s_pendingBaseUrl : s_baseUrl;
  String currentAnonKey =
      s_pendingAnonKey.length() > 0 ? s_pendingAnonKey : s_anonKey;
  String currentBatchId =
      s_pendingBatchId.length() > 0 ? s_pendingBatchId : s_batchId;
  const bool keyStored = s_pendingDeviceKey.length() > 0 || s_deviceKey.length() > 0;

  String page;
  page.reserve(6500);
  page += F("<!doctype html><html><head><meta charset=\"utf-8\">"
            "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
            "<title>SmartHatch setup</title><style>"
            "body{font-family:system-ui,sans-serif;max-width:520px;margin:24px auto;"
            "padding:0 16px;color:#1f2933;background:#f7f9fb}"
            "h1{font-size:1.35rem;margin-bottom:4px}label{display:block;margin-top:12px;"
            "font-weight:600}input{width:100%;box-sizing:border-box;padding:9px;"
            "border:1px solid #9aa5b1;border-radius:6px;font-size:1rem}"
            "button{margin-top:16px;padding:10px 16px;border:0;border-radius:6px;"
            "background:#0b6bcb;color:#fff;font-size:1rem;cursor:pointer}"
            "button.secondary{background:#52606d;margin-left:8px}"
            ".err{background:#ffe3e3;border:1px solid #d64545;padding:10px;"
            "border-radius:6px;margin:12px 0}.hint{color:#52606d;font-size:.9rem}"
            "</style></head><body><h1>SmartHatch setup</h1>"
            "<p class=\"hint\">Join this access point, fill in the values, and press "
            "Save. The WiFi link and the device credential are both verified before "
            "anything is stored.</p>");

  if (error.length() > 0) {
    page += F("<div class=\"err\">");
    page += htmlEscape(error);
    page += F("</div>");
  }

  page += F("<form method=\"post\" action=\"/save\">");
  page += F("<label for=\"ssid\">WiFi network (2.4 GHz)</label>"
            "<input id=\"ssid\" name=\"ssid\" list=\"networks\" maxlength=\"32\" required value=\"");
  page += htmlEscape(currentSsid);
  page += F("\"><datalist id=\"networks\">");
  page += buildNetworkDatalist();
  page += F("</datalist><button type=\"button\" id=\"scanbtn\" class=\"secondary\" "
            "onclick=\"scan()\">Scan</button>");

  page += F("<label for=\"pass\">WiFi password</label>"
            "<input id=\"pass\" name=\"pass\" type=\"password\" maxlength=\"63\" "
            "autocomplete=\"new-password\"><span class=\"hint\">Leave blank for an open network.</span>");

  page += F("<label for=\"device_id\">Device ID</label>"
            "<input id=\"device_id\" name=\"device_id\" maxlength=\"128\" required value=\"");
  page += htmlEscape(currentDeviceId);
  page += F("\">");

  page += F("<label for=\"device_key\">Device key</label>"
            "<input id=\"device_key\" name=\"device_key\" type=\"password\" maxlength=\"512\" "
            "autocomplete=\"new-password\" placeholder=\"");
  page += keyStored ? F("stored - leave blank to keep") : F("required");
  page += F("\"><span class=\"hint\">The key is never displayed or logged.</span>");

  page += F("<label for=\"base_url\">Supabase URL</label>"
            "<input id=\"base_url\" name=\"base_url\" maxlength=\"200\" required value=\"");
  page += htmlEscape(currentBaseUrl);
  page += F("\"><span class=\"hint\">https:// only; no trailing slash.</span>");

  page += F("<label for=\"anon_key\">Supabase anon key</label>"
            "<input id=\"anon_key\" name=\"anon_key\" maxlength=\"512\" required value=\"");
  page += htmlEscape(currentAnonKey);
  page += F("\">");

  page += F("<label for=\"batch_id\">Batch ID</label>"
            "<input id=\"batch_id\" name=\"batch_id\" maxlength=\"19\" required value=\"");
  page += htmlEscape(currentBatchId);
  page += F("\"><span class=\"hint\">Informational; the server resolves the active link.</span>");

  page += F("<button type=\"submit\">Save and verify</button></form>"
            "<p class=\"hint\" style=\"margin-top:20px\">The access point may drop for "
            "a few seconds while the unit tests your WiFi. If this page stops "
            "responding, reconnect to the SmartHatch access point and reload "
            "<b>http://192.168.4.1/</b>.</p>"
            "<p class=\"hint\">Maintenance: <a href=\"/reset\">reset WiFi</a> &middot; "
            "<a href=\"/factory-reset\">factory reset</a></p>"
            "<script>async function scan(){const b=document.getElementById('scanbtn');"
            "b.disabled=true;b.textContent='Scanning...';try{await fetch('/scan',{method:'POST'});"
            "for(let i=0;i<25;i++){await new Promise(r=>setTimeout(r,1000));"
            "const r=await fetch('/scan',{cache:'no-store'});const j=await r.json();"
            "if(j.scanning)continue;const d=document.getElementById('networks');d.innerHTML='';"
            "for(const n of j.networks||[]){const o=document.createElement('option');"
            "o.value=n.ssid;o.textContent=n.ssid+' ('+n.rssi+' dBm)';d.appendChild(o);}"
            "break;}}catch(e){}b.disabled=false;b.textContent='Scan';}</script></body></html>");
  return page;
}

static String buildStatusPage() {
  String page;
  page.reserve(3200);
  page += F("<!doctype html><html><head><meta charset=\"utf-8\">"
            "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
            "<title>SmartHatch setup</title><style>"
            "body{font-family:system-ui,sans-serif;max-width:520px;margin:24px auto;"
            "padding:0 16px;color:#1f2933;background:#f7f9fb}h1{font-size:1.35rem}"
            ".box{background:#fff;border:1px solid #cbd2d9;border-radius:8px;padding:16px}"
            ".ok{color:#0b6b3a}.bad{color:#b42318}.hint{color:#52606d;font-size:.9rem}"
            "</style></head><body><h1>SmartHatch setup</h1><div class=\"box\">"
            "<p id=\"state\">Working...</p><p id=\"detail\" class=\"hint\"></p>"
            "<p id=\"net\" class=\"hint\"></p>"
            "<p class=\"hint\">Keep this page open. The unit restarts automatically "
            "after the credential is verified.</p>"
            "<p class=\"hint\"><a href=\"/\">Back to the setup form</a></p></div><script>"
            "let misses=0;async function tick(){try{const r=await fetch('/status',"
            "{cache:'no-store'});const j=await r.json();misses=0;"
            "const s=document.getElementById('state');const d=document.getElementById('detail');"
            "const n=document.getElementById('net');"
            "if(j.state==='failed'){location.href='/';return;}"
            "s.textContent=j.state==='verified'?'Verified - restarting...':"
            "j.state==='verifying'?'Checking device credential...':"
            "j.state==='waiting_time'?'WiFi joined - waiting for time...':"
            "j.state==='joining'?'Testing WiFi...':'Ready.';"
            "d.textContent='';n.textContent=j.ssid?('Network: '+j.ssid):'';}"
            "catch(e){misses++;if(misses>=3){document.getElementById('state').textContent="
            "'Reconnecting to the setup access point...';document.getElementById('detail')"
            ".textContent='The unit changes radio channel while it tests your WiFi. If the "
            "access point disappeared, reconnect to SmartHatch-XXXX; this page resumes.';}}}"
            "setInterval(tick,1000);tick();</script></body></html>");
  return page;
}

static String buildConfirmPage(bool factory) {
  String page;
  page.reserve(2200);
  page += F("<!doctype html><html><head><meta charset=\"utf-8\">"
            "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
            "<title>SmartHatch reset</title><style>"
            "body{font-family:system-ui,sans-serif;max-width:520px;margin:24px auto;"
            "padding:0 16px;color:#1f2933;background:#f7f9fb}h1{font-size:1.35rem}"
            ".box{background:#fff;border:1px solid #cbd2d9;border-radius:8px;padding:16px}"
            ".danger{background:#b42318}button{margin-top:16px;padding:10px 16px;border:0;"
            "border-radius:6px;background:#0b6bcb;color:#fff;font-size:1rem;cursor:pointer}"
            "button.danger{background:#b42318}a{color:#0b6bcb}.hint{color:#52606d;font-size:.9rem}"
            "</style></head><body><h1>");
  page += factory ? F("Factory reset") : F("Reset WiFi");
  page += F("</h1><div class=\"box\"><p>");
  if (factory) {
    page += F("This clears the WiFi credentials, the device ID, the device key, "
              "the Supabase URL/anon key, the batch ID and the cached device "
              "settings. The device identity cannot be restored without "
              "re-entering it in the setup form.");
  } else {
    page += F("This clears only the WiFi name and password. The device ID, "
              "device key and server settings are kept, so the form is "
              "pre-filled after the restart.");
  }
  page += F("</p><form method=\"post\" action=\"");
  page += factory ? F("/factory-reset") : F("/reset");
  page += F("\"><button class=\"danger\" type=\"submit\">");
  page += factory ? F("Erase and restart") : F("Clear WiFi and restart");
  page += F("</button></form><p class=\"hint\"><a href=\"/\">Cancel</a></p>"
            "</div></body></html>");
  return page;
}

static String buildResetDonePage(bool factory) {
  String page;
  page.reserve(1200);
  page += F("<!doctype html><html><head><meta charset=\"utf-8\">"
            "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
            "<title>SmartHatch reset</title></head><body style=\"font-family:system-ui,"
            "sans-serif;max-width:520px;margin:24px auto;padding:0 16px\">"
            "<h1>");
  page += factory ? F("Factory reset complete") : F("WiFi reset complete");
  page += F("</h1><p>The unit restarts into the setup portal. Reconnect to "
            "<b>SmartHatch-XXXX</b> and open <b>http://192.168.4.1/</b>.</p>"
            "</body></html>");
  return page;
}

static void sendJson(const String &json, int code) {
  sendJsonLogged(json, code);
}

static void sendFormError(const String &message) {
  s_joinFailure = message;
  appLog("[HTTP] 400 form error: %s\n", message.c_str());
  s_server.sendHeader("Cache-Control", "no-store");
  s_server.send(400, "text/html", buildFormPage(message));
}

static void handleRoot() {
  logHttpRequest("GET");
  if (s_joinState == JoinState::Joining || s_joinState == JoinState::WaitingTime ||
      s_joinState == JoinState::Verifying || s_joinState == JoinState::Verified) {
    sendLogged(200, "text/html", buildStatusPage());
    return;
  }
  const String error = s_joinState == JoinState::Failed ? s_joinFailure : String("");
  sendLogged(200, "text/html", buildFormPage(error));
}

static void handleSave() {
  logHttpRequest("POST");
  if (s_joinState == JoinState::Joining || s_joinState == JoinState::WaitingTime ||
      s_joinState == JoinState::Verifying || s_joinState == JoinState::Verified ||
      s_savePending) {
    sendRedirectToPortal(303);
    return;
  }

  String ssid = trimCopy(s_server.arg("ssid"));
  String pass = s_server.arg("pass");
  String deviceId = trimCopy(s_server.arg("device_id"));
  String deviceKey = trimCopy(s_server.arg("device_key"));
  String baseUrl = trimCopy(s_server.arg("base_url"));
  String anonKey = trimCopy(s_server.arg("anon_key"));
  String batchId = trimCopy(s_server.arg("batch_id"));

  // A blank password on a retry means "reuse the pending password from this
  // portal session, or the working stored password for the same SSID". The
  // password is never rendered back into the page.
  if (pass.length() == 0) {
    if (ssid == s_pendingSsid && s_pendingPass.length() > 0) {
      pass = s_pendingPass;
    } else if (ssid == s_wifiSsid && s_wifiPass.length() > 0) {
      pass = s_wifiPass;
    }
  }

  if (deviceId.length() == 0) {
    deviceId = s_pendingDeviceId.length() > 0 ? s_pendingDeviceId : s_deviceId;
  }
  if (deviceKey.length() == 0) {
    deviceKey = s_pendingDeviceKey.length() > 0 ? s_pendingDeviceKey : s_deviceKey;
  }
  if (baseUrl.length() == 0) {
    baseUrl = s_pendingBaseUrl.length() > 0 ? s_pendingBaseUrl : s_baseUrl;
  }
  if (anonKey.length() == 0) {
    anonKey = s_pendingAnonKey.length() > 0 ? s_pendingAnonKey : s_anonKey;
  }
  if (batchId.length() == 0) {
    batchId = s_pendingBatchId.length() > 0 ? s_pendingBatchId : s_batchId;
  }

  if (ssid.length() < 1 || ssid.length() > 32) {
    sendFormError("WiFi SSID must be 1-32 characters.");
    return;
  }
  if (pass.length() != 0 && (pass.length() < 8 || pass.length() > 63)) {
    sendFormError("WiFi password must be empty (open network) or 8-63 characters.");
    return;
  }
  if (!deviceIdValid(deviceId)) {
    sendFormError("Device ID must be 1-128 letters, digits, '_' or '-'.");
    return;
  }
  if (!secretValid(deviceKey, kDeviceKeyMinLength, kDeviceKeyMaxLength)) {
    sendFormError("Device key must be at least 32 characters.");
    return;
  }
  if (!baseUrlValid(baseUrl)) {
    sendFormError("Supabase URL must start with https:// and have no trailing slash.");
    return;
  }
  if (!secretValid(anonKey, kAnonKeyMinLength, kAnonKeyMaxLength)) {
    sendFormError("Supabase anon key looks invalid.");
    return;
  }
  if (!batchIdValid(batchId)) {
    sendFormError("Batch ID must be a decimal number without leading zeroes.");
    return;
  }

  s_pendingSsid = ssid;
  s_pendingPass = pass;
  s_pendingDeviceId = deviceId;
  s_pendingDeviceKey = deviceKey;
  s_pendingBaseUrl = baseUrl;
  s_pendingAnonKey = anonKey;
  s_pendingBatchId = batchId;
  s_joinFailure = "";
  s_joinDetail = "";

  // If the form only changes identity and the unit is already on the entered
  // network, the WiFi link is already proven; skip a disruptive re-join.
  s_saveSkipJoin =
      ssid == s_wifiSsid && pass.length() == 0 && WiFi.status() == WL_CONNECTED;

  // Answer with the polling page first; the join starts on a later service
  // pass so this response is not racing the radio channel change.
  s_savePending = true;
  s_savePendingAtMs = millis() + kPortalSaveDelayMs;
  sendLogged(200, "text/html", buildStatusPage());
}

static void handleStatus() {
  logHttpRequest("GET");
  String state = "idle";
  switch (s_joinState) {
    case JoinState::Joining: state = "joining"; break;
    case JoinState::WaitingTime: state = "waiting_time"; break;
    case JoinState::Verifying: state = "verifying"; break;
    case JoinState::Verified: state = "verified"; break;
    case JoinState::Failed: state = "failed"; break;
    default: state = "idle"; break;
  }

  String json;
  json.reserve(420);
  json += F("{\"state\":\"");
  json += state;
  json += F("\",\"ssid\":\"");
  jsonEscapeInto(json, s_pendingSsid);
  json += F("\",\"detail\":\"");
  jsonEscapeInto(json, s_joinDetail);
  json += F("\",\"message\":\"");
  jsonEscapeInto(json, s_joinFailure);
  json += F("\",\"scanning\":");
  json += scanInProgress() ? F("true") : F("false");
  json += F(",\"scanCount\":");
  json += String(s_networkCount);
  json += F(",\"scanError\":");
  json += String(s_scanLastError);
  if (s_joinState == JoinState::Verified) {
    json += F(",\"ip\":\"");
    jsonEscapeInto(json, WiFi.localIP().toString());
    json += F("\",\"rssi\":");
    json += String(WiFi.RSSI());
    const unsigned long elapsed = millis() - s_verifiedMs;
    const unsigned long remaining =
        elapsed >= kPortalSuccessRestartMs ? 0 : kPortalSuccessRestartMs - elapsed;
    json += F(",\"restartInMs\":");
    json += String(remaining);
  }
  json += F("}");
  sendJson(json, 200);
}

static void handleScanGet() {
  logHttpRequest("GET");
  String json;
  json.reserve(1200);
  json += F("{\"scanning\":");
  json += scanInProgress() ? F("true") : F("false");
  json += F(",\"count\":");
  json += String(s_networkCount);
  json += F(",\"rawCount\":");
  json += String(s_scanRawCount);
  json += F(",\"error\":");
  json += String(s_scanLastError);
  json += F(",\"networks\":[");
  for (int i = 0; i < s_networkCount; i++) {
    if (i > 0) json += ',';
    json += F("{\"ssid\":\"");
    jsonEscapeInto(json, s_networks[i].ssid);
    json += F("\",\"rssi\":");
    json += String(s_networks[i].rssi);
    json += F(",\"secure\":");
    json += s_networks[i].secure ? F("true") : F("false");
    json += F("}");
  }
  json += F("]}");
  sendJson(json, 200);
}

static void handleScanPost() {
  logHttpRequest("POST");
  if (s_joinState == JoinState::Joining || s_joinState == JoinState::WaitingTime ||
      s_joinState == JoinState::Verifying) {
    sendJson(F("{\"ok\":false,\"error\":\"busy\"}"), 409);
    return;
  }
  // Defer the start so this JSON response is sent before the radio scans.
  if (!scanInProgress()) s_scanRequestAtMs = millis() + 300;
  sendJson(F("{\"ok\":true,\"scanning\":true}"), 200);
}

static void handleProbe() {
  logHttpRequest("GET");
  sendRedirectToPortal(302);
}

static void handleResetPage() {
  logHttpRequest("GET");
  sendLogged(200, "text/html", buildConfirmPage(false));
}

static void handleFactoryResetPage() {
  logHttpRequest("GET");
  sendLogged(200, "text/html", buildConfirmPage(true));
}

static void handleResetPost() {
  logHttpRequest("POST");
  applyWifiReset("portal");
  s_portalRequested = true;
  s_restartAtMs = millis() + kPortalResetRestartMs;
  snprintf(s_restartReason, sizeof(s_restartReason), "WiFi reset");
  sendLogged(200, "text/html", buildResetDonePage(false));
}

static void handleFactoryResetPost() {
  logHttpRequest("POST");
  applyFactoryReset("portal");
  s_portalRequested = true;
  s_restartAtMs = millis() + kPortalResetRestartMs;
  snprintf(s_restartReason, sizeof(s_restartReason), "factory reset");
  sendLogged(200, "text/html", buildResetDonePage(true));
}

static void handleNotFound() {
  logHttpRequest("GET");
  sendRedirectToPortal(302);
}

// ---------------------------------------------------------------------------
// WiFi events (diagnostics only: no WiFi calls from this callback)
// ---------------------------------------------------------------------------

static void formatMac(const uint8_t *mac, char *out, size_t capacity) {
  snprintf(out, capacity, "%02X:%02X:%02X:%02X:%02X:%02X", mac[0], mac[1], mac[2],
           mac[3], mac[4], mac[5]);
}

static void onWifiEvent(arduino_event_t *event) {
  if (event == nullptr) return;
  switch (event->event_id) {
    case ARDUINO_EVENT_WIFI_AP_STACONNECTED: {
      char mac[18];
      const auto &info = event->event_info.wifi_ap_staconnected;
      formatMac(info.mac, mac, sizeof(mac));
      s_lastPortalActivityMs = millis();
      appLog("[AP] client connected %s aid=%u\n", mac,
             static_cast<unsigned>(info.aid));
      break;
    }
    case ARDUINO_EVENT_WIFI_AP_STADISCONNECTED: {
      char mac[18];
      const auto &info = event->event_info.wifi_ap_stadisconnected;
      formatMac(info.mac, mac, sizeof(mac));
      s_lastPortalActivityMs = millis();
      appLog("[AP] client disconnected %s aid=%u\n", mac,
             static_cast<unsigned>(info.aid));
      break;
    }
    case ARDUINO_EVENT_WIFI_AP_START:
      appLog("[AP] interface started\n");
      break;
    case ARDUINO_EVENT_WIFI_AP_STOP:
      appLog("[AP] interface stopped\n");
      break;
    case ARDUINO_EVENT_WIFI_STA_CONNECTED: {
      char ssid[33];
      const auto &info = event->event_info.wifi_sta_connected;
      const size_t length = info.ssid_len > 32 ? 32 : info.ssid_len;
      memcpy(ssid, info.ssid, length);
      ssid[length] = '\0';
      appLog("[STA] joined \"%s\" channel=%u auth=%d\n", ssid,
             static_cast<unsigned>(info.channel),
             static_cast<int>(info.authmode));
      break;
    }
    case ARDUINO_EVENT_WIFI_STA_DISCONNECTED:
      appLog("[STA] disconnected reason=%u\n",
             static_cast<unsigned>(event->event_info.wifi_sta_disconnected.reason));
      break;
    case ARDUINO_EVENT_WIFI_STA_GOT_IP: {
      const uint32_t addr = event->event_info.got_ip.ip_info.ip.addr;
      appLog("[STA] got IP %u.%u.%u.%u\n",
             static_cast<unsigned>(addr & 0xFF),
             static_cast<unsigned>((addr >> 8) & 0xFF),
             static_cast<unsigned>((addr >> 16) & 0xFF),
             static_cast<unsigned>((addr >> 24) & 0xFF));
      break;
    }
    case ARDUINO_EVENT_WIFI_STA_LOST_IP:
      appLog("[STA] lost IP\n");
      break;
    default:
      break;
  }
}

// ---------------------------------------------------------------------------
// Portal lifecycle
// ---------------------------------------------------------------------------

static bool startSetupAp(const char *reason) {
  WiFi.mode(WIFI_AP_STA);
  // Modem sleep must stay off: an AP that sleeps misses beacons and drops
  // clients. Full TX power is safe here because the unit is mains powered.
  WiFi.setSleep(false);
  esp_wifi_set_ps(WIFI_PS_NONE);

  if (!WiFi.softAP(s_apName.c_str(), nullptr, kPortalApChannel, 0,
                   kPortalApMaxClients)) {
    appLog("[AP] failed to start ssid=\"%s\" channel=%d (%s)\n", s_apName.c_str(),
           kPortalApChannel, reason);
    return false;
  }

  // TX power can only be set once an interface is started.
  if (!WiFi.setTxPower(WIFI_POWER_19_5dBm)) {
    appLog("[AP] could not set TX power; keeping the default\n");
  }

  // 20 MHz is more tolerant of AP/STA time-sharing than 40 MHz.
  const esp_err_t bandwidth = esp_wifi_set_bandwidth(WIFI_IF_AP, WIFI_BW_HT20);
  if (bandwidth != ESP_OK) {
    appLog("[AP] 20 MHz request failed (%d); keeping the default\n",
           static_cast<int>(bandwidth));
  }

  s_apStartCount++;
  appLog("[AP] started ssid=\"%s\" channel=%d ip=%s mac=%s maxClients=%d "
         "sleep=off (%s, start #%lu)\n",
         s_apName.c_str(), kPortalApChannel,
         WiFi.softAPIP().toString().c_str(), WiFi.softAPmacAddress().c_str(),
         kPortalApMaxClients, reason, static_cast<unsigned long>(s_apStartCount));
  return true;
}

static bool startPortal(const char *reason) {
  if (s_portalActive) return true;
  if (millis() - s_lastPortalStartAttemptMs < 30000UL &&
      s_lastPortalStartAttemptMs != 0) {
    return false;
  }
  s_lastPortalStartAttemptMs = millis();
  s_apName = String(F("SmartHatch-")) + macSuffix();

  WiFi.setAutoReconnect(false);
  if (WiFi.status() != WL_CONNECTED) {
    WiFi.disconnect(false, false);
  }
  if (!startSetupAp(reason)) {
    return false;
  }

  s_dns.setErrorReplyCode(DNSReplyCode::NoError);
  s_dns.start(53, "*", WiFi.softAPIP());
  if (!s_routesRegistered) {
    s_server.on("/", HTTP_GET, handleRoot);
    s_server.on("/save", HTTP_POST, handleSave);
    s_server.on("/status", HTTP_GET, handleStatus);
    s_server.on("/scan", HTTP_GET, handleScanGet);
    s_server.on("/scan", HTTP_POST, handleScanPost);
    // Captive-portal probes: a 302 to the portal makes the OS open this page
    // instead of showing a white "no internet" screen.
    static const char *const probePaths[] = {
        "/generate_204", "/gen_204",          "/hotspot-detect.html",
        "/connecttest.txt", "/ncsi.txt",      "/success.txt",
        "/redirect",
    };
    for (size_t i = 0; i < sizeof(probePaths) / sizeof(probePaths[0]); i++) {
      s_server.on(probePaths[i], HTTP_GET, handleProbe);
    }
    s_server.on("/reset", HTTP_GET, handleResetPage);
    s_server.on("/reset", HTTP_POST, handleResetPost);
    s_server.on("/factory-reset", HTTP_GET, handleFactoryResetPage);
    s_server.on("/factory-reset", HTTP_POST, handleFactoryResetPost);
    s_server.onNotFound(handleNotFound);
    s_routesRegistered = true;
  }
  s_server.begin();

  s_portalActive = true;
  appSetPortalActive(true);
  s_portalStartedMs = millis();
  s_lastPortalActivityMs = s_portalStartedMs;
  s_lastApCheckMs = s_portalStartedMs;
  s_joinState = JoinState::Idle;
  s_joinFailure = "";
  s_joinDetail = "";
  s_pendingSsid = "";
  s_pendingPass = "";
  s_pendingDeviceId = "";
  s_pendingDeviceKey = "";
  s_pendingBaseUrl = "";
  s_pendingAnonKey = "";
  s_pendingBatchId = "";
  s_savePending = false;
  s_scanRequestAtMs = 0;
  // Deliberately no automatic scan: a scan right after start competes with
  // the phone's DHCP/HTTP setup and can disconnect it. The Scan button starts
  // one on demand, after the response has been sent.

  appLog("[PROV] setup portal active (%s): join \"%s\" and open http://%s/ "
         "(idle timeout %s)\n",
         reason, s_apName.c_str(), WiFi.softAPIP().toString().c_str(),
         s_bootProvisioned ? "30 min" : "disabled");
  return true;
}

static void stopPortal(const char *reason) {
  if (!s_portalActive) return;
  if (scanInProgress()) {
    esp_wifi_scan_stop();
    WiFi.scanDelete();
    s_scanState = ScanState::Idle;
  }
  s_dns.stop();
  s_server.stop();
  WiFi.softAPdisconnect(true);
  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  s_portalActive = false;
  appSetPortalActive(false);
  s_joinState = JoinState::Idle;
  s_pendingPass = "";
  s_pendingDeviceKey = "";
  s_savePending = false;
  s_scanRequestAtMs = 0;
  s_lastWifiAttemptMs = millis();
  appLog("[PROV] setup portal stopped (%s)\n", reason);
}

// ---------------------------------------------------------------------------
// USB serial provisioning (primary bench path when the AP is unreliable)
// ---------------------------------------------------------------------------

static void clearSerialIdentityFields() {
  s_serialDeviceKey = "";
  s_serialAnonKey = "";
  s_serialPass = "";
}

static void provisionSerialStatusLine(char *out, size_t capacity);

static void failSerialProvisioning(const String &detail) {
  appLog("[CMD] PROV failed (%s): %s; device identity not saved\n", detail.c_str(),
         joinMessage(detail));
  s_serialState = SerialState::Idle;
  clearSerialIdentityFields();
  s_serialQuietUntilMs = 0;
  s_portalRequested = true;
  s_lastPortalStartAttemptMs = 0;
  WiFi.setAutoReconnect(true);
}

static void handleSerialWifi(const SerialCommand &command) {
  if (s_serialState != SerialState::Idle) {
    appLog("[CMD] WIFI ignored: serial provisioning is in progress\n");
    return;
  }
  String ssid(command.ssid);
  String pass(command.pass);
  if (pass.length() == 0 && ssid == s_wifiSsid && s_wifiPass.length() > 0) {
    pass = s_wifiPass;
  }
  if (!saveWifiOnly(ssid, pass)) {
    appLog("[CMD] WIFI failed: NVS write error\n");
    return;
  }
  appLog("[CMD] WiFi saved: ssid=\"%s\" password=%s\n", ssid.c_str(),
         pass.length() > 0 ? "hidden" : "empty");
  if (s_portalActive) stopPortal("serial WIFI");
  s_serialQuietUntilMs = millis() + kSerialProvisionQuietMs;
  s_wifiStarted = true;
  s_wifiFailures = 0;
  s_everConnected = false;
  WiFi.setAutoReconnect(false);
  WiFi.disconnect(false, false);
  WiFi.begin(ssid.c_str(), pass.c_str());
  s_lastWifiAttemptMs = millis();
  appLog("[CMD] joining \"%s\"; send PROV,... after it connects\n", ssid.c_str());
}

static void startSerialIdentity(const SerialCommand &command) {
  if (s_serialState != SerialState::Idle) {
    appLog("[CMD] PROV ignored: serial provisioning is already running\n");
    return;
  }
  s_serialSsid = s_wifiSsid;
  s_serialPass = s_wifiPass;
  s_serialDeviceId = command.deviceId;
  s_serialDeviceKey = command.deviceKey;
  s_serialBaseUrl = command.baseUrl;
  s_serialAnonKey = command.anonKey;
  s_serialBatchId = command.batchId;
  s_serialStartedMs = millis();
  s_serialJoinAttemptMs = 0;
  s_serialQuietUntilMs = millis() + kSerialProvisionQuietMs;
  if (s_portalActive) stopPortal("serial PROV");

  appLog("[CMD] PROV start device_id=%s batch=%s (device key hidden)\n",
         s_serialDeviceId.c_str(), s_serialBatchId.c_str());
  if (s_serialSsid.length() == 0) {
    failSerialProvisioning("no_wifi");
    return;
  }
  if (WiFi.status() == WL_CONNECTED) {
    appLog("[CMD] using the current WiFi link; waiting for time\n");
    timeRequestSntp();
    s_serialState = SerialState::WaitingTime;
    s_serialStartedMs = millis();
    return;
  }
  s_serialState = SerialState::WaitingWifi;
  WiFi.setAutoReconnect(false);
  WiFi.disconnect(false, false);
  WiFi.begin(s_serialSsid.c_str(), s_serialPass.c_str());
  s_serialJoinAttemptMs = millis();
}

static void verifySerialIdentity() {
  String body;
  const CredentialResult result = checkDeviceCredential(
      s_serialBaseUrl, s_serialAnonKey, s_serialDeviceId, s_serialDeviceKey,
      body);
  if (result != CredentialResult::Ok) {
    failSerialProvisioning(credentialResultDetail(result));
    return;
  }
  if (!saveProvisioning(s_serialSsid, s_serialPass, s_serialDeviceId,
                        s_serialDeviceKey, s_serialBaseUrl, s_serialAnonKey,
                        s_serialBatchId)) {
    failSerialProvisioning("save_failed");
    return;
  }
  s_serialState = SerialState::Idle;
  clearSerialIdentityFields();
  s_serialQuietUntilMs = 0;
  s_portalRequested = false;
  s_restartAtMs = millis() + kPortalResetRestartMs;
  snprintf(s_restartReason, sizeof(s_restartReason), "serial provisioning verified");
  appLog("[CMD] PROV verified device_id=%s batch=%s; restarting\n",
         s_deviceId.c_str(), s_batchId.c_str());
}

static void serviceSerialProvisioning(unsigned long now) {
  if (s_serialState == SerialState::Idle) return;

  if (s_serialState == SerialState::WaitingWifi) {
    if (WiFi.status() == WL_CONNECTED) {
      appLog("[CMD] WiFi joined, IP %s; waiting for time\n",
             WiFi.localIP().toString().c_str());
      timeRequestSntp();
      s_serialState = SerialState::WaitingTime;
      s_serialStartedMs = now;
      return;
    }
    if (s_serialSsid.length() == 0) {
      failSerialProvisioning("no_wifi");
      return;
    }
    const unsigned long elapsed = now - s_serialStartedMs;
    const wl_status_t status = WiFi.status();
    const bool answered = status == WL_NO_SSID_AVAIL ||
                          status == WL_CONNECT_FAILED ||
                          status == WL_CONNECTION_LOST;
    if (answered && elapsed >= kPortalJoinQuickFailMs) {
      failSerialProvisioning(status == WL_NO_SSID_AVAIL ? "no_ssid"
                            : status == WL_CONNECT_FAILED ? "wrong_password"
                                                          : "connection_lost");
      return;
    }
    if (elapsed >= kPortalJoinTimeoutMs) {
      failSerialProvisioning(status == WL_NO_SSID_AVAIL ? "no_ssid"
                            : status == WL_CONNECT_FAILED ? "wrong_password"
                                                          : "no_time");
      return;
    }
    if ((now - s_serialJoinAttemptMs) >= 5000) {
      s_serialJoinAttemptMs = now;
      WiFi.begin(s_serialSsid.c_str(), s_serialPass.c_str());
    }
    return;
  }

  if (s_serialState == SerialState::WaitingTime) {
    if (timeHasPlausibleEpoch()) {
      s_serialState = SerialState::Verifying;
      verifySerialIdentity();
      return;
    }
    if ((now - s_serialStartedMs) >= kPortalTimeWaitMs) {
      failSerialProvisioning("no_time");
    }
  }
}

static void processSerialCommands() {
  if (s_serialQueue == nullptr) return;
  SerialCommand command;
  while (xQueueReceive(s_serialQueue, &command, 0) == pdTRUE) {
    if (command.kind == SerialCommand::Kind::Wifi) {
      handleSerialWifi(command);
    } else if (command.kind == SerialCommand::Kind::Identity) {
      startSerialIdentity(command);
    } else {
      char statusLine[280];
      provisionSerialStatusLine(statusLine, sizeof(statusLine));
      appLog("[CMD] %s\n", statusLine);
    }
  }
}

static void serviceScheduledRestart(unsigned long now) {
  if (s_restartAtMs == 0) return;
  if (static_cast<int32_t>(now - s_restartAtMs) < 0) return;
  appLog("[PROV] restarting (%s)\n",
         s_restartReason[0] != '\0' ? s_restartReason : "requested");
  s_restartAtMs = 0;
  delay(100);
  ESP.restart();
}

// The AP can disappear after a channel change or a failed re-init. Re-create
// it instead of leaving an unprovisioned unit unreachable.
static void ensurePortalApAlive(unsigned long now) {
  if (now - s_lastApCheckMs < kPortalApHealthCheckMs) return;
  s_lastApCheckMs = now;
  if (!s_portalActive) return;
  if (s_joinState == JoinState::Joining || s_joinState == JoinState::WaitingTime ||
      s_joinState == JoinState::Verifying) {
    return;  // the join owns the radio; check again next pass
  }

  wifi_mode_t mode = WIFI_MODE_NULL;
  esp_wifi_get_mode(&mode);
  const bool apOn = (mode & WIFI_MODE_AP) != 0;
  const bool hasIp = WiFi.softAPIP() != IPAddress(0, 0, 0, 0);
  if (apOn && hasIp) return;

  appLog("[AP] watchdog: ap=%s ip=%s; restarting the setup AP\n",
         apOn ? "on" : "off", hasIp ? "set" : "none");
  s_dns.stop();
  s_server.stop();
  WiFi.softAPdisconnect(false);
  s_portalActive = false;
  appSetPortalActive(false);
  s_lastPortalStartAttemptMs = 0;
  if (!startPortal("AP watchdog")) {
    appLog("[AP] watchdog restart failed; retrying on the next check\n");
  }
}

static void servicePortal(unsigned long now) {
  // Service the portal sockets first: everything below this line may do
  // radio or network work that takes longer than a HTTP client will wait.
  s_dns.processNextRequest();
  s_server.handleClient();

  serviceScan();
  serviceJoin(now);

  if (s_scanRequestAtMs != 0 &&
      static_cast<int32_t>(now - s_scanRequestAtMs) >= 0) {
    s_scanRequestAtMs = 0;
    startScan(true);
  }

  if (s_savePending && static_cast<int32_t>(now - s_savePendingAtMs) >= 0) {
    s_savePending = false;
    s_lastPortalActivityMs = now;
    if (s_saveSkipJoin) {
      s_joinState = JoinState::WaitingTime;
      s_joinConnectedMs = now;
      s_verifyStartedMs = now;
      timeRequestSntp();
      appLog("[PROV] using the existing WiFi link; verifying the device credential\n");
    } else {
      startJoin();
    }
  }

  if (s_joinState == JoinState::Verified &&
      (now - s_verifiedMs) >= kPortalSuccessRestartMs) {
    appLog("[PROV] restarting with verified settings\n");
    delay(100);
    ESP.restart();
  }

  if (s_bootProvisioned && provisionIsComplete() &&
      s_joinState != JoinState::Joining && s_joinState != JoinState::WaitingTime &&
      s_joinState != JoinState::Verifying && s_joinState != JoinState::Verified &&
      (now - s_lastPortalActivityMs) >= kPortalIdleTimeoutMs) {
    stopPortal("idle timeout");
    return;
  }

  ensurePortalApAlive(now);
}

// ---------------------------------------------------------------------------
// Public API
// ---------------------------------------------------------------------------

void provisionBegin() {
  s_bootMs = millis();
  s_prefsOpen = s_prefs.begin(kPrefsNamespace, false);
  if (!s_prefsOpen) {
    appLog("[PROV] NVS open failed; portal will not be able to save\n");
  } else {
    loadProvisioning();
  }
  // Remember whether this unit started with a working setup. Only that case
  // gets the idle timeout; a unit that still needs setup keeps its AP.
  s_bootProvisioned = provisionIsComplete();

  if (s_serialQueue == nullptr) {
    s_serialQueue = xQueueCreate(2, sizeof(SerialCommand));
    if (s_serialQueue == nullptr) {
      appLog("[CMD] serial provisioning queue could not be created\n");
    }
  }

  if (!s_wifiEventsRegistered) {
    WiFi.onEvent(onWifiEvent);
    s_wifiEventsRegistered = true;
  }
  // Keep the STA credentials out of the WiFi driver's own NVS copy and remove
  // modem sleep before any interface starts.
  WiFi.persistent(false);
  WiFi.setSleep(false);

  if (!s_provisioned || !provisionIsComplete()) {
    appLog("[PROV] not provisioned; setup portal requested\n");
    s_portalRequested = true;
  } else {
    appLog("[PROV] provisioned device_id=%s batch=%s\n", s_deviceId.c_str(),
           s_batchId.c_str());
  }
  s_lastWifiAttemptMs = millis() - kWifiRetryBaseMs;
}

bool provisionIsComplete() {
  return s_provisioned && s_wifiSsid.length() >= 1 &&
         s_wifiSsid.length() <= 32 && identityComplete();
}

bool provisionPortalActive() { return s_portalActive; }
void provisionRequestPortal() { s_portalRequested = true; }
void provisionRequestWifiReset() {
  s_resetRequest = 1;
  appLog("[PROV] serial WiFi reset queued\n");
}
void provisionRequestFactoryReset() {
  s_resetRequest = 2;
  appLog("[PROV] serial factory reset queued\n");
}

static bool serialEnqueue(SerialCommand &command, String &error) {
  if (s_serialQueue == nullptr) {
    error = "serial provisioning queue is not ready";
    return false;
  }
  if (xQueueSend(s_serialQueue, &command, pdMS_TO_TICKS(100)) != pdTRUE) {
    error = "serial provisioning is busy; try again";
    return false;
  }
  return true;
}

bool provisionSerialWifi(const char *ssid, const char *password, String &error) {
  if (ssid == nullptr || password == nullptr) {
    error = "missing SSID or password argument";
    return false;
  }
  String value(ssid);
  value.trim();
  String pass(password);
  if (value.length() < 1 || value.length() > 32) {
    error = "SSID must be 1-32 characters";
    return false;
  }
  if (containsControlChars(value)) {
    error = "SSID contains control characters";
    return false;
  }
  if (pass.length() != 0 && (pass.length() < 8 || pass.length() > 63)) {
    error = "password must be empty (open network) or 8-63 characters";
    return false;
  }
  if (containsControlChars(pass)) {
    error = "password contains control characters";
    return false;
  }

  SerialCommand command;
  command.kind = SerialCommand::Kind::Wifi;
  strncpy(command.ssid, value.c_str(), sizeof(command.ssid) - 1);
  strncpy(command.pass, pass.c_str(), sizeof(command.pass) - 1);
  return serialEnqueue(command, error);
}

bool provisionSerialIdentity(const char *deviceId, const char *deviceKey,
                             const char *baseUrl, const char *anonKey,
                             const char *batchId, String &error) {
  if (deviceId == nullptr || deviceKey == nullptr || baseUrl == nullptr ||
      anonKey == nullptr || batchId == nullptr) {
    error = "PROV needs device_id,device_key,base_url,anon_key,batch_id";
    return false;
  }
  String id(deviceId);
  id.trim();
  String key(deviceKey);
  key.trim();
  String base(baseUrl);
  String anon(anonKey);
  anon.trim();
  String batch(batchId);
  batch.trim();

  if (!deviceIdValid(id)) {
    error = "device_id must be 1-128 letters, digits, '_' or '-'";
    return false;
  }
  if (!secretValid(key, kDeviceKeyMinLength, kDeviceKeyMaxLength)) {
    error = "device_key must be at least 32 characters";
    return false;
  }
  if (!baseUrlValid(base)) {
    error = "base_url must start with https:// and have no trailing slash";
    return false;
  }
  if (!secretValid(anon, kAnonKeyMinLength, kAnonKeyMaxLength)) {
    error = "anon_key looks invalid";
    return false;
  }
  if (!batchIdValid(batch)) {
    error = "batch_id must be a decimal number without leading zeroes";
    return false;
  }

  SerialCommand command;
  command.kind = SerialCommand::Kind::Identity;
  strncpy(command.deviceId, id.c_str(), sizeof(command.deviceId) - 1);
  strncpy(command.deviceKey, key.c_str(), sizeof(command.deviceKey) - 1);
  strncpy(command.baseUrl, base.c_str(), sizeof(command.baseUrl) - 1);
  strncpy(command.anonKey, anon.c_str(), sizeof(command.anonKey) - 1);
  strncpy(command.batchId, batch.c_str(), sizeof(command.batchId) - 1);
  return serialEnqueue(command, error);
}

static void provisionSerialStatusLine(char *out, size_t capacity) {
  if (out == nullptr || capacity == 0) return;
  snprintf(out, capacity,
           "wifi=%s ssid=%.32s identity=%s device_id=%.32s batch=%.20s "
           "provisioned=%s portal=%s",
           s_wifiSsid.length() > 0 ? "set" : "missing",
           s_wifiSsid.length() > 0 ? s_wifiSsid.c_str() : "(none)",
           identityComplete() ? "set" : "incomplete",
           s_deviceId.length() > 0 ? s_deviceId.c_str() : "(none)",
           s_batchId.length() > 0 ? s_batchId.c_str() : "(none)",
           provisionIsComplete() ? "yes" : "no", s_portalActive ? "on" : "off");
}

bool provisionRequestSerialStatus(String &error) {
  SerialCommand command;
  command.kind = SerialCommand::Kind::Status;
  return serialEnqueue(command, error);
}

bool provisionWifiConnected() { return WiFi.status() == WL_CONNECTED; }

const String &provisionDeviceId() { return s_deviceId; }
const String &provisionDeviceKey() { return s_deviceKey; }
const String &provisionBaseUrl() { return s_baseUrl; }
const String &provisionAnonKey() { return s_anonKey; }
const String &provisionBatchId() { return s_batchId; }

static uint32_t wifiRetryDelay() {
  uint32_t delayMs = kWifiRetryBaseMs;
  const uint8_t shifts = s_wifiFailures > 4 ? 4 : s_wifiFailures;
  for (uint8_t i = 0; i < shifts; i++) delayMs *= 2;
  if (delayMs > kWifiRetryMaxMs) delayMs = kWifiRetryMaxMs;
  return delayMs;
}

void provisionService(unsigned long now) {
  serviceScheduledRestart(now);

  processSerialCommands();
  serviceSerialProvisioning(now);
  if (s_serialState != SerialState::Idle) {
    // The serial state machine owns the radio until it succeeds or fails.
    return;
  }

  if (s_resetRequest != 0) {
    const uint8_t request = s_resetRequest;
    s_resetRequest = 0;
    if (request == 1) {
      applyWifiReset("serial RESET");
      snprintf(s_restartReason, sizeof(s_restartReason), "serial WiFi reset");
    } else {
      applyFactoryReset("serial FACTORY");
      snprintf(s_restartReason, sizeof(s_restartReason), "serial factory reset");
    }
    s_portalRequested = true;
    s_restartAtMs = millis() + kPortalResetRestartMs;
    return;
  }

  if (s_portalRequested && !s_portalActive) {
    s_portalRequested = false;
    startPortal("requested");
    return;
  }

  if (s_portalActive) {
    servicePortal(now);
    return;
  }

  if (!provisionIsComplete()) {
    const bool quiet = s_serialQuietUntilMs != 0 &&
                       static_cast<int32_t>(now - s_serialQuietUntilMs) < 0;
    if (!quiet) {
      startPortal("incomplete credentials");
    }
    return;
  }

  if (!s_wifiStarted) {
    WiFi.mode(WIFI_STA);
    WiFi.setAutoReconnect(true);
    WiFi.setSleep(false);
    s_wifiStarted = true;
  }

  const wl_status_t status = WiFi.status();
  if (status == WL_CONNECTED) {
    if (!s_everConnected) {
      s_everConnected = true;
      appLog("[WIFI] connected to \"%s\" IP %s RSSI %d\n", s_wifiSsid.c_str(),
             WiFi.localIP().toString().c_str(), WiFi.RSSI());
    }
    s_wifiFailures = 0;
    s_wifiWasConnected = true;
    appSetWifiConnected(true);
    return;
  }

  appSetWifiConnected(false);
  if (s_wifiWasConnected) {
    s_wifiWasConnected = false;
    appLog("[WIFI] connection lost; retrying\n");
    s_lastWifiAttemptMs = now;
  }

  if ((now - s_lastWifiAttemptMs) >= wifiRetryDelay()) {
    s_lastWifiAttemptMs = now;
    s_wifiFailures++;
    appLog("[WIFI] connecting (attempt %u)\n", s_wifiFailures);
    WiFi.begin(s_wifiSsid.c_str(), s_wifiPass.c_str());
    WiFi.setTxPower(WIFI_POWER_19_5dBm);
  }

  if (!s_everConnected && !s_fallbackPortalStarted && s_wifiFailures >= 5 &&
      (now - s_bootMs) >= kPortalFallbackAfterMs) {
    s_fallbackPortalStarted = true;
    s_portalRequested = true;
    appLog("[PROV] WiFi never connected; opening setup portal\n");
  }
}

void provisionStatusLine(char *out, size_t capacity) {
  if (out == nullptr || capacity == 0) return;
  snprintf(out, capacity,
           "provisioned=%s portal=%s clients=%u ch=%d wifi=%s id=%s batch=%s",
           provisionIsComplete() ? "yes" : "no", s_portalActive ? "on" : "off",
           static_cast<unsigned>(s_portalActive ? WiFi.softAPgetStationNum() : 0),
           WiFi.channel(), provisionWifiConnected() ? "up" : "down",
           s_deviceId.length() ? s_deviceId.c_str() : "(none)",
           s_batchId.length() ? s_batchId.c_str() : "(none)");
}
