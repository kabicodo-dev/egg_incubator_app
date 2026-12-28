// Time for the v2 bridge: SNTP is the trusted source, the DS1307 is a
// best-effort backup that is set from system time. A clock is only trusted
// above 2025-01-01T00:00:00Z. A sample may only carry a measured_at when SNTP
// has synced; otherwise measured_at is null and clock_status is "unsynced".
// Nothing here invents a timestamp.
#include "app.h"

#include <RTClib.h>
#include <Wire.h>
#include <sys/time.h>
#include <time.h>

static RTC_DS1307 s_rtc;
static bool s_rtcFound = false;
static bool s_rtcRunning = false;
static volatile bool s_sntpSynced = false;
static bool s_hasServiced = false;
static uint32_t s_lastServiceMs = 0;
static uint32_t s_lastSntpRequestMs = 0;
static uint32_t s_lastSyncMs = 0;
static uint32_t s_lastRtcWriteMs = 0;
static uint32_t s_lastRtcRecheckMs = 0;
// Checkpoint used to measure how far the local clock moved against what the
// previous NTP reading predicted. A jump larger than a couple of seconds is a
// real resync, and is logged with its skew.
static uint32_t s_clockCheckpointEpoch = 0;
static uint32_t s_clockCheckpointMs = 0;

static bool rtcReadEpoch(uint32_t &epoch) {
  if (!s_rtcFound) return false;
  const DateTime now = s_rtc.now();
  const uint32_t value = now.unixtime();
  if (value < kMinValidEpoch) return false;
  epoch = value;
  return true;
}

static void publishSnapshot(uint32_t now) {
  TimeSnapshot snapshot;
  snapshot.capturedMs = now;
  snapshot.rtcFound = s_rtcFound;
  snapshot.rtcRunning = s_rtcRunning;

  if (s_sntpSynced) {
    const time_t systemNow = time(nullptr);
    if (systemNow >= static_cast<time_t>(kMinValidEpoch)) {
      snapshot.status = ClockStatus::Synced;
      snapshot.hasEpoch = true;
      snapshot.epoch = static_cast<uint32_t>(systemNow);
      timeSnapshotSet(snapshot);
      return;
    }
    // The system clock stopped being plausible (should not happen after a
    // successful sync). Fall through to the RTC/unknown paths.
    s_sntpSynced = false;
  }

  // Not NTP-synced: the clock is reported as unsynced even when the DS1307
  // holds a plausible time. The backup clock may be used for request headers
  // and for the Uno's turning schedule, but it is never a measurement time.
  snapshot.status = ClockStatus::Unsynced;
  uint32_t rtcEpoch = 0;
  if (s_rtcFound && s_rtcRunning && rtcReadEpoch(rtcEpoch)) {
    snapshot.hasEpoch = true;
    snapshot.epoch = rtcEpoch;
  } else {
    snapshot.hasEpoch = false;
    snapshot.epoch = 0;
  }
  timeSnapshotSet(snapshot);
}

void timeBegin() {
  Wire.begin(kPinI2cSda, kPinI2cScl);
  s_rtcFound = s_rtc.begin(&Wire);
  if (s_rtcFound) {
    s_rtcRunning = s_rtc.isrunning();
    appLog("[TIME] DS1307 found, running=%s\n", s_rtcRunning ? "yes" : "no");
  } else {
    appLog("[TIME] DS1307 not found on SDA%d/SCL%d\n", kPinI2cSda, kPinI2cScl);
  }
  publishSnapshot(millis());
}

void timeRequestSntp() {
  // UTC, no DST. The request is asynchronous; timeService observes the result.
  configTime(0, 0, "pool.ntp.org", "time.google.com");
  s_lastSntpRequestMs = millis();
  appLog("[TIME] NTP request sent (pool.ntp.org, time.google.com)\n");
}

