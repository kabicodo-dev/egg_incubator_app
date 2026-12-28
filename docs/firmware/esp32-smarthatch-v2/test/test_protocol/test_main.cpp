// Host tests for the Arduino-free SmartHatch v2 protocol/settings logic.
// Run with: pio test -e native
#include <unity.h>

#include "../../src/config.h"
#include "../../src/crc16.h"
#include "../../src/protocol.h"
#include "../../src/settings_model.h"
#include "../../../arduino-smarthatch/src/turn_schedule.h"

void setUp() {}
void tearDown() {}

static const char *kValidSettings =
    R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
    "profile_code_valid":true,"egg_type":"CHICKEN","batch_status":"Active",
    "settings_version":"v1","start_date":"2026-12-08",
    "target_temperature":37.5,"target_humidity":55,
    "incubation_days":21,"turning_interval_hours":4,"lockdown_day":18,
    "settings_source":"app","settings_updated_at":"2026-12-10T00:00:00Z",
    "server_time":"2026-12-10T00:00:01Z","poll_after_seconds":60})json";

void test_crc_known_vector() {
  const char *text = "123456789";
  TEST_ASSERT_EQUAL_HEX16(0x29B1,
                          crc16CcittFalse(reinterpret_cast<const uint8_t *>(text),
                                          strlen(text)));
}

void test_reading_valid() {
  const UnoReading reading = parseUnoReading(R"({"t1":36.80,"h1":55.20})");
  TEST_ASSERT_TRUE(reading.isJsonObject);
  TEST_ASSERT_TRUE(reading.temperatureValid);
  TEST_ASSERT_TRUE(reading.humidityValid);
  TEST_ASSERT_FLOAT_WITHIN(0.001f, 36.80f, reading.temperatureC);
  TEST_ASSERT_FLOAT_WITHIN(0.001f, 55.20f, reading.humidityPercent);
}

void test_reading_null_and_range() {
  const UnoReading nullHumidity = parseUnoReading(R"({"t1":36.8,"h1":null})");
  TEST_ASSERT_TRUE(nullHumidity.temperatureValid);
  TEST_ASSERT_FALSE(nullHumidity.humidityValid);

  const UnoReading outOfRange = parseUnoReading(R"({"t1":99,"h1":101})");
  TEST_ASSERT_FALSE(outOfRange.temperatureValid);
  TEST_ASSERT_FALSE(outOfRange.humidityValid);

  const UnoReading malformed = parseUnoReading(R"({"t1":36.8,"h1":)");
  TEST_ASSERT_FALSE(malformed.isJsonObject);
}

void test_completion_event() {
  char egg[8] = {0};
  uint16_t day = 0;
  TEST_ASSERT_TRUE(parseCompletionEvent("EVT,COMPLETE,CHICKEN,21", egg,
                                        sizeof(egg), day));
  TEST_ASSERT_EQUAL_STRING("CHICKEN", egg);
  TEST_ASSERT_EQUAL_UINT16(21, day);
  TEST_ASSERT_FALSE(parseCompletionEvent("EVT,COMPLETE,CHICKEN,0", egg,
                                         sizeof(egg), day));
}

void test_cfg_ack_and_err() {
  uint16_t sequence = 0;
  TEST_ASSERT_TRUE(parseCfgAck("ACK,CFG,7", sequence));
  TEST_ASSERT_EQUAL_UINT16(7, sequence);
  TEST_ASSERT_FALSE(parseCfgAck("ACK,CFG,0", sequence));

  char code[16] = {0};
  TEST_ASSERT_TRUE(parseCfgErr("ERR,CFG,9,RANGE", sequence, code, sizeof(code)));
  TEST_ASSERT_EQUAL_UINT16(9, sequence);
  TEST_ASSERT_EQUAL_STRING("RANGE", code);
  TEST_ASSERT_FALSE(parseCfgErr("ERR,CFG,9,lower", sequence, code, sizeof(code)));
}

