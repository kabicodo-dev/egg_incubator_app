// Compile this translation unit twice. Control logic comes from the actual
// production sources, not a copied/reimplemented controller.
#ifdef TEST_STABLE
#include "../../../docs/firmware/arduino-v20-stable/src/main.cpp"
#else
#include "../../../docs/firmware/arduino-smarthatch/src/main.cpp"
#endif

#include <iostream>
#include <limits>

static_assert(sizeof(uint16_t) == 2 && sizeof(uint32_t) == 4,
              "PROGMEM/EEPROM fixed-width values must retain AVR widths");
#ifndef TEST_STABLE
static_assert(sizeof(SavedEgg) <= TURN_SLOT_ADDR,
              "host SavedEgg fixture must not overlap the turning journal");
static_assert(sizeof(TurnSlotRecord) == 12 && sizeof(CfgRecord) == 28,
              "packed fixed-width journals must retain production sizes");
#endif

#define CHECK(condition) do { \
  if (!(condition)) throw std::runtime_error( \
      std::string(__FILE__) + ":" + std::to_string(__LINE__) + \
      ": " #condition); \
} while (false)

static bool on(byte pin) {
  CHECK(fake::modes[pin] == OUTPUT);
  return fake::values[pin] == (RELAY_ACTIVE_LOW ? LOW : HIGH);
}

static void heaterOff() {
  CHECK(!incubatorBulbIsON);
  CHECK(!on(INCUBATOR_BULB_RELAY_PIN));
}

static void humidifiersOff() {
  CHECK(!humidifierIsON);
  CHECK(!on(INCUBATOR_HUMIDIFIER_RELAY_PIN));
  CHECK(!on(INCUBATOR_HUMIDIFIER1_RELAY_PIN));
}

static void sample(float t, float h, bool present = true) {
  fake::temperature = t;
  fake::humidity = h;
  fake::dhtPresent = present;
#ifdef TEST_STABLE
  readTemperature();
#else
  readSensor();
#endif
}

static void humidityControl() {
#ifdef TEST_STABLE
  controlHumidifier(millis());
#else
  controlHumidifier();
#endif
}

static float lowTemperature() {
#ifdef TEST_STABLE
  return BULB_ON_TEMPERATURE - 1;
#else
  return egg.tempOn - 1;
#endif
}

static float bandTemperature() {
#ifdef TEST_STABLE
  return (BULB_ON_TEMPERATURE + BULB_OFF_TEMPERATURE) / 2;
#else
  return (egg.tempOn + egg.tempOff) / 2;
#endif
}

static float highTemperature() {
#ifdef TEST_STABLE
  return BULB_OFF_TEMPERATURE + 1;
#else
  return egg.tempOff + 1;
#endif
}

static void checkPreloads(bool beforeDelay) {
  for (byte pin : {INCUBATOR_FAN_RELAY_PIN, INCUBATOR_HUMIDIFIER_RELAY_PIN,
                   INCUBATOR_HUMIDIFIER1_RELAY_PIN, INCUBATOR_BULB_RELAY_PIN}) {
    bool preloaded = false, outputSeen = false;
    for (const auto& event : fake::events) {
      if (beforeDelay && event.kind == fake::PinEvent::Delay) {
        CHECK(outputSeen);
        break;
      }
      if (event.pin != pin) continue;
      if (event.kind == fake::PinEvent::Write && !outputSeen) {
        CHECK(event.value == HIGH);  // these sources use active LOW
        preloaded = true;
      }
      if (event.kind == fake::PinEvent::Mode && event.value == OUTPUT) {
        CHECK(preloaded);
        CHECK(event.latch == HIGH);
        outputSeen = true;
      }
    }
    CHECK(outputSeen);
  }
}