void timeService(unsigned long now) {
  if (s_hasServiced && (now - s_lastServiceMs) < 1000UL) return;
  s_hasServiced = true;
  s_lastServiceMs = now;

  // Re-detect a missing or unplugged RTC occasionally.
  if (!s_rtcFound && (now - s_lastRtcRecheckMs) >= kRtcRecheckMs) {
    s_lastRtcRecheckMs = now;
    s_rtcFound = s_rtc.begin(&Wire);
    if (s_rtcFound) {
      s_rtcRunning = s_rtc.isrunning();
      appLog("[TIME] DS1307 detected, running=%s\n", s_rtcRunning ? "yes" : "no");
    }
  } else if (s_rtcFound) {
    s_rtcRunning = s_rtc.isrunning();
  }

  if (provisionWifiConnected()) {
    const bool needRequest =
        !s_sntpSynced
            ? (s_lastSntpRequestMs == 0 ||
               (now - s_lastSntpRequestMs) >= kSntpRetryMs)
            : ((now - s_lastSyncMs) >= kSntpResyncMs &&
               (now - s_lastSntpRequestMs) >= kSntpRetryMs);
    if (needRequest) {
      timeRequestSntp();
    }

    const time_t systemNow = time(nullptr);
    if (systemNow >= static_cast<time_t>(kMinValidEpoch)) {
      const uint32_t systemEpoch = static_cast<uint32_t>(systemNow);
      if (!s_sntpSynced) {
        s_sntpSynced = true;
        s_lastSyncMs = now;
        s_clockCheckpointEpoch = systemEpoch;
        s_clockCheckpointMs = now;
        char iso[24] = "-";
        timeFormatEpoch(systemEpoch, iso, sizeof(iso), false);
        uint32_t rtcEpoch = 0;
        if (s_rtcFound && s_rtcRunning && rtcReadEpoch(rtcEpoch)) {
          appLog("[TIME] NTP synced epoch=%lu (%s) rtc_skew_s=%ld\n",
                 static_cast<unsigned long>(systemEpoch), iso,
                 static_cast<long>(systemEpoch) - static_cast<long>(rtcEpoch));
        } else {
          appLog("[TIME] NTP synced epoch=%lu (%s) rtc=absent\n",
                 static_cast<unsigned long>(systemEpoch), iso);
        }
      } else {
        // Compare against the last checkpoint. A jump means SNTP corrected or
        // re-confirmed the clock; log the measured skew either way.
        const uint32_t expected =
            s_clockCheckpointEpoch + (now - s_clockCheckpointMs) / 1000UL;
        const long skew = static_cast<long>(
            static_cast<int32_t>(systemEpoch - expected));
        if (skew >= 2 || skew <= -2) {
          appLog("[TIME] NTP resync epoch=%lu skew=%+lds\n",
                 static_cast<unsigned long>(systemEpoch), skew);
          s_clockCheckpointEpoch = systemEpoch;
          s_clockCheckpointMs = now;
        } else if ((now - s_clockCheckpointMs) >= 300000UL) {
          s_clockCheckpointEpoch = systemEpoch;
          s_clockCheckpointMs = now;
        }
      }

      // Set the DS1307 from system time (UTC). Only rewrite when it is not
      // running, is off by more than the tolerance, or the periodic refresh is
      // due; this avoids unnecessary I2C writes.
      if (s_rtcFound) {
        uint32_t rtcEpoch = 0;
        const bool haveRtc = s_rtcRunning && rtcReadEpoch(rtcEpoch);
        const bool drift = !haveRtc ||
                           (rtcEpoch > systemEpoch
                                ? (rtcEpoch - systemEpoch) > kRtcMaxAdjustDeltaS
                                : (systemEpoch - rtcEpoch) > kRtcMaxAdjustDeltaS);
        const bool refresh = (now - s_lastRtcWriteMs) >= kSntpResyncMs;
        if (drift || refresh || !s_rtcRunning) {
          s_rtc.adjust(DateTime(systemEpoch));
          s_rtcRunning = true;
          s_lastRtcWriteMs = now;
          appLog("[TIME] DS1307 set from SNTP (UTC)\n");
        }
      }
    }
  }

  publishSnapshot(now);
}

bool timeIsSynced() {
  // Only NTP counts as synced, and only while the epoch stays above the
  // 2025-01-01 floor. The DS1307 backup never makes this true.
  if (!s_sntpSynced) return false;
  return time(nullptr) >= static_cast<time_t>(kMinValidEpoch);
}

