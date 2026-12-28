#include <Arduino.h>
#include <math.h>
#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include <DHT.h>
#include <Servo.h>
#include <SoftwareSerial.h>
#include <EEPROM.h>
#include <stddef.h>

#include "turn_schedule.h"

// ============================================================
// SMARTHATCH - ARDUINO UNO (egg-profile version)
//
// Incubator Fan         : D12 (Active LOW)  exhaust fan
// Incubator Humidifier  : D6  (Active LOW)
// Incubator Humidifier 1: D5  (Active LOW, disabled by default)
// Incubator Bulb        : D10 (Active LOW)
// DHT22 Sensor          : D2
// Buzzer                : D7
// Servo (egg turner)    : D3
// ESP32 UART            : A0 = RX (from ESP32 GPIO17)
//                         A3 = TX (to ESP32 GPIO16 via 1k/2k divider)
//
// HOW THE EGG TYPE REACHES THE UNO
//   ESP32 -> Uno line:  EGG,CHICKEN,2026,12,9   (type, Day-1 UTC date)
//                       EGG,NONE                (clear the selection)
//   The Uno stores it in EEPROM, so it survives a power cut.
//   Day number = (current UTC date - start date) + 1, with the date coming
//   from the ESP32 (RTC,... lines). Turning is anchored to 00:00:00Z on the
//   start date; see turn_schedule.h.
//
// TO ADD AN EGG TYPE: add one line to EGG_TABLE below (name max 7 chars).
//
// BEHAVIOUR (per egg profile)
//   Bulb       ON at <= tempOn, OFF at >= tempOff, hold in between
//   Humidifier ON below the band, OFF at the top of the band
//              band = humLow..humHigh before lockdown,
//                     lockHumLow..lockHumHigh from lockdown day on
//   Fan        ON when too hot (>= tempOff + 0.2) or too humid
//              (> top of band + 3), OFF again once back in range
//   Servo      one movement per 4-hour slot counted from 00:00 UTC on the
//              batch start date (6/day), until the lockdown day; then it
//              returns to level and stops. Each movement is capped at 2.5 s.
//              Serial reports TURN,OK,day=<n>,slot=<n> / TURN,SKIP,<reason> /
//              TURN,FAIL,<reason>.
//   Complete   on day >= totalDays: buzzer + EVT line to the ESP32
//              (repeated every 30 s until the ESP32 answers ACK)
//   DHT22 fail (3 reads in a row): bulb, fan, humidifiers OFF + buzzer
// ============================================================


// ---------------- PINS ----------------

const byte INCUBATOR_FAN_RELAY_PIN = 12;
const byte INCUBATOR_HUMIDIFIER_RELAY_PIN = 6;
const byte INCUBATOR_BULB_RELAY_PIN = 10;
const byte INCUBATOR_HUMIDIFIER1_RELAY_PIN = 5;

// true  = humidifier 1 (D5) follows the humidifier
// false = humidifier 1 (D5) stays OFF all the time
const bool HUMIDIFIER1_ENABLED = true;

// On a confirmed DHT22 fault (three consecutive failures), switch the bulb
// and humidifiers OFF. The bench override is disabled.
const bool FAULT_KEEP_BULB_HUMIDIFIER_ON = false;

// Keep the humidifier and fan under sensor control; disable the bench override.
const bool FORCE_HUMIDIFIER_FAN_ON = false;

#define RELAY_ACTIVE_LOW true

const byte INCUBATOR_BUZZER_PIN = 7;
#define BUZZER_ACTIVE_HIGH true

const byte INCUBATOR_SERVO_PIN = 3;

const byte ESP_RX_PIN = A0;
const byte ESP_TX_PIN = A3;
const long ESP_BAUD = 9600;

SoftwareSerial espSerial(ESP_RX_PIN, ESP_TX_PIN);
Servo incubatorServo;

#define DHTPIN 2
#define DHTTYPE DHT22
DHT dht(DHTPIN, DHTTYPE);

LiquidCrystal_I2C lcd(0x27, 16, 2);


// ---------------- EGG PROFILES (stored in flash) ----------------

struct EggProfile {
  char  name[8];       // up to 7 characters, UPPER CASE
  byte  totalDays;     // incubation length (completion on this day)
  byte  lockdownDay;   // servo stops, humidity band changes
  float tempOn;        // bulb ON at or below
  float tempOff;       // bulb OFF at or above
  float humLow;        // humidity band before lockdown
  float humHigh;
  float lockHumLow;    // humidity band from lockdown on
  float lockHumHigh;
};

const EggProfile EGG_TABLE[] PROGMEM = {
  //  name       total lock  tOn   tOff  hLo   hHi   lkLo  lkHi
  { "CHICKEN",   21,   18,  37.0, 37.8, 50.0, 55.0, 65.0, 70.0 },
  { "DUCK",      28,   25,  37.0, 37.8, 50.0, 55.0, 65.0, 70.0 },
  // Quail duration is confirmed as 18 days; the owner-seeded lockdown day is
  // 15. The ESP32 CFG lockdownDay (from device-settings) overrides this value.
  { "QUAIL",     18,   15,  37.0, 37.8, 50.0, 55.0, 65.0, 70.0 },
  // add more here, e.g. { "TURKEY", 28, 25, 37.0, 37.8, 50.0, 55.0, 65.0, 70.0 },
};
const byte EGG_COUNT = sizeof(EGG_TABLE) / sizeof(EGG_TABLE[0]);


// ---------------- CONTROL SETTINGS ----------------

// Fan switches ON at tempOff + FAN_TEMP_ABOVE_OFF and OFF at tempOff.
const float FAN_TEMP_ABOVE_OFF = 0.2;
// Fan switches ON this far above the top of the humidity band and
// OFF again FAN_HUM_CLEAR above the top.
const float FAN_HUM_ABOVE_BAND = 3.0;
const float FAN_HUM_CLEAR = 1.0;

// Servo (egg turner). HOME = level. A / B = the two tilt positions.
// Change these to suit your turning mechanism.
const byte SERVO_HOME_ANGLE = 90;
const byte SERVO_ANGLE_A = 45;
const byte SERVO_ANGLE_B = 135;
// 1 degree per 25 ms = 40 deg/s, so a 45-degree turn takes 1.125 s and a
// 90-degree return to level takes 2.25 s. SERVO_MAX_MOVE_MS is an independent
// hard stop: no single movement can drive the mechanism longer than 2.5 s,
// even if a step is late or a target is wrong.
const unsigned long SERVO_STEP_MS = 25UL;
const unsigned long SERVO_MAX_MOVE_MS = 2500UL;
const unsigned long SERVO_SETTLE_MS = 500UL;            // hold before detaching

// Sensor timing. A failed read is retried after 2.1 s (DHT22 needs 2 s).
const unsigned long SENSOR_INTERVAL = 4000UL;
const unsigned long SENSOR_RETRY_INTERVAL = 2100UL;
const byte SENSOR_MAX_FAILS = 3;

// Buzzer
const unsigned long FAULT_BEEP_ON = 200UL;
const unsigned long FAULT_BEEP_OFF = 800UL;
const unsigned long DONE_BEEP_ON = 500UL;
const unsigned long DONE_BEEP_OFF = 500UL;
const unsigned long DONE_BUZZER_TIME = 300000UL;   // completion buzzer runs 5 minutes

// ESP32 link
const unsigned long ESP_SEND_INTERVAL = 30000UL;    // sensor reading -> ESP32
const unsigned long EVENT_RESEND_INTERVAL = 30000UL;
const unsigned long RTC_STALE_TIME = 30000UL;


