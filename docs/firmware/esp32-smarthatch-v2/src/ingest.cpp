// v2 sample ingest.
//
// One bounded RAM queue; the oldest unsent sample is dropped when it fills.
// sample_id is fixed at enqueue (boot id + counter), so retries of the same
// sample are idempotent. The queue itself is RAM-only: a reset loses pending
// samples, but the boot counter is persisted so a new boot can never reuse an
// old sample id. The Uno sends a fresh reading every 30 s, bounding the loss.
#include "app.h"

#include <HTTPClient.h>
#include <Preferences.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <esp_random.h>
#include <string.h>

struct PendingSample {
  bool used = false;
  char sampleId[48] = {0};
  char batchId[24] = {0};
  bool temperatureValid = false;
  bool humidityValid = false;
  float temperatureC = 0.0f;
  float humidityPercent = 0.0f;
  const char *temperatureStatus = "unavailable";
  const char *humidityStatus = "unavailable";
  bool hasMeasuredAt = false;
  char measuredAt[32] = {0};
  ClockStatus clockStatus = ClockStatus::Unknown;
  uint32_t createdMs = 0;
  uint32_t sequence = 0;
};

static PendingSample s_queue[kSampleQueueSize];
static uint32_t s_sampleCounter = 0;
static uint32_t s_sampleSequence = 0;
static volatile uint32_t s_sentOk = 0;
static volatile uint32_t s_sentFailed = 0;
static volatile uint32_t s_terminal = 0;
static volatile uint32_t s_queueDrops = 0;
static uint32_t s_failures = 0;
static uint32_t s_nextAttemptMs = 0;
static bool s_authBlocked = false;
static char s_bootId[24] = {0};
static bool s_haveReading = false;
static bool s_haveEnqueued = false;
static uint32_t s_lastEnqueueMs = 0;
static uint32_t s_lastValidReadingMs = 0;
static uint32_t s_lastReadingLineMs = 0;
static uint32_t s_lastFaultReportMs = 0;
static uint32_t s_nextStaleMs = 0;
static char s_lastCompletion[48] = {0};
static uint32_t s_lastCompletionMs = 0;

static uint32_t ingestBackoffMs() {
  uint32_t delayMs = kIngestRetryBaseMs;
  const uint8_t shifts = s_failures > 6 ? 6 : s_failures;
  for (uint8_t i = 0; i < shifts; i++) delayMs *= 2;
  if (delayMs > kIngestRetryMaxMs) delayMs = kIngestRetryMaxMs;
  const int32_t jitter = static_cast<int32_t>(esp_random() % 41) - 20;
  delayMs = static_cast<uint32_t>(
      (static_cast<int64_t>(delayMs) * (100 + jitter)) / 100);
  if (delayMs < 1000) delayMs = 1000;
  return delayMs;
}

static int queueCount() {
  int count = 0;
  for (int i = 0; i < kSampleQueueSize; i++) {
    if (s_queue[i].used) count++;
  }
  return count;
}

static PendingSample *oldestSample() {
  PendingSample *oldest = nullptr;
  for (int i = 0; i < kSampleQueueSize; i++) {
    if (!s_queue[i].used) continue;
    if (oldest == nullptr || s_queue[i].sequence < oldest->sequence) {
      oldest = &s_queue[i];
    }
  }
  return oldest;
}

static PendingSample *freeSlotOrOldest() {
  for (int i = 0; i < kSampleQueueSize; i++) {
    if (!s_queue[i].used) return &s_queue[i];
  }
  PendingSample *oldest = oldestSample();
  if (oldest != nullptr) {
    s_queueDrops++;
    appLog("[INGEST] queue full; dropping oldest %s\n", oldest->sampleId);
  }
  return oldest;
}

void ingestBegin() {
  uint32_t bootCount = 0;
  Preferences prefs;
  if (prefs.begin(kPrefsNamespace, false)) {
    bootCount = prefs.getUInt(kNvsBootCount, 0) + 1;
    if (!prefs.putUInt(kNvsBootCount, bootCount)) {
      appLog("[INGEST] boot counter write failed\n");
    }
    prefs.end();
  }
  snprintf(s_bootId, sizeof(s_bootId), "b%lu-%04x",
           static_cast<unsigned long>(bootCount),
           static_cast<unsigned>(esp_random() & 0xFFFF));
  s_nextStaleMs = millis() + kReadingStaleMs;
  appLog("[INGEST] boot id %s (sample queue is RAM-only)\n", s_bootId);
}