static bool currentBestEpoch(uint32_t &epoch) {
  if (s_sntpSynced) {
    const time_t systemNow = time(nullptr);
    if (systemNow >= static_cast<time_t>(kMinValidEpoch)) {
      epoch = static_cast<uint32_t>(systemNow);
      return true;
    }
  }
  TimeSnapshot snapshot;
  if (timeSnapshotGet(snapshot) && snapshot.hasEpoch) {
    epoch = snapshot.epoch + (millis() - snapshot.capturedMs) / 1000UL;
    return true;
  }
  return false;
}

bool timeHasPlausibleEpoch() {
  uint32_t ignored = 0;
  return currentBestEpoch(ignored);
}

ClockStatus timeClockStatus() {
  TimeSnapshot snapshot;
  if (timeSnapshotGet(snapshot)) return snapshot.status;
  return ClockStatus::Unknown;
}

bool timeFormatEpoch(uint32_t epoch, char *out, size_t capacity,
                     bool withMillis) {
  if (out == nullptr || capacity == 0) return false;
  const time_t value = static_cast<time_t>(epoch);
  struct tm parts;
  if (gmtime_r(&value, &parts) == nullptr) return false;
  if (withMillis) {
    const int written = snprintf(
        out, capacity, "%04d-%02d-%02dT%02d:%02d:%02d.000Z", parts.tm_year + 1900,
        parts.tm_mon + 1, parts.tm_mday, parts.tm_hour, parts.tm_min,
        parts.tm_sec);
    return written > 0 && static_cast<size_t>(written) < capacity;
  }
  const int written = snprintf(
      out, capacity, "%04d-%02d-%02dT%02d:%02d:%02dZ", parts.tm_year + 1900,
      parts.tm_mon + 1, parts.tm_mday, parts.tm_hour, parts.tm_min, parts.tm_sec);
  return written > 0 && static_cast<size_t>(written) < capacity;
}

bool timeIso8601Now(char *out, size_t capacity, bool withMillis) {
  if (out == nullptr || capacity == 0) return false;
  // Measurement time exists only on a verified clock. The DS1307 backup is
  // deliberately excluded so a sample can never look NTP-stamped; callers that
  // need a request-time header use timeRequestTimestamp() instead.
  if (!timeIsSynced()) return false;
  struct timeval tv;
  gettimeofday(&tv, nullptr);
  struct tm parts;
  gmtime_r(&tv.tv_sec, &parts);
  if (withMillis) {
    const int written = snprintf(
        out, capacity, "%04d-%02d-%02dT%02d:%02d:%02d.%03uZ",
        parts.tm_year + 1900, parts.tm_mon + 1, parts.tm_mday, parts.tm_hour,
        parts.tm_min, parts.tm_sec,
        static_cast<unsigned>(tv.tv_usec / 1000));
    return written > 0 && static_cast<size_t>(written) < capacity;
  }
  const int written = snprintf(
      out, capacity, "%04d-%02d-%02dT%02d:%02d:%02dZ", parts.tm_year + 1900,
      parts.tm_mon + 1, parts.tm_mday, parts.tm_hour, parts.tm_min,
      parts.tm_sec);
  return written > 0 && static_cast<size_t>(written) < capacity;
}

bool timeRequestTimestamp(char *out, size_t capacity) {
  if (s_sntpSynced) return timeIso8601Now(out, capacity, true);
  // A running, plausible DS1307 is a real clock, but not a verified one. It is
  // acceptable for the request-time header (the server enforces a +/-15 min
  // replay window); measurement timestamps stay null in this state.
  uint32_t epoch = 0;
  if (!currentBestEpoch(epoch)) return false;
  return timeFormatEpoch(epoch, out, capacity, true);
}

uint32_t timeLastSyncAgeMs() {
  if (!s_sntpSynced) return 0xFFFFFFFFUL;
  return millis() - s_lastSyncMs;
}

bool timeRtcFound() { return s_rtcFound; }
bool timeRtcRunning() { return s_rtcRunning; }