// ---------------- STATE ----------------

// Selected egg
EggProfile egg;                 // RAM copy of the active profile
bool eggSelected = false;
long eggStartDays = 0;          // Day 1, as days since 1970-01-01

struct SavedEgg {
  byte magic;
  byte index;
  int  year;
  byte month;
  byte day;
  byte notified;                // 1 = ESP32 confirmed the completion event
};
const byte EEPROM_MAGIC = 0xE6;
SavedEgg saved;

// Stage (recomputed every loop)
bool stageKnown = false;
byte incubationDay = 0;
bool inLockdown = false;
bool incubationComplete = false;

// Sensor
float lastTemperature = NAN;
float lastHumidity = NAN;
bool sensorFault = false;
byte sensorFails = 0;
unsigned long sensorWait = 0;
unsigned long previousSensorTime = 0;

// Outputs
bool incubatorBulbIsON = false;
bool humidifierIsON = false;
bool fanIsON = false;

// Buzzer
bool buzzerIsON = false;
bool buzzerFaultAlarm = false;
bool buzzerDoneAlarm = false;
unsigned long buzzerDoneStart = 0;
unsigned long buzzerLastToggle = 0;

// Completion
bool completionBuzzed = false;
bool eventSentOnce = false;
unsigned long lastEventSend = 0;

// Servo
byte servoAngle = SERVO_HOME_ANGLE;   // where we believe the servo is
byte servoTarget = SERVO_HOME_ANGLE;
bool servoMoving = false;
bool servoMoveIsTurn = false;         // report TURN,OK when this move lands
bool servoFault = false;              // latched after a capped movement
unsigned long servoLastStep = 0;
unsigned long servoMoveStart = 0;
unsigned long servoDetachAt = 0;
uint32_t pendingTurnDay = 0;
uint32_t pendingTurnSlot = 0;

// Turning schedule from the batch start date (see turn_schedule.h).
// turnLastSlot is persisted in a small EEPROM journal so a reset inside the
// same 4-hour slot cannot repeat a movement.
uint32_t turnLastSlot = 0;
bool turnScheduleReady = false;

// ESP32 link
unsigned long previousEspSendTime = 0;
char rxBuf[96];
byte rxLen = 0;
bool rxOverflow = false;

enum RtcStatus : byte { RTC_NO_DATA = 0, RTC_OK, RTC_NOT_FOUND, RTC_NOT_RUNNING };
RtcStatus rtcStatus = RTC_NO_DATA;
bool rtcEverSynced = false;
unsigned long rtcEpoch = 0;          // seconds since 1970 at the last RTC line
unsigned long rtcSyncMillis = 0;     // millis() when that line arrived
unsigned long lastRtcRxTime = 0;


// ============================================================
// RELAYS
// ============================================================

void relayON(byte relayPin) {
  digitalWrite(relayPin, RELAY_ACTIVE_LOW ? LOW : HIGH);
}

void relayOFF(byte relayPin) {
  digitalWrite(relayPin, RELAY_ACTIVE_LOW ? HIGH : LOW);
}