static void enqueueSample(bool temperatureValid, float temperatureC,
                          bool humidityValid, float humidityPercent,
                          const char *temperatureStatus,
                          const char *humidityStatus) {
  smarthatch::DeviceSettings settings;
  char batchId[24];
  batchId[0] = '\0';
  if (settingsGet(settings) && settings.valid &&
      smarthatch::settingsBatchIdValid(settings.batchId)) {
    strncpy(batchId, settings.batchId, sizeof(batchId) - 1);
    batchId[sizeof(batchId) - 1] = '\0';
  } else {
    const String &provisionedBatch = provisionBatchId();
    strncpy(batchId, provisionedBatch.c_str(), sizeof(batchId) - 1);
    batchId[sizeof(batchId) - 1] = '\0';
  }
  if (!smarthatch::settingsBatchIdValid(batchId)) {
    appLog("[INGEST] no valid batch id; sample not queued\n");
    return;
  }

  PendingSample *slot = freeSlotOrOldest();
  if (slot == nullptr) {
    appLog("[INGEST] queue unavailable; sample dropped\n");
    return;
  }

  memset(slot, 0, sizeof(*slot));
  slot->used = true;
  slot->batchId[0] = '\0';
  strncpy(slot->batchId, batchId, sizeof(slot->batchId) - 1);
  slot->temperatureValid = temperatureValid;
  slot->humidityValid = humidityValid;
  slot->temperatureC = temperatureC;
  slot->humidityPercent = humidityPercent;
  slot->temperatureStatus = temperatureStatus;
  slot->humidityStatus = humidityStatus;
  slot->clockStatus = timeClockStatus();
  slot->createdMs = millis();
  slot->sequence = ++s_sampleSequence;

  if (timeIsSynced()) {
    if (timeIso8601Now(slot->measuredAt, sizeof(slot->measuredAt), true)) {
      slot->hasMeasuredAt = true;
    }
  }

  s_sampleCounter++;
  if (s_sampleCounter == 0) s_sampleCounter = 1;
  snprintf(slot->sampleId, sizeof(slot->sampleId), "sh-%s-%lu", s_bootId,
           static_cast<unsigned long>(s_sampleCounter));

  appLog("[INGEST] queued %s temp=%s hum=%s clock=%s batch=%s\n",
         slot->sampleId, slot->temperatureStatus, slot->humidityStatus,
         clockStatusName(slot->clockStatus), slot->batchId);
}

void ingestOnUartEvent(const UartEvent &event) {
  if (event.type == UartEvent::Type::Completion) {
    snprintf(s_lastCompletion, sizeof(s_lastCompletion), "%s day %u",
             event.eggName, static_cast<unsigned>(event.day));
    s_lastCompletionMs = millis();
    appLog("[INGEST] completion event from Uno: %s. No v2 completion endpoint "
           "is configured; not acknowledged to avoid a false cloud claim.\n",
           s_lastCompletion);
    return;
  }

  const uint32_t now = millis();
  s_lastReadingLineMs = now;
  if (event.temperatureValid || event.humidityValid) {
    s_haveReading = true;
    s_lastValidReadingMs = now;
    s_nextStaleMs = now + kReadingStaleMs;
    // The Uno reports every 30 s for local control; the cloud sample is at
    // most one per 60 s (kIngestMinIntervalMs) so the queue can drain.
    if (!s_haveEnqueued || (now - s_lastEnqueueMs) >= kIngestMinIntervalMs) {
      s_haveEnqueued = true;
      s_lastEnqueueMs = now;
      enqueueSample(event.temperatureValid, event.temperatureC,
                    event.humidityValid, event.humidityPercent,
                    event.temperatureValid ? "valid" : "fault",
                    event.humidityValid ? "valid" : "fault");
    }
    return;
  }

  // A malformed or wholly invalid reading is a fault, not a reason to stay
  // silent. Rate-limit so a noisy line cannot flood the queue.
  if (now - s_lastFaultReportMs >= kFaultSampleMinIntervalMs) {
    s_lastFaultReportMs = now;
    enqueueSample(false, 0.0f, false, 0.0f, "fault", "fault");
  }
}

static String buildBody(const PendingSample &sample) {
  String body;
  body.reserve(360);
  body += F("{\"schema_version\":2,\"batch_id\":\"");
  body += sample.batchId;
  body += F("\",\"sample_id\":\"");
  body += sample.sampleId;
  body += F("\"");
  if (sample.temperatureValid) {
    body += F(",\"temperature_c\":");
    body += String(sample.temperatureC, 2);
  }
  if (sample.humidityValid) {
    body += F(",\"humidity_percent\":");
    body += String(sample.humidityPercent, 2);
  }
  body += F(",\"temperature_status\":\"");
  body += sample.temperatureStatus;
  body += F("\",\"humidity_status\":\"");
  body += sample.humidityStatus;
  body += F("\",\"measured_at\":");
  if (sample.hasMeasuredAt) {
    body += F("\"");
    body += sample.measuredAt;
    body += F("\"");
  } else {
    body += F("null");
  }
  body += F(",\"clock_status\":\"");
  body += clockStatusName(sample.clockStatus);
  body += F("\",\"firmware_version\":\"");
  body += kFirmwareVersion;
  body += F("\"}");
  return body;
}