void test_settings_valid_and_cfg() {
  const char *badField = nullptr;
  smarthatch::DeviceSettings settings;
  const smarthatch::SettingsParseResult result =
      smarthatch::settingsParseJson(kValidSettings, settings, &badField);
  TEST_ASSERT_EQUAL_INT(static_cast<int>(smarthatch::SettingsParseResult::Ok),
                        static_cast<int>(result));
  TEST_ASSERT_EQUAL_STRING("13", settings.batchId);
  TEST_ASSERT_EQUAL_STRING("CHICKEN", settings.profileCode);
  TEST_ASSERT_EQUAL_STRING("CHICKEN", settings.eggType);
  TEST_ASSERT_EQUAL_STRING("Active", settings.batchStatus);
  TEST_ASSERT_EQUAL_STRING("v1", settings.settingsVersion);
  TEST_ASSERT_EQUAL_INT(21, settings.incubationDays);
  TEST_ASSERT_EQUAL_INT(18, settings.lockdownDay);
  TEST_ASSERT_EQUAL_INT(60, settings.pollAfterSeconds);

  smarthatch::CfgPayload payload;
  TEST_ASSERT_TRUE(smarthatch::settingsBuildCfg(settings, payload, &badField));
  TEST_ASSERT_EQUAL_UINT8(21, payload.totalDays);
  TEST_ASSERT_EQUAL_UINT8(18, payload.lockdownDay);
  TEST_ASSERT_EQUAL_UINT16(371, payload.tOnX10);
  TEST_ASSERT_EQUAL_UINT16(379, payload.tOffX10);
  TEST_ASSERT_EQUAL_UINT16(525, payload.hLoX10);
  TEST_ASSERT_EQUAL_UINT16(575, payload.hHiX10);
  TEST_ASSERT_EQUAL_UINT16(675, payload.lkLoX10);
  TEST_ASSERT_EQUAL_UINT16(725, payload.lkHiX10);

  payload.seq = 4;
  char line[128];
  TEST_ASSERT_TRUE(smarthatch::settingsFormatCfg(payload, line, sizeof(line)));
  int commas = 0;
  for (const char *p = line; *p; p++) {
    if (*p == ',') commas++;
  }
  TEST_ASSERT_EQUAL_INT(12, commas + 1);

  const char *lastComma = strrchr(line, ',');
  TEST_ASSERT_NOT_NULL(lastComma);
  const uint16_t expected = crc16CcittFalse(
      reinterpret_cast<const uint8_t *>(line + 4),
      static_cast<size_t>(lastComma - (line + 4)));
  long parsedCrc = 0;
  TEST_ASSERT_TRUE(parseLongStrict(lastComma + 1, 0, 65535, parsedCrc));
  TEST_ASSERT_EQUAL_UINT16(expected, static_cast<uint16_t>(parsedCrc));
}

void test_settings_numeric_batch() {
  const char *json =
      R"json({"api_version":2,"batch_id":13,"profile_code":"CHICKEN",
      "profile_code_valid":true,"settings_version":"v1",
      "start_date":"2026-12-08",
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Ok),
      static_cast<int>(smarthatch::settingsParseJson(json, settings)));
  TEST_ASSERT_EQUAL_STRING("13", settings.batchId);
}

void test_settings_numeric_version() {
  const char *json =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"settings_version":42,
      "start_date":"2026-12-08",
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Ok),
      static_cast<int>(smarthatch::settingsParseJson(json, settings)));
  TEST_ASSERT_EQUAL_STRING("42", settings.settingsVersion);
}

void test_settings_version_required() {
  const char *json =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"start_date":"2026-12-08",
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";
  smarthatch::DeviceSettings settings;
  const char *badField = nullptr;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Incomplete),
      static_cast<int>(smarthatch::settingsParseJson(json, settings, &badField)));
  TEST_ASSERT_EQUAL_STRING("settings_version", badField);
}

void test_settings_no_profile() {
  const char *json =
      R"json({"api_version":2,"batch_id":"13","profile_code_valid":false,
      "poll_after_seconds":30})json";
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::NoProfile),
      static_cast<int>(smarthatch::settingsParseJson(json, settings)));
}

void test_settings_rejects_bad_lockdown() {
  const char *json =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"start_date":"2026-12-08",
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":22})json";
  smarthatch::DeviceSettings settings;
  const char *badField = nullptr;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::OutOfRange),
      static_cast<int>(smarthatch::settingsParseJson(json, settings, &badField)));
  TEST_ASSERT_EQUAL_STRING("lockdown_day", badField);
}

void test_settings_rejects_bad_temperature() {
  const char *json =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"start_date":"2026-12-08",
      "target_temperature":46,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::OutOfRange),
      static_cast<int>(smarthatch::settingsParseJson(json, settings)));
}

void test_settings_rejects_old_api_version() {
  const char *json =
      R"json({"api_version":1,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"start_date":"2026-12-08",
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Unsupported),
      static_cast<int>(smarthatch::settingsParseJson(json, settings)));
}

void test_settings_missing_required_field() {
  const char *json =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"start_date":"2026-12-08",
      "target_humidity":55,"incubation_days":21,"lockdown_day":18})json";
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Incomplete),
      static_cast<int>(smarthatch::settingsParseJson(json, settings)));
}