void humidifierRelaysOn() {
  if (HUMIDIFIER1_ENABLED) relayON(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
  else relayOFF(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
  relayON(INCUBATOR_HUMIDIFIER_RELAY_PIN);
}

void humidifierRelaysOff() {
  relayOFF(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
  relayOFF(INCUBATOR_HUMIDIFIER_RELAY_PIN);
}


// ============================================================
// BUZZER (non-blocking)
// ============================================================

void buzzerON() {
  digitalWrite(INCUBATOR_BUZZER_PIN, BUZZER_ACTIVE_HIGH ? HIGH : LOW);
  buzzerIsON = true;
}

void buzzerOFF() {
  digitalWrite(INCUBATOR_BUZZER_PIN, BUZZER_ACTIVE_HIGH ? LOW : HIGH);
  buzzerIsON = false;
}

// Completion beep takes priority over the sensor-fault beep.
void updateBuzzer(unsigned long now) {

  if (buzzerDoneAlarm && now - buzzerDoneStart >= DONE_BUZZER_TIME) {
    buzzerDoneAlarm = false;
  }

  unsigned long onTime = 0;
  unsigned long offTime = 0;
  bool active = false;

  if (buzzerDoneAlarm) {
    onTime = DONE_BEEP_ON;
    offTime = DONE_BEEP_OFF;
    active = true;
  }
  else if (buzzerFaultAlarm) {
    onTime = FAULT_BEEP_ON;
    offTime = FAULT_BEEP_OFF;
    active = true;
  }

  if (!active) {
    if (buzzerIsON) buzzerOFF();
    return;
  }

  if (buzzerIsON) {
    if (now - buzzerLastToggle >= onTime) {
      buzzerOFF();
      buzzerLastToggle = now;
    }
  } else {
    if (now - buzzerLastToggle >= offTime) {
      buzzerON();
      buzzerLastToggle = now;
    }
  }
}


// ============================================================
// DATE HELPERS
// ============================================================

// Days since 1970-01-01 for a calendar date (proleptic Gregorian).
long daysFromCivil(int y, byte m, byte d) {
  long yy = y - (m <= 2 ? 1 : 0);
  long era = (yy >= 0 ? yy : yy - 399) / 400;
  long yoe = yy - era * 400;
  long mp = (m > 2) ? (long)m - 3 : (long)m + 9;
  long doy = (153L * mp + 2) / 5 + d - 1;
  long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
  return era * 146097L + doe - 719468L;
}

bool validDate(int y, int m, int d) {
  return y >= 2000 && y <= 2099 && m >= 1 && m <= 12 && d >= 1 && d <= 31;
}


// ============================================================
// EGG SELECTION (EEPROM)
// ============================================================

void selectProfile(byte index) {
  memcpy_P(&egg, &EGG_TABLE[index], sizeof(egg));
}

int findEgg(const char* name) {
  for (byte i = 0; i < EGG_COUNT; i++) {
    if (strcasecmp_P(name, EGG_TABLE[i].name) == 0) return i;
  }
  return -1;
}

void updateStage();   // defined below
bool rtcIsFresh();    // defined below (ESP32 RTC line freshness)


// ============================================================
// CFG OVERRIDE JOURNAL (EEPROM addresses 32 and 64)
//
// The ESP32 sends a settings override as a CFG line. The Uno validates the
// whole line, applies it atomically to `egg`, then writes one of two journal
// slots. The higher valid sequence wins. The existing SavedEgg record at
// address 0 is untouched.
// ============================================================

const int CFG_SLOT_A_ADDR = 32;
const int CFG_SLOT_B_ADDR = 64;
const byte CFG_MAGIC = 0xC7;
const byte CFG_VERSION = 1;

struct __attribute__((packed)) CfgRecord {
  byte magic;
  byte version;
  uint16_t seq;
  char name[8];
  byte totalDays;
  byte lockdownDay;
  uint16_t tOnX10;
  uint16_t tOffX10;
  uint16_t hLoX10;
  uint16_t hHiX10;
  uint16_t lkLoX10;
  uint16_t lkHiX10;
  uint16_t crc;
};

static_assert(CFG_SLOT_B_ADDR + sizeof(CfgRecord) <= 1024,
              "CFG journal must fit in the Uno EEPROM");

uint16_t lastCfgSeq = 0;

uint16_t crc16CcittFalse(const uint8_t* data, size_t length) {
  uint16_t crc = 0xFFFF;
  for (size_t i = 0; i < length; i++) {
    crc ^= (uint16_t)data[i] << 8;
    for (byte bit = 0; bit < 8; bit++) {
      if (crc & 0x8000) crc = (uint16_t)((crc << 1) ^ 0x1021);
      else crc = (uint16_t)(crc << 1);
    }
  }
  return crc;
}

bool parseStrictLong(const char* text, long minValue, long maxValue, long& out) {
  if (text == NULL || *text == '\0') return false;
  for (const char* p = text; *p != '\0'; p++) {
    if (*p < '0' || *p > '9') return false;
  }
  char* end = NULL;
  long value = strtol(text, &end, 10);
  if (end == text || end == NULL || *end != '\0') return false;
  if (value < minValue || value > maxValue) return false;
  out = value;
  return true;
}

bool cfgRecordValid(const CfgRecord& rec, const char* expectedName,
                    bool checkCurrentDay) {
  if (rec.magic != CFG_MAGIC || rec.version != CFG_VERSION) return false;
  const uint16_t expected =
      crc16CcittFalse((const uint8_t*)&rec, offsetof(CfgRecord, crc));
  if (expected != rec.crc) return false;

  byte nameLen = 0;
  while (nameLen < sizeof(rec.name) && rec.name[nameLen] != '\0') nameLen++;
  if (nameLen < 1 || nameLen > 7) return false;
  for (byte i = 0; i < nameLen; i++) {
    const char c = rec.name[i];
    if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
          (c >= '0' && c <= '9'))) {
      return false;
    }
  }
  if (expectedName != NULL && expectedName[0] != '\0' &&
      strcasecmp(rec.name, expectedName) != 0) {
    return false;
  }

  if (rec.totalDays < 1 || rec.totalDays > 60) return false;
  if (rec.lockdownDay < 1 || rec.lockdownDay > rec.totalDays) return false;
  if (rec.tOnX10 < 200 || rec.tOnX10 > 450) return false;
  if (rec.tOffX10 < 200 || rec.tOffX10 > 450) return false;
  if (rec.tOffX10 < rec.tOnX10 + 1) return false;
  if (rec.hLoX10 > 1000 || rec.hHiX10 > 1000) return false;
  if (rec.hLoX10 >= rec.hHiX10) return false;
  if (rec.lkLoX10 > 1000 || rec.lkHiX10 > 1000) return false;
  if (rec.lkLoX10 >= rec.lkHiX10) return false;
  if (checkCurrentDay && stageKnown && rec.totalDays < incubationDay) return false;
  return true;
}

void applyCfgRecord(const CfgRecord& rec) {
  egg.totalDays = rec.totalDays;
  egg.lockdownDay = rec.lockdownDay;
  egg.tempOn = rec.tOnX10 / 10.0f;
  egg.tempOff = rec.tOffX10 / 10.0f;
  egg.humLow = rec.hLoX10 / 10.0f;
  egg.humHigh = rec.hHiX10 / 10.0f;
  egg.lockHumLow = rec.lkLoX10 / 10.0f;
  egg.lockHumHigh = rec.lkHiX10 / 10.0f;
}

bool writeCfgRecord(const CfgRecord& rec) {
  CfgRecord slotA;
  CfgRecord slotB;
  EEPROM.get(CFG_SLOT_A_ADDR, slotA);
  EEPROM.get(CFG_SLOT_B_ADDR, slotB);
  const bool aValid = cfgRecordValid(slotA, NULL, false);
  const bool bValid = cfgRecordValid(slotB, NULL, false);

  int address;
  if (!aValid) {
    address = CFG_SLOT_A_ADDR;
  } else if (!bValid) {
    address = CFG_SLOT_B_ADDR;
  } else {
    // Overwrite the older of two valid records. Wrap-safe comparison keeps a
    // sequence rollover from pinning the journal to one slot.
    const int16_t difference = (int16_t)(slotA.seq - slotB.seq);
    address = (difference <= 0) ? CFG_SLOT_A_ADDR : CFG_SLOT_B_ADDR;
  }

  EEPROM.put(address, rec);
  CfgRecord verify;
  EEPROM.get(address, verify);
  return memcmp(&rec, &verify, sizeof(rec)) == 0;
}


// ============================================================
// TURNING JOURNAL (EEPROM address 16)
//
// Records the last 4-hour slot that was turned, keyed by the batch start date,
// so a reset inside the same slot does not turn twice. It lives between the
// SavedEgg record at 0 and the CFG journal at 32.
// ============================================================

const int TURN_SLOT_ADDR = 16;
const byte TURN_SLOT_MAGIC = 0xC5;
const byte TURN_SLOT_VERSION = 1;

struct __attribute__((packed)) TurnSlotRecord {
  byte magic;
  byte version;
  uint32_t startDays;   // days since 1970-01-01 of the EGG date
  uint32_t lastSlot;    // highest 4-hour slot already turned
  uint16_t crc;
};

static_assert(TURN_SLOT_ADDR + sizeof(TurnSlotRecord) <= CFG_SLOT_A_ADDR,
              "turn journal must not overlap the CFG journal");

uint16_t turnSlotCrc(const TurnSlotRecord& rec) {
  return crc16CcittFalse((const uint8_t*)&rec, offsetof(TurnSlotRecord, crc));
}

void clearTurnJournal() {
  TurnSlotRecord empty;
  memset(&empty, 0, sizeof(empty));
  EEPROM.put(TURN_SLOT_ADDR, empty);
  turnLastSlot = 0;
  turnScheduleReady = false;
}

// Restores the journal for the active batch. A missing, corrupt or
// different-batch record leaves the schedule unarmed; the caller adopts the
// current slot once a valid clock exists (no immediate turn on a resume).
bool loadTurnJournal() {
  TurnSlotRecord rec;
  EEPROM.get(TURN_SLOT_ADDR, rec);
  if (rec.magic == TURN_SLOT_MAGIC && rec.version == TURN_SLOT_VERSION &&
      rec.crc == turnSlotCrc(rec) &&
      rec.startDays == (uint32_t)eggStartDays) {
    turnLastSlot = rec.lastSlot;
    turnScheduleReady = true;
    return true;
  }
  turnLastSlot = 0;
  turnScheduleReady = false;
  return false;
}

bool writeTurnJournal() {
  TurnSlotRecord rec;
  memset(&rec, 0, sizeof(rec));
  rec.magic = TURN_SLOT_MAGIC;
  rec.version = TURN_SLOT_VERSION;
  rec.startDays = (uint32_t)eggStartDays;
  rec.lastSlot = turnLastSlot;
  rec.crc = turnSlotCrc(rec);
  EEPROM.put(TURN_SLOT_ADDR, rec);
  TurnSlotRecord verify;
  EEPROM.get(TURN_SLOT_ADDR, verify);
  return memcmp(&rec, &verify, sizeof(rec)) == 0;
}

void resetTurnJournal() {
  turnLastSlot = 0;
  turnScheduleReady = false;
  writeTurnJournal();
}


void loadCfgOverride() {
  if (!eggSelected) return;

  CfgRecord slotA;
  CfgRecord slotB;
  EEPROM.get(CFG_SLOT_A_ADDR, slotA);
  EEPROM.get(CFG_SLOT_B_ADDR, slotB);
  const bool aValid = cfgRecordValid(slotA, egg.name, false);
  const bool bValid = cfgRecordValid(slotB, egg.name, false);

  const CfgRecord* chosen = NULL;
  if (aValid && bValid) {
    const int16_t difference = (int16_t)(slotA.seq - slotB.seq);
    chosen = (difference >= 0) ? &slotA : &slotB;
  } else if (aValid) {
    chosen = &slotA;
  } else if (bValid) {
    chosen = &slotB;
  }

  if (chosen == NULL) {
    lastCfgSeq = 0;
    Serial.println(F("CFG override: none, using table defaults"));
    return;
  }

  applyCfgRecord(*chosen);
  lastCfgSeq = chosen->seq;
  Serial.print(F("CFG override loaded: "));
  Serial.print(egg.name);
  Serial.print(F(" seq "));
  Serial.println(lastCfgSeq);
  updateStage();
}

void clearCfgOverrides() {
  CfgRecord slotA;
  CfgRecord slotB;
  EEPROM.get(CFG_SLOT_A_ADDR, slotA);
  EEPROM.get(CFG_SLOT_B_ADDR, slotB);
  if (slotA.magic != 0 || slotB.magic != 0) {
    CfgRecord empty;
    memset(&empty, 0, sizeof(empty));
    EEPROM.put(CFG_SLOT_A_ADDR, empty);
    EEPROM.put(CFG_SLOT_B_ADDR, empty);
    Serial.println(F("CFG override: cleared"));
  }
  lastCfgSeq = 0;
}

void sendCfgAck(uint16_t seq) {
  espSerial.print(F("ACK,CFG,"));
  espSerial.println(seq);
}

void sendCfgError(uint16_t seq, const char* code) {
  espSerial.print(F("ERR,CFG,"));
  espSerial.print(seq);
  espSerial.print(',');
  espSerial.println(code);
}

// Strict parser: exactly 12 comma-separated tokens, no strtok/atoi, CRC over
// the bytes between "CFG," and the comma before the CRC. The CFG is applied
// atomically and acknowledged only after the EEPROM journal write succeeds.
bool handleCfgLine(char* line) {
  if (strncmp(line, "CFG,", 4) != 0) return false;

  char* crcComma = strrchr(line, ',');
  if (crcComma == NULL || crcComma <= line + 4) {
    Serial.println(F("CFG rejected: missing CRC separator"));
    return true;
  }
  const uint16_t expectedCrc =
      crc16CcittFalse((const uint8_t*)(line + 4),
                      (size_t)(crcComma - (line + 4)));

  char* fields[12];
  byte count = 0;
  char* cursor = line;
  while (count < 12) {
    fields[count++] = cursor;
    char* comma = strchr(cursor, ',');
    if (comma == NULL) break;
    *comma = '\0';
    cursor = comma + 1;
  }

  long seqLong = 0;
  const bool seqOk = count >= 3 && parseStrictLong(fields[2], 1, 65535, seqLong);
  const uint16_t seq = seqOk ? (uint16_t)seqLong : 0;

  if (count != 12 || strchr(fields[11], ',') != NULL) {
    if (seqOk) sendCfgError(seq, "TOKENS");
    else Serial.println(F("CFG rejected: wrong token count"));
    return true;
  }

  long crcLong = 0;
  if (!parseStrictLong(fields[11], 0, 65535, crcLong) ||
      (uint16_t)crcLong != expectedCrc) {
    sendCfgError(seq, "CRC");
    return true;
  }

  // Deduplicate a successfully applied sequence. Errors are re-processed so a
  // retry of a corrupted frame can still succeed.
  if (lastCfgSeq != 0 && seq == lastCfgSeq) {
    sendCfgAck(seq);
    return true;
  }

  byte nameLen = 0;
  while (nameLen < 8 && fields[1][nameLen] != '\0') nameLen++;
  bool nameOk = nameLen >= 1 && nameLen <= 7;
  for (byte i = 0; nameOk && i < nameLen; i++) {
    const char c = fields[1][i];
    if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
          (c >= '0' && c <= '9'))) {
      nameOk = false;
    }
  }
  if (!nameOk || !eggSelected || strcasecmp(fields[1], egg.name) != 0) {
    sendCfgError(seq, "NAME");
    return true;
  }

  long totalDays = 0;
  long lockdownDay = 0;
  long tOnX10 = 0;
  long tOffX10 = 0;
  long hLoX10 = 0;
  long hHiX10 = 0;
  long lkLoX10 = 0;
  long lkHiX10 = 0;
  if (!parseStrictLong(fields[3], 1, 60, totalDays) ||
      !parseStrictLong(fields[4], 1, totalDays, lockdownDay) ||
      !parseStrictLong(fields[5], 200, 450, tOnX10) ||
      !parseStrictLong(fields[6], 200, 450, tOffX10) ||
      !parseStrictLong(fields[7], 0, 1000, hLoX10) ||
      !parseStrictLong(fields[8], 0, 1000, hHiX10) ||
      !parseStrictLong(fields[9], 0, 1000, lkLoX10) ||
      !parseStrictLong(fields[10], 0, 1000, lkHiX10) ||
      tOffX10 < tOnX10 + 1 || hLoX10 >= hHiX10 || lkLoX10 >= lkHiX10) {
    sendCfgError(seq, "RANGE");
    return true;
  }
  if (stageKnown && totalDays < incubationDay) {
    sendCfgError(seq, "DAY");
    return true;
  }

  EggProfile candidate = egg;
  candidate.totalDays = (byte)totalDays;
  candidate.lockdownDay = (byte)lockdownDay;
  candidate.tempOn = tOnX10 / 10.0f;
  candidate.tempOff = tOffX10 / 10.0f;
  candidate.humLow = hLoX10 / 10.0f;
  candidate.humHigh = hHiX10 / 10.0f;
  candidate.lockHumLow = lkLoX10 / 10.0f;
  candidate.lockHumHigh = lkHiX10 / 10.0f;

  CfgRecord record;
  memset(&record, 0, sizeof(record));
  record.magic = CFG_MAGIC;
  record.version = CFG_VERSION;
  record.seq = seq;
  strncpy(record.name, candidate.name, sizeof(record.name) - 1);
  record.name[sizeof(record.name) - 1] = '\0';
  record.totalDays = candidate.totalDays;
  record.lockdownDay = candidate.lockdownDay;
  record.tOnX10 = (uint16_t)tOnX10;
  record.tOffX10 = (uint16_t)tOffX10;
  record.hLoX10 = (uint16_t)hLoX10;
  record.hHiX10 = (uint16_t)hHiX10;
  record.lkLoX10 = (uint16_t)lkLoX10;
  record.lkHiX10 = (uint16_t)lkHiX10;
  record.crc = crc16CcittFalse((const uint8_t*)&record,
                               offsetof(CfgRecord, crc));

  if (!writeCfgRecord(record)) {
    sendCfgError(seq, "EEPROM");
    return true;
  }

  egg = candidate;
  lastCfgSeq = seq;
  updateStage();
  sendCfgAck(seq);
  Serial.print(F("CFG applied: "));
  Serial.print(egg.name);
  Serial.print(F(" seq "));
  Serial.println(seq);
  return true;
}