bool ingestMakeNonce(char *out, size_t capacity) {
  if (out == nullptr || capacity < 33) return false;
  uint32_t parts[4];
  bool allZero = true;
  for (int i = 0; i < 4; i++) {
    parts[i] = esp_random();
    if (parts[i] != 0) allZero = false;
  }
  if (allZero) parts[0] = 1;
  snprintf(out, capacity, "%08lx%08lx%08lx%08lx",
           static_cast<unsigned long>(parts[0]),
           static_cast<unsigned long>(parts[1]),
           static_cast<unsigned long>(parts[2]),
           static_cast<unsigned long>(parts[3]));
  return true;
}

bool ingestMakeRequestTimestamp(char *out, size_t capacity) {
  return timeRequestTimestamp(out, capacity);
}

bool ingestAddDeviceHeaders(HTTPClient &http) {
  if (!provisionIsComplete()) return false;
  char nonce[33];
  char timestamp[32];
  if (!ingestMakeNonce(nonce, sizeof(nonce))) return false;
  if (!ingestMakeRequestTimestamp(timestamp, sizeof(timestamp))) return false;

  http.addHeader("Authorization", String("Bearer ") + provisionAnonKey());
  http.addHeader("X-Device-Id", provisionDeviceId());
  http.addHeader("X-Device-Key", provisionDeviceKey());
  http.addHeader("X-Request-Nonce", nonce);
  http.addHeader("X-Request-Timestamp", timestamp);
  http.addHeader("Content-Type", "application/json");
  http.addHeader("Accept", "application/json");
  return true;
}