void test_settings_temperature_boundaries() {
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Ok),
      static_cast<int>(smarthatch::settingsParseJson(kValidSettings, settings)));
  smarthatch::CfgPayload payload;

  settings.targetTemperatureC = 20.5f;
  TEST_ASSERT_TRUE(smarthatch::settingsBuildCfg(settings, payload));
  TEST_ASSERT_EQUAL_UINT16(201, payload.tOnX10);
  TEST_ASSERT_EQUAL_UINT16(209, payload.tOffX10);

  settings.targetTemperatureC = 44.5f;
  TEST_ASSERT_TRUE(smarthatch::settingsBuildCfg(settings, payload));
  TEST_ASSERT_EQUAL_UINT16(441, payload.tOnX10);
  TEST_ASSERT_EQUAL_UINT16(449, payload.tOffX10);
}

void test_settings_humidity_boundaries() {
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Ok),
      static_cast<int>(smarthatch::settingsParseJson(kValidSettings, settings)));
  smarthatch::CfgPayload payload;

  settings.targetHumidityPercent = 0.0f;
  TEST_ASSERT_TRUE(smarthatch::settingsBuildCfg(settings, payload));
  TEST_ASSERT_EQUAL_UINT16(0, payload.hLoX10);
  TEST_ASSERT_EQUAL_UINT16(25, payload.hHiX10);
  TEST_ASSERT_EQUAL_UINT16(125, payload.lkLoX10);
  TEST_ASSERT_EQUAL_UINT16(175, payload.lkHiX10);

  settings.targetHumidityPercent = 100.0f;
  TEST_ASSERT_TRUE(smarthatch::settingsBuildCfg(settings, payload));
  TEST_ASSERT_EQUAL_UINT16(975, payload.hLoX10);
  TEST_ASSERT_EQUAL_UINT16(1000, payload.hHiX10);
}

void test_date_and_profile_validation() {
  int year = 0;
  int month = 0;
  int day = 0;
  TEST_ASSERT_TRUE(smarthatch::parseIsoDate("2026-12-08", year, month, day));
  TEST_ASSERT_EQUAL_INT(2026, year);
  TEST_ASSERT_EQUAL_INT(12, month);
  TEST_ASSERT_EQUAL_INT(8, day);
  TEST_ASSERT_FALSE(smarthatch::parseIsoDate("2026-02-29", year, month, day));
  TEST_ASSERT_FALSE(smarthatch::parseIsoDate("2026-13-01", year, month, day));
  TEST_ASSERT_TRUE(smarthatch::parseIsoDate("2024-02-29", year, month, day));

  TEST_ASSERT_TRUE(smarthatch::settingsProfileNameValid("CHICKEN"));
  TEST_ASSERT_FALSE(smarthatch::settingsProfileNameValid("CHICKEN1"));
  TEST_ASSERT_FALSE(smarthatch::settingsProfileNameValid("chicken"));
  TEST_ASSERT_TRUE(smarthatch::settingsBatchIdValid("13"));
  TEST_ASSERT_FALSE(smarthatch::settingsBatchIdValid("0"));
  TEST_ASSERT_FALSE(smarthatch::settingsBatchIdValid("a13"));
}

// Batch 13: Day 1 is 2026-12-09 (UTC) and turning is anchored to 00:00:00Z.
static const uint32_t kBatch13Start = 1796774400UL;  // 2026-12-09T00:00:00Z

void test_turn_schedule_slots_and_lockdown() {
  using smarthatch::TurnDecision;
  uint32_t day = 0;
  uint32_t slot = 0;

  // Start instant: day 1, slot 0, no turn until the first 4-hour slot.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::NotDue),
      static_cast<int>(
          smarthatch::turnDecision(kBatch13Start, kBatch13Start, 0, 18, day, slot)));
  TEST_ASSERT_EQUAL_UINT32(1, day);
  TEST_ASSERT_EQUAL_UINT32(0, slot);

  // 03:59:59 is still slot 0.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::NotDue),
      static_cast<int>(smarthatch::turnDecision(
          kBatch13Start, kBatch13Start + 14399UL, 0, 18, day, slot)));
  TEST_ASSERT_EQUAL_UINT32(0, slot);

  // 04:00:00 opens slot 1.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::Turn),
      static_cast<int>(smarthatch::turnDecision(
          kBatch13Start, kBatch13Start + 14400UL, 0, 18, day, slot)));
  TEST_ASSERT_EQUAL_UINT32(1, day);
  TEST_ASSERT_EQUAL_UINT32(1, slot);

  // A retry inside slot 1 (already recorded) must not turn again.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::NotDue),
      static_cast<int>(smarthatch::turnDecision(
          kBatch13Start, kBatch13Start + 18000UL, 1, 18, day, slot)));
  TEST_ASSERT_EQUAL_UINT32(1, slot);

  // 08:00:00 opens slot 2.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::Turn),
      static_cast<int>(smarthatch::turnDecision(
          kBatch13Start, kBatch13Start + 28800UL, 1, 18, day, slot)));
  TEST_ASSERT_EQUAL_UINT32(2, slot);

  // 24 h after the anchor is slot 6: six turns per day.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::Turn),
      static_cast<int>(smarthatch::turnDecision(
          kBatch13Start, kBatch13Start + 86400UL, 5, 18, day, slot)));
  TEST_ASSERT_EQUAL_UINT32(2, day);
  TEST_ASSERT_EQUAL_UINT32(6, slot);

  // Day 17 (2026-12-25) still turns. 23:59:59Z is day 17, slot 101.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::Turn),
      static_cast<int>(smarthatch::turnDecision(
          kBatch13Start, 1798243199UL, 100, 18, day, slot)));
  TEST_ASSERT_EQUAL_UINT32(17, day);
  TEST_ASSERT_EQUAL_UINT32(101, slot);

  // 2026-12-26T00:00:00Z is day 18: lockdown, exactly as the owner specified.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::Lockdown),
      static_cast<int>(smarthatch::turnDecision(
          kBatch13Start, 1798243200UL, 101, 18, day, slot)));
  TEST_ASSERT_EQUAL_UINT32(18, day);
  TEST_ASSERT_EQUAL_UINT32(102, slot);

  // A start date in the future never turns.
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(TurnDecision::BeforeStart),
      static_cast<int>(smarthatch::turnDecision(
          kBatch13Start, kBatch13Start - 1UL, 0, 18, day, slot)));
}