void activateSaved() {
  selectProfile(saved.index);
  eggStartDays = daysFromCivil(saved.year, saved.month, saved.day);
  eggSelected = true;

  completionBuzzed = false;
  eventSentOnce = false;
  buzzerDoneAlarm = false;
  servoFault = false;
  loadTurnJournal();   // resumes the 4-hour slot record for this start date
}

void loadEgg() {
  EEPROM.get(0, saved);

  if (saved.magic == EEPROM_MAGIC && saved.index < EGG_COUNT &&
      validDate(saved.year, saved.month, saved.day)) {
    activateSaved();
    loadCfgOverride();
    Serial.print(F("Egg loaded from EEPROM: "));
    Serial.print(egg.name);
    Serial.print(F(", day 1 = "));
    Serial.print(saved.year); Serial.print('-');
    Serial.print(saved.month); Serial.print('-');
    Serial.println(saved.day);
  } else {
    // Bench default: batch 13 is Chicken. Keep the profile selected so the LCD
    // shows Chicken before the ESP32 sends the authoritative EGG line, while
    // still letting the cloud start date override this fallback.
    eggSelected = true;
    selectProfile(0);
    saved.magic = 0;
    saved.notified = 0;
    clearCfgOverrides();
    Serial.println(F("Chicken selected by default (waiting for EGG line from ESP32)"));
  }
}