void ingestService(unsigned long now) {
  if (s_authBlocked) return;

  // Staleness is independent of the network: a sensor that stops reporting
  // produces an explicit unavailable sample instead of a silent gap.
  if (!s_haveReading || (now - s_lastValidReadingMs) >= kReadingStaleMs) {
    if (now >= s_nextStaleMs) {
      enqueueSample(false, 0.0f, false, 0.0f, "unavailable", "unavailable");
      s_nextStaleMs = now + kReadingStaleReportMs;
    }
  }

  if (!provisionIsComplete() || provisionPortalActive() ||
      !provisionWifiConnected()) {
    return;
  }
  if (!timeIsSynced()) return;  // X-Request-Timestamp must be trustworthy
  if (now < s_nextAttemptMs) return;

  PendingSample *sample = oldestSample();
  if (sample == nullptr) return;

  // Never upload (and never retry) more than once per kIngestMinIntervalMs.
  uint32_t delayMs = kIngestMinIntervalMs;
  const String url = provisionBaseUrl() + kIngestPath;
  WiFiClientSecure client;
  client.setCACert(kRootCaPem);
  HTTPClient http;
  http.setConnectTimeout(kHttpConnectTimeoutMs);
  http.setTimeout(kHttpTimeoutMs);
  if (!http.begin(client, url)) {
    s_failures++;
    s_sentFailed++;
    delayMs = ingestBackoffMs();
    if (delayMs < kIngestMinIntervalMs) delayMs = kIngestMinIntervalMs;
    s_nextAttemptMs = now + delayMs;
    appLog("[ingest] http=-1 sample=%s outcome=begin_failed retry_ms=%lu\n",
           sample->sampleId, static_cast<unsigned long>(delayMs));
    return;
  }
  if (!ingestAddDeviceHeaders(http)) {
    http.end();
    s_sentFailed++;
    s_nextAttemptMs = now + kIngestMinIntervalMs;
    appLog("[ingest] http=-1 sample=%s outcome=headers_failed retry_ms=%lu\n",
           sample->sampleId, static_cast<unsigned long>(kIngestMinIntervalMs));
    return;
  }
  http.addHeader("User-Agent", String("SmartHatch/") + kFirmwareVersion);

  const String body = buildBody(*sample);
  const int code = http.POST(body);
  const String response = http.getString();
  const String retryAfter = http.header("Retry-After");
  http.end();

  // Never upload (and never retry) more than once per kIngestMinIntervalMs.
  delayMs = kIngestMinIntervalMs;
  if (code >= 200 && code < 300) {
    const bool alreadyStored = response.indexOf("\"already_stored\":true") >= 0;
    sample->used = false;
    s_sentOk++;
    s_failures = 0;
    delayMs = kIngestMinIntervalMs;
    appLog("[ingest] http=%d sample=%s outcome=accepted already_stored=%s "
           "retry_ms=%lu\n",
           code, sample->sampleId, alreadyStored ? "yes" : "no",
           static_cast<unsigned long>(delayMs));
    s_nextAttemptMs = now + delayMs;
    return;
  }

  if (code == 401 || code == 403) {
    // Permanent for this identity. Surface it instead of retrying forever.
    sample->used = false;
    s_terminal++;
    s_authBlocked = true;
    appSetAuthError(true);
    delayMs = kIngestRetryMaxMs;
    s_nextAttemptMs = now + delayMs;
    appLog("[ingest] http=%d sample=%s outcome=credential_rejected retry_ms=%lu "
           "(re-provision with PORTAL or a long GPIO0 press)\n",
           code, sample->sampleId, static_cast<unsigned long>(delayMs));
    return;
  }

  if (code == 400) {
    if (response.indexOf("REPLAY_WINDOW") >= 0) {
      s_failures++;
      s_sentFailed++;
      s_nextAttemptMs = now + delayMs;
      appLog("[ingest] http=%d sample=%s outcome=replay_window retry_ms=%lu\n",
             code, sample->sampleId, static_cast<unsigned long>(delayMs));
      return;
    }
    if (response.indexOf("REPLAY_DETECTED") >= 0) {
      // A fresh nonce is generated for every attempt; retry later.
      s_failures++;
      s_sentFailed++;
      s_nextAttemptMs = now + delayMs;
      appLog("[ingest] http=%d sample=%s outcome=nonce_replay retry_ms=%lu\n",
             code, sample->sampleId, static_cast<unsigned long>(delayMs));
      return;
    }
    sample->used = false;
    s_terminal++;
    s_nextAttemptMs = now + delayMs;
    appLog("[ingest] http=%d sample=%s outcome=invalid_dropped retry_ms=%lu\n",
           code, sample->sampleId, static_cast<unsigned long>(delayMs));
    return;
  }

  if (code == 409) {
    sample->used = false;
    s_terminal++;
    settingsForcePoll();
    s_nextAttemptMs = now + delayMs;
    appLog("[ingest] http=%d sample=%s outcome=conflict_dropped retry_ms=%lu\n",
           code, sample->sampleId, static_cast<unsigned long>(delayMs));
    return;
  }

  if (code == 408 || code == 429 || code >= 500) {
    s_failures++;
    s_sentFailed++;
    delayMs = ingestBackoffMs();
    const long retrySeconds = retryAfter.toInt();
    if (retrySeconds > 0 && retrySeconds <= 3600) {
      const uint32_t retryMs = static_cast<uint32_t>(retrySeconds) * 1000UL;
      if (retryMs > delayMs) delayMs = retryMs;
    }
    if (delayMs < kIngestMinIntervalMs) delayMs = kIngestMinIntervalMs;
    s_nextAttemptMs = now + delayMs;
    appLog("[ingest] http=%d sample=%s outcome=retry_transient retry_ms=%lu\n",
           code, sample->sampleId, static_cast<unsigned long>(delayMs));
    return;
  }

  if (code <= 0) {
    // HTTPClient returns a negative value on connect/TLS failure; the sample
    // must be retained, not dropped as a terminal 4xx.
    s_failures++;
    s_sentFailed++;
    delayMs = ingestBackoffMs();
    if (delayMs < kIngestMinIntervalMs) delayMs = kIngestMinIntervalMs;
    s_nextAttemptMs = now + delayMs;
    appLog("[ingest] http=%d sample=%s outcome=retry_network retry_ms=%lu\n",
           code, sample->sampleId, static_cast<unsigned long>(delayMs));
    return;
  }

  // 404/413/415/other 4xx: no retry will fix this request.
  sample->used = false;
  s_terminal++;
  s_nextAttemptMs = now + delayMs;
  appLog("[ingest] http=%d sample=%s outcome=terminal_dropped retry_ms=%lu\n",
         code, sample->sampleId, static_cast<unsigned long>(delayMs));
}

void ingestStatusLine(char *out, size_t capacity) {
  if (out == nullptr || capacity == 0) return;
  const uint32_t readingAge =
      s_haveReading ? (millis() - s_lastValidReadingMs) : 0xFFFFFFFFUL;
  snprintf(out, capacity,
           "queue=%d/%d ok=%lu fail=%lu terminal=%lu drops=%lu auth=%s "
           "readingAgeMs=%lu completion=%s",
           queueCount(), kSampleQueueSize,
           static_cast<unsigned long>(s_sentOk),
           static_cast<unsigned long>(s_sentFailed),
           static_cast<unsigned long>(s_terminal),
           static_cast<unsigned long>(s_queueDrops),
           s_authBlocked ? "blocked" : "ok",
           static_cast<unsigned long>(readingAge),
           s_lastCompletion[0] ? s_lastCompletion : "-");
}

bool ingestIsAuthBlocked() { return s_authBlocked; }