static void startup() {
  setup();
  heaterOff();
  humidifiersOff();
  CHECK(isnan(lastTemperature));
  CHECK(isnan(lastHumidity));
  CHECK(fake::temperatureReads == 0);
  CHECK(fake::humidityReads == 0);
#ifdef TEST_STABLE
  CHECK(sensorFault);
  CHECK(humidifierSafetyOff);
  checkPreloads(true);
#else
  CHECK(!FAULT_KEEP_BULB_HUMIDIFIER_ON);
  CHECK(!FORCE_HUMIDIFIER_FAN_ON);
  CHECK(!fanIsON);
  CHECK(!on(INCUBATOR_FAN_RELAY_PIN));
  checkPreloads(false);
  // Preserve and document the existing attach/home/detach, NOT a failsafe
  // assertion or a claim that moving a real mechanism is safe.
  CHECK(fake::servoAttaches == 1);
  CHECK(fake::servoDetaches == 1);
  CHECK(fake::servoWrites.size() == 1);
  CHECK(fake::servoWrites[0] == SERVO_HOME_ANGLE);
  std::cout << "NOTE: existing boot servo home/attach/detach unchanged; "
               "no physical movement clearance\n";
#endif
  for (unsigned long elapsed : {0UL, 1000UL, 1200001UL, 1800001UL}) {
    fake::now = elapsed + 4000;
    humidityControl();
#ifndef TEST_STABLE
    controlFan();
#endif
    heaterOff();
    humidifiersOff();
  }
  // Exercise the real loop with a sensor absent from power-up, not only
  // independent controller entry points.
  fake::dhtPresent = false;
  for (int attempt = 0; attempt < 3; ++attempt) {
    fake::now += SENSOR_INTERVAL;
    loop();
    heaterOff();
    humidifiersOff();
  }
  // No startup writes may energize the heater/humidifiers, even transiently.
  for (size_t i = 0; i < fake::events.size(); ++i) {
    const auto& event = fake::events[i];
    if (event.kind != fake::PinEvent::Write) continue;
    if (event.pin == INCUBATOR_BULB_RELAY_PIN ||
        event.pin == INCUBATOR_HUMIDIFIER_RELAY_PIN ||
        event.pin == INCUBATOR_HUMIDIFIER1_RELAY_PIN)
      CHECK(event.value == HIGH);
  }
  espSerial.output.clear();
  sendReadingToEsp();
  CHECK(espSerial.output.empty());
}

static void faultSample(const std::string& kind, bool humidity) {
  float bad = NAN;
  if (kind == "posinf") bad = std::numeric_limits<float>::infinity();
  else if (kind == "neginf") bad = -std::numeric_limits<float>::infinity();
  else CHECK(kind == "nan" || kind == "missing");
  sample(humidity ? lowTemperature() : bad, humidity ? bad : 40,
         kind != "missing");
}