void setEgg(byte index, int y, byte m, byte d) {

  // Same selection again (the ESP32 repeats it every 30 s): nothing to do.
  if (eggSelected && saved.index == index && saved.year == y &&
      saved.month == m && saved.day == d) return;

  // A different species must not inherit the previous species' override.
  const bool sameSpecies = eggSelected && saved.index == index;
  if (!sameSpecies) clearCfgOverrides();

  saved.magic = EEPROM_MAGIC;
  saved.index = index;
  saved.year = y;
  saved.month = m;
  saved.day = d;
  saved.notified = 0;
  EEPROM.put(0, saved);

  activateSaved();
  loadCfgOverride();   // re-applies a journal record for the same species
  resetTurnJournal();  // a new start date starts its own 4-hour slot count
  Serial.print(F("EGG SET: "));
  Serial.print(egg.name);
  Serial.print(F(", day 1 = "));
  Serial.print(y); Serial.print('-');
  Serial.print(m); Serial.print('-');
  Serial.println(d);
  updateStage();
}

void clearEgg() {
  if (!eggSelected) return;
  saved.magic = 0;
  EEPROM.put(0, saved);
  eggSelected = false;
  selectProfile(0);
  clearCfgOverrides();
  clearTurnJournal();
  servoFault = false;
  buzzerDoneAlarm = false;
  Serial.println(F("EGG CLEARED"));
  updateStage();
}


// ============================================================
// INCUBATION DAY / STAGE
// ============================================================

// Uses the last RTC line from the ESP32 plus millis() since then, so the
// day keeps counting if the ESP32 link drops (it does not reset the stage).
// Day N is the UTC calendar-date difference from the EGG start date: Day 1 is
// the start date and each new day begins at 00:00:00Z. The turning schedule
// uses the same numbering (see turn_schedule.h).
void showStageLine();   // defined below

void updateStage() {

  bool known = false;
  byte day = 0;
  bool lock = false;
  bool done = false;

  if (eggSelected && rtcEverSynced) {
    unsigned long nowSec = rtcEpoch + (millis() - rtcSyncMillis) / 1000UL;
    long today = (long)(nowSec / 86400UL);
    long d = today - eggStartDays + 1;

    if (d >= 1) {
      known = true;
      day = (d > 250) ? 250 : (byte)d;
      lock = day >= egg.lockdownDay;
      done = day >= egg.totalDays;
    }
  }

  bool changed = (known != stageKnown) || (day != incubationDay) ||
                 (lock != inLockdown) || (done != incubationComplete);

  stageKnown = known;
  incubationDay = day;
  inLockdown = lock;
  incubationComplete = done;

  if (changed) {
    Serial.print(F("STAGE: "));
    if (!eggSelected) {
      Serial.println(F("no egg selected"));
    } else if (!stageKnown) {
      Serial.println(F("day not known yet (waiting for RTC / start date not reached)"));
    } else {
      Serial.print(egg.name);
      Serial.print(F(" day "));
      Serial.print(incubationDay);
      Serial.print('/');
      Serial.print(egg.totalDays);
      if (incubationComplete) Serial.println(F(" - COMPLETE"));
      else if (inLockdown) Serial.println(F(" - LOCKDOWN (servo stopped)"));
      else Serial.println(F(" - turning"));
    }
    if (!sensorFault) showStageLine();
  }
}

float humLowNow()  { return inLockdown ? egg.lockHumLow  : egg.humLow; }
float humHighNow() { return inLockdown ? egg.lockHumHigh : egg.humHigh; }


// ============================================================
// SERVO (egg turner)
// ============================================================

const char* turnSkipReason = NULL;
unsigned long turnSkipLogMs = 0;

// Rates the TURN,SKIP report so a missing clock or a lockdown does not flood
// the serial log every 4 s. A change of reason is always printed.
void reportTurnSkip(const char* reason) {
  const unsigned long now = millis();
  const bool same = (turnSkipReason == reason) ||
                    (turnSkipReason != NULL && strcmp(turnSkipReason, reason) == 0);
  if (same) {
    // A missing clock or start date is a fault worth repeating; a lockdown or
    // an empty slot is not, so say it once.
    const bool repeated = (strcmp(reason, "no_time") == 0) ||
                          (strcmp(reason, "no_start") == 0) ||
                          (strcmp(reason, "before_start") == 0);
    if (!repeated || (now - turnSkipLogMs) < 300000UL) return;
  }
  turnSkipReason = reason;
  turnSkipLogMs = now;
  Serial.print(F("TURN,SKIP,"));
  Serial.println(reason);
}

// UTC epoch from the last RTC line plus millis(). Valid only while an RTC
// line has arrived (rtcEverSynced / rtcIsFresh).
unsigned long currentUtcEpoch() {
  return rtcEpoch + (millis() - rtcSyncMillis) / 1000UL;
}

void startServoMove(byte target, bool isTurn) {
  servoTarget = target;
  servoMoveIsTurn = isTurn;
  if (servoAngle == target) {
    if (isTurn) {
      Serial.print(F("TURN,SKIP,at_target day="));
      Serial.print(pendingTurnDay);
      Serial.print(F(",slot="));
      Serial.println(pendingTurnSlot);
    }
    return;
  }

  // Set the pulse BEFORE attach(), otherwise the servo jumps to centre.
  incubatorServo.write(servoAngle);
  incubatorServo.attach(INCUBATOR_SERVO_PIN);
  servoMoving = true;
  servoLastStep = millis();
  servoMoveStart = servoLastStep;
}

