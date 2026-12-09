#include <Arduino.h>
#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include <DHT.h>
#include <Servo.h>
#include <SoftwareSerial.h>
#include <EEPROM.h>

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
//   ESP32 -> Uno line:  EGG,CHICKEN,2026,12,8   (type, Day-1 date)
//                       EGG,NONE                (clear the selection)
//   The Uno stores it in EEPROM, so it survives a power cut.
//   Day number = (RTC date - start date) + 1, with the RTC date
//   coming from the ESP32 (RTC,... lines).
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
//   Servo      turns the eggs every SERVO_TURN_INTERVAL until the
//              lockdown day, then returns to level and stops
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

// BENCH OVERRIDE: when the DHT22 fails, keep the bulb and humidifier ON
// instead of switching them OFF. This bypasses the normal fail-safe, so the
// heater/humidifier must be supervised. Set to false to restore fail-safe OFF.
const bool FAULT_KEEP_BULB_HUMIDIFIER_ON = true;

// BENCH OVERRIDE: keep the humidifier (D5/D6) and fan (D12) ON regardless of
// sensor readings. Set to false to restore automatic control.
const bool FORCE_HUMIDIFIER_FAN_ON = true;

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
  { "QUAIL",     17,   14,  37.0, 37.8, 50.0, 55.0, 65.0, 70.0 },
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
const unsigned long SERVO_TURN_INTERVAL = 14400000UL;   // 4 hours
const unsigned long SERVO_STEP_MS = 40UL;               // 1 degree per step = slow, gentle turn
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
bool servoFirstTurnDone = false;
bool servoNextIsB = true;
unsigned long servoLastStep = 0;
unsigned long servoLastTurn = 0;
unsigned long servoDetachAt = 0;

// ESP32 link
unsigned long previousEspSendTime = 0;
char rxBuf[40];
byte rxLen = 0;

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

void activateSaved() {
  selectProfile(saved.index);
  eggStartDays = daysFromCivil(saved.year, saved.month, saved.day);
  eggSelected = true;

  completionBuzzed = false;
  eventSentOnce = false;
  buzzerDoneAlarm = false;
  servoFirstTurnDone = false;
}

void loadEgg() {
  EEPROM.get(0, saved);

  if (saved.magic == EEPROM_MAGIC && saved.index < EGG_COUNT &&
      validDate(saved.year, saved.month, saved.day)) {
    activateSaved();
    Serial.print(F("Egg loaded from EEPROM: "));
    Serial.print(egg.name);
    Serial.print(F(", day 1 = "));
    Serial.print(saved.year); Serial.print('-');
    Serial.print(saved.month); Serial.print('-');
    Serial.println(saved.day);
  } else {
    eggSelected = false;
    selectProfile(0);   // default limits so the bulb still regulates
    saved.magic = 0;
    saved.notified = 0;
    Serial.println(F("No egg selected (waiting for EGG line from ESP32)"));
  }
}

void setEgg(byte index, int y, byte m, byte d) {

  // Same selection again (the ESP32 repeats it every 30 s): nothing to do.
  if (eggSelected && saved.index == index && saved.year == y &&
      saved.month == m && saved.day == d) return;

  saved.magic = EEPROM_MAGIC;
  saved.index = index;
  saved.year = y;
  saved.month = m;
  saved.day = d;
  saved.notified = 0;
  EEPROM.put(0, saved);

  activateSaved();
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
  buzzerDoneAlarm = false;
  Serial.println(F("EGG CLEARED"));
  updateStage();
}


// ============================================================
// INCUBATION DAY / STAGE
// ============================================================

// Uses the last RTC line from the ESP32 plus millis() since then, so the
// day keeps counting if the ESP32 link drops (it does not reset the stage).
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

void startServoMove(byte target) {
  servoTarget = target;
  if (servoAngle == target) return;

  // Set the pulse BEFORE attach(), otherwise the servo jumps to centre.
  incubatorServo.write(servoAngle);
  incubatorServo.attach(INCUBATOR_SERVO_PIN);
  servoMoving = true;
  servoLastStep = millis();
}

void updateServo(unsigned long now) {

  // Move slowly, one degree per step, without blocking the loop.
  if (servoMoving) {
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
      }
    }
    return;
  }

  // Detach when idle: no jitter, no holding current, and the Servo timer
  // interrupt cannot disturb the ESP32 serial link.
  if (incubatorServo.attached() && (long)(now - servoDetachAt) >= 0) {
    incubatorServo.detach();
  }

  bool turningAllowed = stageKnown && !inLockdown;

  if (turningAllowed) {
    if (!servoFirstTurnDone || now - servoLastTurn >= SERVO_TURN_INTERVAL) {
      servoFirstTurnDone = true;
      servoLastTurn = now;
      Serial.println(F("Servo: turning eggs"));
      startServoMove(servoNextIsB ? SERVO_ANGLE_B : SERVO_ANGLE_A);
      servoNextIsB = !servoNextIsB;
    }
  }
  else if (servoAngle != SERVO_HOME_ANGLE) {
    // Lockdown / no egg: return to level and stay there.
    Serial.println(F("Servo: stopped, returning to level"));
    startServoMove(SERVO_HOME_ANGLE);
  }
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
      rxBuf[rxLen] = 0;
      if (rxLen > 0) handleEspLine(rxBuf);
      rxLen = 0;
    }
    else if (c != '\r') {
      if (rxLen < sizeof(rxBuf) - 1) rxBuf[rxLen++] = c;
      else rxLen = 0;   // overflow: discard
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

  // FAIL SAFE: nothing runs without a valid reading, unless a bench override
  // is enabled.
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

  if (isnan(humidity) || isnan(temperature)) {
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

  // All relays OFF first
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