static void faultAndRecovery(const std::string& kind, bool humidity,
                             bool recoverHigh) {
  setup();
  sample(lowTemperature(), 40);
  humidityControl();
  CHECK(incubatorBulbIsON);
  CHECK(on(INCUBATOR_BULB_RELAY_PIN));
  CHECK(humidifierIsON);
  CHECK(on(INCUBATOR_HUMIDIFIER_RELAY_PIN));
  CHECK(on(INCUBATOR_HUMIDIFIER1_RELAY_PIN) == HUMIDIFIER1_ENABLED);
  CHECK(!sensorFault);
  espSerial.output.clear();
  sendReadingToEsp();
  CHECK(espSerial.output.find("\"t1\":") != std::string::npos);

  const auto tempReads = fake::temperatureReads;
  const auto humReads = fake::humidityReads;
#ifdef TEST_STABLE
  faultSample(kind, humidity);
#else
  // The established bounded retry policy intentionally preserves controls
  // for the first two attempts. Do not change this to immediate shutdown.
  for (byte attempt = 1; attempt < SENSOR_MAX_FAILS; ++attempt) {
    faultSample(kind, humidity);
    CHECK(sensorFails == attempt);
    CHECK(sensorWait == SENSOR_RETRY_INTERVAL);
    CHECK(!sensorFault);
    CHECK(incubatorBulbIsON);
    CHECK(on(INCUBATOR_BULB_RELAY_PIN));
    CHECK(humidifierIsON);
    CHECK(on(INCUBATOR_HUMIDIFIER_RELAY_PIN));
    CHECK(!fanIsON);
    CHECK(lastTemperature == lowTemperature());
    CHECK(lastHumidity == 40);
  }
  faultSample(kind, humidity);
  CHECK(sensorFails == SENSOR_MAX_FAILS);
  CHECK(sensorWait == SENSOR_RETRY_INTERVAL);
  if (kind == "missing") {
    CHECK(fake::temperatureReads == tempReads);
    CHECK(fake::humidityReads == humReads);
  }
#endif
  (void)tempReads;
  (void)humReads;
  CHECK(sensorFault);
  heaterOff();
  CHECK(!on(INCUBATOR_HUMIDIFIER_RELAY_PIN));
  CHECK(!on(INCUBATOR_HUMIDIFIER1_RELAY_PIN));
  CHECK(isnan(lastTemperature));
  CHECK(isnan(lastHumidity));
  humidityControl();
  humidifiersOff();
#ifndef TEST_STABLE
  CHECK(buzzerFaultAlarm);
  CHECK(!fanIsON);
  CHECK(!on(INCUBATOR_FAN_RELAY_PIN));
#else
  CHECK(buzzerAlarmActive);
  CHECK(Serial.output.find("Incubator Bulb: OFF - SENSOR ERROR") !=
        std::string::npos);
  CHECK(Serial.output.find("Incubator Bulb: ON - SENSOR ERROR") ==
        std::string::npos);
#endif
  espSerial.output.clear();
  sendReadingToEsp();
  CHECK(espSerial.output.empty());  // no stale last-good sample after fault

  const size_t faultStart = fake::events.size();
  for (int repeat = 0; repeat < 5; ++repeat) {
    faultSample(kind, humidity);
    humidityControl();
#ifndef TEST_STABLE
    controlFan();
#endif
    heaterOff();
    humidifiersOff();
    espSerial.output.clear();
    sendReadingToEsp();
    CHECK(espSerial.output.empty());
  }
  for (size_t i = faultStart; i < fake::events.size(); ++i) {
    const auto& event = fake::events[i];
    if (event.kind == fake::PinEvent::Write &&
        (event.pin == INCUBATOR_BULB_RELAY_PIN ||
         event.pin == INCUBATOR_HUMIDIFIER_RELAY_PIN ||
         event.pin == INCUBATOR_HUMIDIFIER1_RELAY_PIN))
      CHECK(event.value == HIGH);
  }

  sample(recoverHigh ? highTemperature() : bandTemperature(), 52);
  CHECK(!sensorFault);
  heaterOff();
#ifndef TEST_STABLE
  CHECK(sensorFails == 0);
  CHECK(sensorWait == SENSOR_INTERVAL);
  CHECK(!buzzerFaultAlarm);
  humidifiersOff();  // in-band humidity does not force humidifiers ON
#else
  CHECK(!buzzerAlarmActive);
  humidityControl();
  CHECK(humidifierIsON);  // timed cycle restarts only after valid recovery
  CHECK(on(INCUBATOR_HUMIDIFIER_RELAY_PIN));
  CHECK(humidifierStartTime == millis());
#endif
  sample(bandTemperature(), 52);
  heaterOff();  // no inherited ON state in the hysteresis band
  sample(lowTemperature(), 52);
  CHECK(incubatorBulbIsON);
  CHECK(on(INCUBATOR_BULB_RELAY_PIN));
  sample(highTemperature(), 52);
  heaterOff();
}