void updateServo(unsigned long now) {

  // A capped movement latches a fault: do not drive the servo again until the
  // batch is re-selected or the board is reset. A stuck mechanism must not be
  // driven repeatedly.
  if (servoFault) return;

  // Move slowly, one degree per step, without blocking the loop.
  if (servoMoving) {
    if (now - servoMoveStart >= SERVO_MAX_MOVE_MS) {
      // Hard cap: stop driving instead of holding a stalled mechanism.
      servoMoving = false;
      servoMoveIsTurn = false;
      servoTarget = servoAngle;
      servoDetachAt = now;
      incubatorServo.detach();
      servoFault = true;
      Serial.print(F("TURN,FAIL,move_cap ms="));
      Serial.println(now - servoMoveStart);
      return;
    }
    if (now - servoLastStep >= SERVO_STEP_MS) {
      servoLastStep = now;

      if (servoAngle < servoTarget) servoAngle++;
      else if (servoAngle > servoTarget) servoAngle--;
      incubatorServo.write(servoAngle);

      if (servoAngle == servoTarget) {
        servoMoving = false;
        servoDetachAt = now + SERVO_SETTLE_MS;
        Serial.print(F("Servo at "));
        Serial.println(servoAngle);
        if (servoMoveIsTurn) {
          servoMoveIsTurn = false;
          Serial.print(F("TURN,OK,day="));
          Serial.print(pendingTurnDay);
          Serial.print(F(",slot="));
          Serial.println(pendingTurnSlot);
        }
      }
    }
    return;
  }

  // Detach when idle: no jitter, no holding current, and the Servo timer
  // interrupt cannot disturb the ESP32 serial link.
  if (incubatorServo.attached() && (long)(now - servoDetachAt) >= 0) {
    incubatorServo.detach();
  }

  const bool timeOk = rtcEverSynced && rtcIsFresh();
  const bool turningAllowed = eggSelected && stageKnown && !inLockdown;

  if (!turningAllowed) {
    if (!eggSelected) reportTurnSkip("no_egg");
    else if (!timeOk) reportTurnSkip("no_time");
    else if (!stageKnown) reportTurnSkip("no_start");
    else reportTurnSkip("lockdown");

    if (servoAngle != SERVO_HOME_ANGLE) {
      // Lockdown / no egg: return to level and stay there.
      Serial.println(F("Servo: stopped, returning to level"));
      startServoMove(SERVO_HOME_ANGLE, false);
    }
    return;
  }

  const uint32_t startEpoch = (uint32_t)eggStartDays * 86400UL;
  const uint32_t nowEpoch = (uint32_t)currentUtcEpoch();

  // First valid tick for this batch: adopt the current slot without turning.
  // A fresh batch starts in slot 0; a resume must not repeat the slot it may
  // already have turned before the journal was lost.
  if (!turnScheduleReady) {
    turnLastSlot = smarthatch::turnSlotNumber(startEpoch, nowEpoch);
    turnScheduleReady = true;
    writeTurnJournal();
    Serial.print(F("TURN,SKIP,resume,slot="));
    Serial.println(turnLastSlot);
    return;
  }

  uint32_t day = 0;
  uint32_t slot = 0;
  const smarthatch::TurnDecision decision = smarthatch::turnDecision(
      startEpoch, nowEpoch, turnLastSlot, egg.lockdownDay, day, slot);

  if (decision == smarthatch::TurnDecision::NotDue) return;
  if (decision == smarthatch::TurnDecision::Lockdown) {
    reportTurnSkip("lockdown");
    return;
  }
  if (decision == smarthatch::TurnDecision::BeforeStart) {
    reportTurnSkip("before_start");
    return;
  }

  // A new 4-hour slot is due. Record it before moving, so a reset during the
  // movement cannot repeat this slot.
  turnLastSlot = slot;
  if (!writeTurnJournal()) {
    Serial.println(F("TURN,FAIL,journal"));
  }
  pendingTurnDay = day;
  pendingTurnSlot = slot;

  // Alternate the tilt by slot parity so a reboot keeps the same A/B phase.
  const byte target = (slot % 2 == 1) ? SERVO_ANGLE_B : SERVO_ANGLE_A;
  Serial.print(F("Servo: turning eggs day "));
  Serial.print(day);
  Serial.print(F(" slot "));
  Serial.println(slot);
  startServoMove(target, true);
}


// ============================================================
// UART TO ESP32
// ============================================================

void sendNum(Stream &s, const char* key, float v, bool last = false) {
  s.print("\""); s.print(key); s.print("\":");
  if (isnan(v)) s.print("null"); else s.print(v);
  if (!last) s.print(",");
}

// Sends {"t1":..,"h1":..} to the ESP32. Skipped while the sensor is failing.
void sendReadingToEsp() {
  if (isnan(lastTemperature) || isnan(lastHumidity)) return;

  espSerial.print(F("{"));
  sendNum(espSerial, "t1", lastTemperature);
  sendNum(espSerial, "h1", lastHumidity, true);
  espSerial.println(F("}"));
}

// EVT,COMPLETE,<EGG>,<DAY>   (resent until the ESP32 answers ACK,COMPLETE)
void sendCompleteEvent() {
  espSerial.print(F("EVT,COMPLETE,"));
  espSerial.print(egg.name);
  espSerial.print(',');
  espSerial.println(incubationDay);
  Serial.println(F("Completion event sent to ESP32"));
}

// Lines from the ESP32:
//   RTC,YYYY,M,D,H,M,S
//   RTCERR,NOT_FOUND | RTCERR,NOT_RUNNING
//   EGG,<NAME>,YYYY,M,D | EGG,NONE
//   ACK,COMPLETE
void handleEspLine(char* line) {

  // CFG has its own strict parser: 12 tokens, CRC, no strtok/atoi.
  if (strncmp(line, "CFG,", 4) == 0) {
    handleCfgLine(line);
    return;
  }

  char* tok = strtok(line, ",");
  if (tok == NULL) return;

  if (strcmp(tok, "RTC") == 0) {

    int v[6];
    for (byte i = 0; i < 6; i++) {
      tok = strtok(NULL, ",");
      if (tok == NULL) return;
      v[i] = atoi(tok);
    }

    // Reject out-of-range values (corrupted line)
    if (!validDate(v[0], v[1], v[2]) ||
        v[3] < 0 || v[3] > 23 || v[4] < 0 || v[4] > 59 ||
        v[5] < 0 || v[5] > 59) return;

    rtcEpoch = (unsigned long)daysFromCivil(v[0], v[1], v[2]) * 86400UL +
               v[3] * 3600UL + v[4] * 60UL + v[5];
    rtcSyncMillis = millis();
    lastRtcRxTime = rtcSyncMillis;

    if (!rtcEverSynced) {
      Serial.print(F("RTC synced: "));
      Serial.print(v[0]); Serial.print('-');
      Serial.print(v[1]); Serial.print('-');
      Serial.print(v[2]); Serial.print(' ');
      Serial.print(v[3]); Serial.print(':');
      Serial.println(v[4]);
    }
    rtcEverSynced = true;
    rtcStatus = RTC_OK;
  }

  else if (strcmp(tok, "RTCERR") == 0) {

    tok = strtok(NULL, ",");
    if (tok == NULL) return;

    if (strcmp(tok, "NOT_FOUND") == 0) {
      rtcStatus = RTC_NOT_FOUND;
      Serial.println(F("RTC ERROR (from ESP32): DS1307 not found"));
    }
    else if (strcmp(tok, "NOT_RUNNING") == 0) {
      rtcStatus = RTC_NOT_RUNNING;
      Serial.println(F("RTC ERROR (from ESP32): DS1307 not running - set the time"));
    }
    lastRtcRxTime = millis();
  }

  else if (strcmp(tok, "EGG") == 0) {

    char* name = strtok(NULL, ",");
    if (name == NULL) return;

    if (strcasecmp(name, "NONE") == 0) {
      clearEgg();
      return;
    }

    int v[3];
    for (byte i = 0; i < 3; i++) {
      tok = strtok(NULL, ",");
      if (tok == NULL) return;
      v[i] = atoi(tok);
    }

    int idx = findEgg(name);
    if (idx < 0) {
      Serial.print(F("EGG rejected, unknown type: "));
      Serial.println(name);
      return;
    }
    if (!validDate(v[0], v[1], v[2])) {
      Serial.println(F("EGG rejected, bad start date"));
      return;
    }

    setEgg((byte)idx, v[0], (byte)v[1], (byte)v[2]);
  }

  else if (strcmp(tok, "ACK") == 0) {

    tok = strtok(NULL, ",");
    if (tok == NULL) return;

    if (strcmp(tok, "COMPLETE") == 0 && eggSelected && incubationComplete && !saved.notified) {
      saved.notified = 1;
      EEPROM.put(0, saved);
      Serial.println(F("Completion notification confirmed by ESP32"));
    }
  }
}