void test_settings_egg_uses_batch_start_date() {
  const char *json =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"settings_version":"v1",
      "start_date":"2026-12-09",
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";
  smarthatch::DeviceSettings settings;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Ok),
      static_cast<int>(smarthatch::settingsParseJson(json, settings)));

  char line[40];
  TEST_ASSERT_TRUE(smarthatch::settingsFormatEgg(settings, line, sizeof(line)));
  // Must be the batch start date, never "today".
  TEST_ASSERT_EQUAL_STRING("EGG,CHICKEN,2026,12,9", line);
}

void test_settings_missing_or_null_start_date() {
  const char *missing =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"settings_version":"v1",
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";
  const char *nullDate =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"settings_version":"v1","start_date":null,
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";
  const char *badDate =
      R"json({"api_version":2,"batch_id":"13","profile_code":"CHICKEN",
      "profile_code_valid":true,"settings_version":"v1","start_date":"2026-02-30",
      "target_temperature":37.5,"target_humidity":55,
      "incubation_days":21,"lockdown_day":18})json";

  smarthatch::DeviceSettings settings;
  const char *badField = nullptr;
  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Incomplete),
      static_cast<int>(smarthatch::settingsParseJson(missing, settings, &badField)));
  TEST_ASSERT_EQUAL_STRING("start_date", badField);

  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::Malformed),
      static_cast<int>(smarthatch::settingsParseJson(nullDate, settings, &badField)));
  TEST_ASSERT_EQUAL_STRING("start_date", badField);

  TEST_ASSERT_EQUAL_INT(
      static_cast<int>(smarthatch::SettingsParseResult::OutOfRange),
      static_cast<int>(smarthatch::settingsParseJson(badDate, settings, &badField)));
  TEST_ASSERT_EQUAL_STRING("start_date", badField);
}

void test_clock_floor_and_ingest_cadence() {
  // 2025-01-01T00:00:00Z: the clock is untrusted below this value.
  TEST_ASSERT_EQUAL_UINT32(1735689600UL, kMinValidEpoch);
  TEST_ASSERT_EQUAL_UINT32(60000UL, kIngestMinIntervalMs);
  TEST_ASSERT_TRUE(strlen(kFirmwareVersion) <= 64);  // backend limit
}

int main(int, char **) {
  UNITY_BEGIN();
  RUN_TEST(test_crc_known_vector);
  RUN_TEST(test_reading_valid);
  RUN_TEST(test_reading_null_and_range);
  RUN_TEST(test_completion_event);
  RUN_TEST(test_cfg_ack_and_err);
  RUN_TEST(test_settings_valid_and_cfg);
  RUN_TEST(test_settings_numeric_batch);
  RUN_TEST(test_settings_numeric_version);
  RUN_TEST(test_settings_version_required);
  RUN_TEST(test_settings_no_profile);
  RUN_TEST(test_settings_rejects_bad_lockdown);
  RUN_TEST(test_settings_rejects_bad_temperature);
  RUN_TEST(test_settings_rejects_old_api_version);
  RUN_TEST(test_settings_missing_required_field);
  RUN_TEST(test_settings_temperature_boundaries);
  RUN_TEST(test_settings_humidity_boundaries);
  RUN_TEST(test_date_and_profile_validation);
  RUN_TEST(test_turn_schedule_slots_and_lockdown);
  RUN_TEST(test_settings_egg_uses_batch_start_date);
  RUN_TEST(test_settings_missing_or_null_start_date);
  RUN_TEST(test_clock_floor_and_ingest_cadence);
  return UNITY_END();
}