static void normalControls() {
  setup();
#ifdef TEST_STABLE
  sample(bandTemperature(), 52);
  humidityControl();
  CHECK(humidifierIsON);
  fake::now += HUMIDIFIER_ON_TIME;
  humidityControl();
  humidifiersOff();
  fake::now += HUMIDIFIER_OFF_TIME;
  humidityControl();
  CHECK(humidifierIsON);
  CHECK(on(INCUBATOR_HUMIDIFIER_RELAY_PIN));
  CHECK(!on(INCUBATOR_HUMIDIFIER1_RELAY_PIN));
  const size_t start = fake::events.size();
  controlFan(millis());
  CHECK(fanPulseCompleted);
  CHECK(!on(INCUBATOR_FAN_RELAY_PIN));
  size_t fanWrites = 0;
  for (size_t i = start; i < fake::events.size(); ++i) {
    const auto& event = fake::events[i];
    if (event.kind == fake::PinEvent::Write &&
        event.pin == INCUBATOR_FAN_RELAY_PIN) {
      CHECK(event.value == (fanWrites == 0 ? LOW : HIGH));
      ++fanWrites;
    }
  }
  CHECK(fanWrites == 2);  // preserve existing immediate pulse, not forced ON
#else
  sample(bandTemperature(), 52);
  humidifiersOff();
  CHECK(!fanIsON);
  sample(bandTemperature(), egg.humLow - 1);
  CHECK(humidifierIsON);
  CHECK(on(INCUBATOR_HUMIDIFIER_RELAY_PIN));
  CHECK(on(INCUBATOR_HUMIDIFIER1_RELAY_PIN) == HUMIDIFIER1_ENABLED);
  CHECK(!fanIsON);
  sample(bandTemperature(), egg.humHigh);
  humidifiersOff();
  CHECK(!fanIsON);
  sample(bandTemperature(), egg.humHigh + FAN_HUM_ABOVE_BAND + 1);
  CHECK(fanIsON);
  CHECK(on(INCUBATOR_FAN_RELAY_PIN));
  sample(bandTemperature(), 52);
  CHECK(!fanIsON);
  CHECK(!on(INCUBATOR_FAN_RELAY_PIN));
  sample(egg.tempOff + FAN_TEMP_ABOVE_OFF + 1, 52);
  CHECK(fanIsON);
  sample(bandTemperature(), 52);
  CHECK(!fanIsON);
#endif
}

#ifndef TEST_STABLE
static void runningFanFault() {
  setup();
  sample(egg.tempOff + FAN_TEMP_ABOVE_OFF + 1,
         egg.humHigh + FAN_HUM_ABOVE_BAND + 1);
  CHECK(fanIsON);
  CHECK(on(INCUBATOR_FAN_RELAY_PIN));
  for (byte attempt = 1; attempt <= SENSOR_MAX_FAILS; ++attempt) {
    sample(NAN, NAN, false);
    if (attempt < SENSOR_MAX_FAILS) {
      CHECK(!sensorFault);
      CHECK(fanIsON);
      CHECK(on(INCUBATOR_FAN_RELAY_PIN));
    }
  }
  CHECK(sensorFault);
  CHECK(!fanIsON);
  CHECK(!on(INCUBATOR_FAN_RELAY_PIN));
  heaterOff();
  humidifiersOff();
  controlFan();
  CHECK(!on(INCUBATOR_FAN_RELAY_PIN));
  sample(bandTemperature(), 52);
  CHECK(!sensorFault);
  CHECK(!fanIsON);
  CHECK(!on(INCUBATOR_FAN_RELAY_PIN));
}

static void retrySchedule() {
  setup();
  sample(lowTemperature(), 40);
  previousSensorTime = millis();
  fake::dhtPresent = false;
  const auto reads = fake::dhtReads;
  fake::now += SENSOR_INTERVAL - 1;
  loop();
  CHECK(fake::dhtReads == reads);
  fake::now += 1;
  loop();
  CHECK(sensorFails == 1);
  CHECK(incubatorBulbIsON);
  for (byte expected = 2; expected <= SENSOR_MAX_FAILS; ++expected) {
    const auto before = fake::dhtReads;
    fake::now += SENSOR_RETRY_INTERVAL - 1;
    loop();
    CHECK(fake::dhtReads == before);
    fake::now += 1;
    loop();
    CHECK(sensorFails == expected);
  }
  CHECK(sensorFault);
  heaterOff();
  humidifiersOff();
}
#endif

int main(int argc, char** argv) {
  try {
    CHECK(argc >= 2);
    const std::string scenario = argv[1];
    if (scenario == "startup") startup();
    else if (scenario == "normal") normalControls();
#ifndef TEST_STABLE
    else if (scenario == "retry-schedule") retrySchedule();
    else if (scenario == "fan-fault") runningFanFault();
#endif
    else if (scenario == "fault") {
      CHECK(argc == 5);
      faultAndRecovery(argv[2], std::string(argv[3]) == "humidity",
                       std::string(argv[4]) == "high");
    } else throw std::runtime_error("unknown scenario: " + scenario);
    std::cout << "PASS " << scenario << '\n';
    return 0;
  } catch (const std::exception& error) {
    std::cerr << "FAIL: " << error.what() << '\n';
    return 1;
  }
}