// Non-blocking: reads only what has already arrived
void readEspSerial() {

  while (espSerial.available()) {

    char c = espSerial.read();

    if (c == '\n') {
      if (!rxOverflow) {
        rxBuf[rxLen] = 0;
        if (rxLen > 0) handleEspLine(rxBuf);
      }
      rxLen = 0;
      rxOverflow = false;
    }
    else if (c != '\r') {
      if (rxLen < sizeof(rxBuf) - 1) rxBuf[rxLen++] = c;
      else rxOverflow = true;   // discard the whole line, not a partial one
    }
  }
}

// true when an RTC line arrived within the last 30 seconds
bool rtcIsFresh() {
  return rtcStatus == RTC_OK && (millis() - lastRtcRxTime) < RTC_STALE_TIME;
}


// ============================================================
// LCD
// ============================================================

void showStageLine() {

  char b[17];

  if (!eggSelected) snprintf(b, sizeof(b), "No egg selected");
  else if (!stageKnown) snprintf(b, sizeof(b), "%s D?", egg.name);
  else if (incubationComplete) snprintf(b, sizeof(b), "%s DONE D%d", egg.name, incubationDay);
  else if (inLockdown) snprintf(b, sizeof(b), "%s D%d LOCK", egg.name, incubationDay);
  else snprintf(b, sizeof(b), "%s D%d/%d", egg.name, incubationDay, egg.totalDays);

  byte len = strlen(b);
  while (len < 16) b[len++] = ' ';
  b[16] = 0;

  lcd.setCursor(0, 1);
  lcd.print(b);
}

void showReadingLine() {
  lcd.setCursor(0, 0);
  lcd.print(F("T:"));
  lcd.print(lastTemperature, 1);
  lcd.print((char)223);
  lcd.print(F("C H:"));
  lcd.print(lastHumidity, 0);
  lcd.print(F("%  "));
}


// ============================================================
// SENSOR
// ============================================================

void enterSensorFault() {

  if (sensorFault) return;   // already handled, do not spam

  sensorFault = true;
  lastTemperature = NAN;
  lastHumidity = NAN;
  buzzerFaultAlarm = true;

  // Confirmed sensor fault: switch controlled loads OFF unless a bench
  // override is enabled. The existing retry threshold is handled by readSensor().
  if (FAULT_KEEP_BULB_HUMIDIFIER_ON) {
    relayON(INCUBATOR_BULB_RELAY_PIN);
    incubatorBulbIsON = true;
  } else {
    relayOFF(INCUBATOR_BULB_RELAY_PIN);
    incubatorBulbIsON = false;
  }

  if (FAULT_KEEP_BULB_HUMIDIFIER_ON || FORCE_HUMIDIFIER_FAN_ON) {
    humidifierRelaysOn();
    humidifierIsON = true;
  } else {
    humidifierRelaysOff();
    humidifierIsON = false;
  }

  if (FORCE_HUMIDIFIER_FAN_ON) {
    relayON(INCUBATOR_FAN_RELAY_PIN);
    fanIsON = true;
  } else {
    relayOFF(INCUBATOR_FAN_RELAY_PIN);
    fanIsON = false;
  }

  Serial.println(F("--------------------------------"));
  Serial.println(F("ERROR: Failed to read DHT22!"));
  if (FORCE_HUMIDIFIER_FAN_ON)
    Serial.println(F("Bulb, Humidifiers, Fan: ON (bench override) - SENSOR ERROR"));
  else if (FAULT_KEEP_BULB_HUMIDIFIER_ON)
    Serial.println(F("Bulb, Humidifiers: ON (bench override), Fan: OFF - SENSOR ERROR"));
  else
    Serial.println(F("Bulb, Fan, Humidifiers: OFF - SENSOR ERROR"));
  Serial.println(F("Check sensor wiring."));
  Serial.println(F("--------------------------------"));

  lcd.clear();
  lcd.setCursor(0, 0);
  lcd.print(F("DHT22 ERROR!"));
  lcd.setCursor(0, 1);
  lcd.print(F("Check Sensor"));
}

void controlHumidifier() {

  if (FORCE_HUMIDIFIER_FAN_ON) {
    if (!humidifierIsON) {
      humidifierRelaysOn();
      humidifierIsON = true;
    }
    return;
  }

  // Relays were already switched off by enterSensorFault().
  if (sensorFault || isnan(lastHumidity)) return;

  float low = humLowNow();
  float high = humHighNow();

  if (!humidifierIsON) {
    if (lastHumidity < low) {
      humidifierRelaysOn();
      humidifierIsON = true;
      Serial.print(F("Humidifier: ON - humidity "));
      Serial.print(lastHumidity, 1);
      Serial.print(F(" % (below "));
      Serial.print(low, 0);
      Serial.println(F(" %)"));
    }
  }
  else {
    if (lastHumidity >= high) {
      humidifierRelaysOff();
      humidifierIsON = false;
      Serial.print(F("Humidifier: OFF - humidity "));
      Serial.print(lastHumidity, 1);
      Serial.print(F(" % (reached "));
      Serial.print(high, 0);
      Serial.println(F(" %)"));
    }
  }
}

void controlFan() {

  if (FORCE_HUMIDIFIER_FAN_ON) {
    if (!fanIsON) {
      relayON(INCUBATOR_FAN_RELAY_PIN);
      fanIsON = true;
    }
    return;
  }

  if (sensorFault || isnan(lastTemperature) || isnan(lastHumidity)) return;

  float humTop = humHighNow();

  bool tooHot = lastTemperature >= egg.tempOff + FAN_TEMP_ABOVE_OFF;
  bool tooHumid = lastHumidity > humTop + FAN_HUM_ABOVE_BAND;
  bool cooledDown = lastTemperature <= egg.tempOff;
  bool dryEnough = lastHumidity <= humTop + FAN_HUM_CLEAR;

  if (!fanIsON) {
    if (tooHot || tooHumid) {
      relayON(INCUBATOR_FAN_RELAY_PIN);
      fanIsON = true;
      Serial.println(tooHot ? F("Fan: ON - too hot") : F("Fan: ON - too humid"));
    }
  }
  else {
    if (cooledDown && dryEnough) {
      relayOFF(INCUBATOR_FAN_RELAY_PIN);
      fanIsON = false;
      Serial.println(F("Fan: OFF - back in range"));
    }
  }
}

void controlCompletion(unsigned long now) {

  if (!stageKnown || !incubationComplete) return;
  if (saved.notified) return;

  // Buzzer: once per completion
  if (!completionBuzzed) {
    completionBuzzed = true;
    buzzerDoneAlarm = true;
    buzzerDoneStart = now;
    Serial.println(F("INCUBATION COMPLETE - buzzer ON"));
  }

  // Notification: repeat until the ESP32 confirms it
  if (!eventSentOnce || now - lastEventSend >= EVENT_RESEND_INTERVAL) {
    eventSentOnce = true;
    lastEventSend = now;
    sendCompleteEvent();
  }
}

void printStatus() {

  Serial.println(F("--------------------------------"));

  Serial.print(F("Temperature: "));
  Serial.print(lastTemperature);
  Serial.println(F(" C"));

  Serial.print(F("Humidity: "));
  Serial.print(lastHumidity);
  Serial.println(F(" %"));

  Serial.print(F("Bulb: "));
  Serial.print(incubatorBulbIsON ? F("ON") : F("OFF"));
  Serial.print(F("  Fan: "));
  Serial.print(fanIsON ? F("ON") : F("OFF"));
  Serial.print(F("  Humidifier: "));
  Serial.println(humidifierIsON ? F("ON") : F("OFF"));

  if (!eggSelected) {
    Serial.println(F("Egg: none selected (default limits, servo stopped)"));
  } else {
    Serial.print(F("Egg: "));
    Serial.print(egg.name);
    if (stageKnown) {
      Serial.print(F(" day "));
      Serial.print(incubationDay);
      Serial.print('/');
      Serial.print(egg.totalDays);
      Serial.print(inLockdown ? F(" lockdown") : F(" turning"));
      Serial.print(F(", humidity band "));
      Serial.print(humLowNow(), 0);
      Serial.print('-');
      Serial.print(humHighNow(), 0);
      Serial.println(F(" %"));
      if (!rtcIsFresh()) Serial.println(F("(RTC not fresh - day is estimated)"));
    } else {
      Serial.println(F(" - day unknown"));
    }
  }

  Serial.println(F("--------------------------------"));
}

// Handles one valid reading: temperature control + dependent outputs.
void applyReading(float temperature, float humidity) {

  if (sensorFault) {
    Serial.println(F("DHT22 recovered"));
    lcd.clear();
  }
  sensorFault = false;
  buzzerFaultAlarm = false;
  lastTemperature = temperature;
  lastHumidity = humidity;

  // Two-threshold bulb control from the egg profile
  if (temperature <= egg.tempOn) {
    relayON(INCUBATOR_BULB_RELAY_PIN);
    incubatorBulbIsON = true;
  }
  else if (temperature >= egg.tempOff) {
    relayOFF(INCUBATOR_BULB_RELAY_PIN);
    incubatorBulbIsON = false;
  }

  updateStage();
  controlHumidifier();
  controlFan();

  printStatus();
  showReadingLine();
  showStageLine();
}

// One non-blocking attempt per call. A single bad frame is retried after
// 2.1 s; three bad reads in a row are treated as a real sensor fault.
void readSensor() {

  float humidity = NAN;
  float temperature = NAN;

  // The DHT library masks interrupts around its timing-critical section,
  // so the servo timer and SoftwareSerial cannot corrupt the measurement.
  if (dht.read(true)) {
    humidity = dht.readHumidity(false);
    temperature = dht.readTemperature(false, false);
  }

  if (!isfinite(humidity) || !isfinite(temperature)) {
    sensorFails++;
    sensorWait = SENSOR_RETRY_INTERVAL;

    if (sensorFails >= SENSOR_MAX_FAILS) enterSensorFault();
    else Serial.println(F("DHT22 read failed, retrying"));
    return;
  }

  sensorFails = 0;
  sensorWait = SENSOR_INTERVAL;
  applyReading(temperature, humidity);
}


// ============================================================
// SETUP
// ============================================================

void setup() {

  Serial.begin(9600);

  dht.begin();

  lcd.init();
  lcd.backlight();
  lcd.setCursor(0, 0);
  lcd.print(F("SMART HATCH"));
  lcd.setCursor(0, 1);
  lcd.print(F("Starting..."));

  // All relays OFF first. Drive the inactive level before pinMode(OUTPUT):
  // on AVR this enables the pull-up and then drives the same inactive level,
  // so an active-low relay cannot see a low glitch during boot.
  digitalWrite(INCUBATOR_FAN_RELAY_PIN, RELAY_ACTIVE_LOW ? HIGH : LOW);
  digitalWrite(INCUBATOR_HUMIDIFIER_RELAY_PIN, RELAY_ACTIVE_LOW ? HIGH : LOW);
  digitalWrite(INCUBATOR_HUMIDIFIER1_RELAY_PIN, RELAY_ACTIVE_LOW ? HIGH : LOW);
  digitalWrite(INCUBATOR_BULB_RELAY_PIN, RELAY_ACTIVE_LOW ? HIGH : LOW);
  pinMode(INCUBATOR_FAN_RELAY_PIN, OUTPUT);
  pinMode(INCUBATOR_HUMIDIFIER_RELAY_PIN, OUTPUT);
  pinMode(INCUBATOR_HUMIDIFIER1_RELAY_PIN, OUTPUT);
  pinMode(INCUBATOR_BULB_RELAY_PIN, OUTPUT);
  relayOFF(INCUBATOR_FAN_RELAY_PIN);
  relayOFF(INCUBATOR_HUMIDIFIER_RELAY_PIN);
  relayOFF(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
  relayOFF(INCUBATOR_BULB_RELAY_PIN);

  // Bench override: bring the bulb and humidifier ON immediately at boot.
  if (FAULT_KEEP_BULB_HUMIDIFIER_ON) {
    relayON(INCUBATOR_BULB_RELAY_PIN);
    incubatorBulbIsON = true;
    humidifierRelaysOn();
    humidifierIsON = true;
  }

  // Bench override: humidifier and fan ON immediately at boot.
  if (FORCE_HUMIDIFIER_FAN_ON) {
    humidifierRelaysOn();
    humidifierIsON = true;
    relayON(INCUBATOR_FAN_RELAY_PIN);
    fanIsON = true;
  }

  digitalWrite(INCUBATOR_BUZZER_PIN, BUZZER_ACTIVE_HIGH ? LOW : HIGH);
  pinMode(INCUBATOR_BUZZER_PIN, OUTPUT);
  buzzerOFF();

  // Servo to level, then detach until it is needed
  incubatorServo.write(SERVO_HOME_ANGLE);
  incubatorServo.attach(INCUBATOR_SERVO_PIN);
  delay(600);
  incubatorServo.detach();

  espSerial.begin(ESP_BAUD);

  loadEgg();

  delay(2000);   // let the DHT22 settle
  lcd.clear();

  Serial.println(F("================================"));
  Serial.println(F("SMARTHATCH - EGG PROFILE VERSION"));
  Serial.println(F("================================"));
  Serial.println(F("Firmware: uno-1.1.0+esp32-v2-1.1.0"));
  Serial.println(F("DHT22: D2  Fan: D12  Humidifier: D6  Bulb: D10"));
  Serial.println(F("Humidifier 1: D5  Buzzer: D7  Servo: D3"));
  Serial.println(F("ESP32 UART: A0 (RX) / A3 (TX) @ 9600"));
  if (HUMIDIFIER1_ENABLED) Serial.println(F("Humidifier 1 (D5): ENABLED"));
  else Serial.println(F("Humidifier 1 (D5): DISABLED (always OFF)"));
  Serial.println(F("================================"));
}


// ============================================================
// MAIN LOOP
// ============================================================

void loop() {

  unsigned long now = millis();

  // DHT22 (4 s, or 2.1 s while retrying a failed read)
  if (now - previousSensorTime >= sensorWait) {
    previousSensorTime = now;
    readSensor();
  }

  // RTC / egg / ACK lines from the ESP32 (non-blocking)
  readEspSerial();

  // Incubation day and stage
  updateStage();

  // Independent controllers
  controlHumidifier();
  controlFan();
  updateServo(now);
  controlCompletion(now);
  updateBuzzer(now);

  // Latest reading to the ESP32 every 30 seconds
  if (now - previousEspSendTime >= ESP_SEND_INTERVAL) {
    previousEspSendTime = now;
    sendReadingToEsp();
  }
}
