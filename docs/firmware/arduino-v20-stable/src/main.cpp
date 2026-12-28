#include <Arduino.h>
#include <math.h>
#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include <DHT.h>
#include <Servo.h>            // ADDED: incubator servo (D3)
#include <SoftwareSerial.h>   // ADDED: UART to ESP32 on A0 (RX) / A3 (TX)

// ============================================================
// SMARTHATCH - COMBINED RELAY + DHT22 TEST
// Arduino Uno + 4-Channel Relay + Humidifier Relay
//
// Incubator Fan        : D12 (Active LOW)
// Incubator Humidifier : D6  (Active LOW)
// Incubator Bulb       : D10 (Active LOW)
// DHT22 Sensor         : D2
//
// ADDED:
// Incubator Humidifier 1 : D5 (Active LOW, same cycle as D6)
//                          Kept OFF while HUMIDIFIER1_ENABLED = false
// Incubator Buzzer       : D7
// Incubator Servo        : D3
// ESP32 UART             : A0 = RX (from ESP32 GPIO17)
//                          A3 = TX (to ESP32 GPIO16 via 1k/2k divider)
//
// TEMPERATURE CONTROL:
// 35.5 C or below = Incubator Bulb ON
// 37.8 C or above = Incubator Bulb OFF
// Between thresholds = Maintain previous state
// DHT22 ERROR = Incubator Bulb OFF
//
// HUMIDIFIER:
// ON 20 minutes / OFF 5 minutes
//
// FAN:
// Original immediate ON/OFF and 10-minute interval
// ============================================================


// ---------------- RELAY PINS ----------------

const byte INCUBATOR_FAN_RELAY_PIN = 12;
const byte INCUBATOR_HUMIDIFIER_RELAY_PIN = 6;
const byte INCUBATOR_BULB_RELAY_PIN = 10;

// ADDED: first incubator humidifier relay (relay IN1)
const byte INCUBATOR_HUMIDIFIER1_RELAY_PIN = 5;

// true  = humidifier 1 (D5) follows the cycle
// false = humidifier 1 (D5) stays OFF all the time
const bool HUMIDIFIER1_ENABLED = false;

// Active-LOW relay configuration
#define RELAY_ACTIVE_LOW true


// ---------------- ADDED: BUZZER / SERVO / UART PINS ----------------

const byte INCUBATOR_BUZZER_PIN = 7;
// true  = buzzer sounds when pin is HIGH (typical active buzzer)
// false = buzzer sounds when pin is LOW
#define BUZZER_ACTIVE_HIGH true

const byte INCUBATOR_SERVO_PIN = 3;
// Position the servo is commanded to at boot. attach() makes a servo
// move to its centre, so this is set explicitly. Change if 90 is not
// a safe position for your egg-turning mechanism.
const byte SERVO_HOME_ANGLE = 90;

const byte ESP_RX_PIN = A0;   // Uno receives  <- ESP32 GPIO17 (TX2)
const byte ESP_TX_PIN = A3;   // Uno transmits -> ESP32 GPIO16 (RX2) via divider
const long ESP_BAUD = 9600;   // must match ESP32 Serial2

SoftwareSerial espSerial(ESP_RX_PIN, ESP_TX_PIN);
Servo incubatorServo;


// ---------------- DHT22 SENSOR ----------------

#define DHTPIN 2
#define DHTTYPE DHT22

DHT dht(DHTPIN, DHTTYPE);

// I2C LCD (16 columns x 2 rows, common address 0x27)
LiquidCrystal_I2C lcd(0x27, 16, 2);


// ---------------- TEMPERATURE SETTINGS ----------------

const float BULB_ON_TEMPERATURE = 37.0;
const float BULB_OFF_TEMPERATURE = 39.0;

bool incubatorBulbIsON = false;


// ---------------- HUMIDIFIER TIMING ----------------

const unsigned long HUMIDIFIER_ON_TIME = 1200000UL;
const unsigned long HUMIDIFIER_OFF_TIME = 300000UL;


// ---------------- FAN TIMING ----------------

const unsigned long FAN_OFF_TIME = 600000UL;


// ---------------- SENSOR TIMING ----------------

const unsigned long SENSOR_INTERVAL = 4000UL;


// ---------------- TIMER VARIABLES ----------------

unsigned long previousSensorTime = 0;
unsigned long humidifierStartTime = 0;
unsigned long fanStartTime = 0;

bool humidifierIsON = false;
bool fanPulseCompleted = false;


// ---------------- ADDED: STATE VARIABLES ----------------

// Startup is unvalidated: hold heat and humidification OFF until a valid sample.
bool sensorFault = true;
bool humidifierSafetyOff = true;

// Last good DHT22 reading (NAN until the first good read)
float lastTemperature = NAN;
float lastHumidity = NAN;

// Buzzer (non-blocking)
const unsigned long BUZZER_BEEP_ON_TIME = 200UL;
const unsigned long BUZZER_BEEP_OFF_TIME = 800UL;
bool buzzerIsON = false;
bool buzzerAlarmActive = false;
unsigned long buzzerLastToggle = 0;

// Readings sent to the ESP32 (it forwards them to Supabase)
const unsigned long ESP_SEND_INTERVAL = 30000UL;
unsigned long previousEspSendTime = 0;

// UART receive buffer and RTC data sent by the ESP32
char rxBuf[40];
byte rxLen = 0;

enum RtcStatus : byte { RTC_NO_DATA = 0, RTC_OK, RTC_NOT_FOUND, RTC_NOT_RUNNING };
RtcStatus rtcStatus = RTC_NO_DATA;
int rtcYear = 0;
byte rtcMonth = 0, rtcDay = 0, rtcHour = 0, rtcMinute = 0, rtcSecond = 0;
unsigned long lastRtcRxTime = 0;
const unsigned long RTC_STALE_TIME = 30000UL;   // no RTC line for 30 s = stale


// ============================================================
// RELAY CONTROL FUNCTIONS
// ============================================================

void relayON(byte relayPin) {
  digitalWrite(relayPin, RELAY_ACTIVE_LOW ? LOW : HIGH);
}

void relayOFF(byte relayPin) {
  digitalWrite(relayPin, RELAY_ACTIVE_LOW ? HIGH : LOW);
}

// ADDED: humidifier 1 (D5) turns ON only when HUMIDIFIER1_ENABLED is true
void humidifier1ON() {
  if (HUMIDIFIER1_ENABLED) relayON(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
  else relayOFF(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
}


// ============================================================
// ADDED: BUZZER CONTROL (independent, non-blocking)
// ============================================================

void buzzerON() {
  digitalWrite(INCUBATOR_BUZZER_PIN, BUZZER_ACTIVE_HIGH ? HIGH : LOW);
  buzzerIsON = true;
}

void buzzerOFF() {
  digitalWrite(INCUBATOR_BUZZER_PIN, BUZZER_ACTIVE_HIGH ? LOW : HIGH);
  buzzerIsON = false;
}

// Enable/disable the repeating beep (used for DHT22 sensor failure)
void buzzerAlarm(bool enable) {
  if (enable == buzzerAlarmActive) return;
  buzzerAlarmActive = enable;
  if (enable) {
    buzzerON();
    buzzerLastToggle = millis();
  } else {
    buzzerOFF();
  }
}

// Call every loop(); only acts while the alarm is enabled
void updateBuzzer(unsigned long currentTime) {
  if (!buzzerAlarmActive) return;

  if (buzzerIsON) {
    if (currentTime - buzzerLastToggle >= BUZZER_BEEP_ON_TIME) {
      buzzerOFF();
      buzzerLastToggle = currentTime;
    }
  } else {
    if (currentTime - buzzerLastToggle >= BUZZER_BEEP_OFF_TIME) {
      buzzerON();
      buzzerLastToggle = currentTime;
    }
  }
}


// ============================================================
// ADDED: SERVO (initialised only; no turning schedule)
// ============================================================

// Helper for your own egg-turning logic. Nothing calls it automatically.
void servoMoveTo(byte angle) {
  incubatorServo.write(angle);
}


// ============================================================
// ADDED: HELPERS FOR UART JSON OUTPUT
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


// ============================================================
// ADDED: UART RECEIVE (RTC data from the ESP32)
// ============================================================
// Lines from the ESP32:
//   RTC,YYYY,M,D,H,M,S
//   RTCERR,NOT_FOUND
//   RTCERR,NOT_RUNNING

void print2(int v) {
  if (v < 10) Serial.print('0');
  Serial.print(v);
}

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
    if (v[0] < 2000 || v[0] > 2099 || v[1] < 1 || v[1] > 12 ||
        v[2] < 1 || v[2] > 31 || v[3] < 0 || v[3] > 23 ||
        v[4] < 0 || v[4] > 59 || v[5] < 0 || v[5] > 59) return;

    rtcYear = v[0];
    rtcMonth = v[1];
    rtcDay = v[2];
    rtcHour = v[3];
    rtcMinute = v[4];
    rtcSecond = v[5];
    rtcStatus = RTC_OK;
    lastRtcRxTime = millis();

    Serial.print(F("RTC (from ESP32): "));
    Serial.print(rtcYear); Serial.print('-');
    print2(rtcMonth); Serial.print('-');
    print2(rtcDay); Serial.print(' ');
    print2(rtcHour); Serial.print(':');
    print2(rtcMinute); Serial.print(':');
    print2(rtcSecond);
    Serial.println();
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

// true when a valid RTC time arrived within the last 30 seconds
bool rtcIsFresh() {
  return rtcStatus == RTC_OK && (millis() - lastRtcRxTime) < RTC_STALE_TIME;
}


// ============================================================
// INCUBATOR TEMPERATURE CONTROL
// ============================================================

void readTemperature() {

  // The DHT22 protocol measures pulses in microseconds. The servo library and
  // SoftwareSerial both disable interrupts periodically, which corrupts those
  // measurements and makes every read return NaN. Block interrupts for the
  // duration of the read (about 5 ms) so the timing stays intact.
  noInterrupts();
  float humidity = dht.readHumidity();
  float temperature = dht.readTemperature();
  interrupts();

  // Reject non-finite readings on either sensor channel.
  if (!isfinite(humidity) || !isfinite(temperature)) {

    // ADDED: safety state, alert and humidifier shutdown
    sensorFault = true;
    lastTemperature = NAN;
    lastHumidity = NAN;
    buzzerAlarm(true);
    relayOFF(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
    relayOFF(INCUBATOR_HUMIDIFIER_RELAY_PIN);
    humidifierIsON = false;

    // Shut down heating when the sensor reading fails.
    relayOFF(INCUBATOR_BULB_RELAY_PIN);
    incubatorBulbIsON = false;

    Serial.println(F("--------------------------------"));
    Serial.println(F("ERROR: Failed to read DHT22!"));
    Serial.println(F("Incubator Bulb: OFF - SENSOR ERROR"));
    Serial.println(F("Incubator Humidifiers: OFF - SENSOR ERROR"));
    Serial.println(F("Check sensor wiring."));

    lcd.clear();
    lcd.setCursor(0, 0);
    lcd.print(F("CHICKEN D1/21  "));
    lcd.setCursor(0, 1);
    lcd.print(F("DHT22 ERROR!    "));
    Serial.println(F("--------------------------------"));

    return;
  }

  // ADDED: good reading
  sensorFault = false;
  lastTemperature = temperature;
  lastHumidity = humidity;
  buzzerAlarm(false);

  Serial.println(F("--------------------------------"));

  Serial.print(F("Temperature: "));
  Serial.print(temperature);
  Serial.println(F(" C"));

  Serial.print(F("Humidity: "));
  Serial.print(humidity);
  Serial.println(F(" %"));

  // Display current temperature and humidity on the LCD
  lcd.setCursor(0, 0);
  lcd.print(F("CHICKEN D1/21  "));

  lcd.setCursor(0, 1);
  lcd.print(F("T:"));
  lcd.print(temperature, 1);
  lcd.print(F(" H:"));
  lcd.print(humidity, 1);
  lcd.print(F("   "));


  // Two-threshold temperature control

  if (temperature <= BULB_ON_TEMPERATURE) {

    relayON(INCUBATOR_BULB_RELAY_PIN);
    incubatorBulbIsON = true;

  }

  else if (temperature >= BULB_OFF_TEMPERATURE) {

    relayOFF(INCUBATOR_BULB_RELAY_PIN);
    incubatorBulbIsON = false;

  }


  if (incubatorBulbIsON) {
    Serial.println(F("Incubator Bulb: ON"));
  }

  else {
    Serial.println(F("Incubator Bulb: OFF"));
  }

  Serial.println(F("--------------------------------"));
}


// ============================================================
// HUMIDIFIER AUTOMATIC TIMING
// ============================================================

void controlHumidifier(unsigned long currentTime) {

  // ADDED: safety shutdown while the DHT22 is failing
  if (sensorFault) {

    if (!humidifierSafetyOff) {
      relayOFF(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
      relayOFF(INCUBATOR_HUMIDIFIER_RELAY_PIN);
      humidifierSafetyOff = true;
    }
    return;
  }

  // First valid sample / sensor recovered: restart the cycle with the ON phase.
  if (humidifierSafetyOff) {

    humidifierSafetyOff = false;

    humidifier1ON();                                  // CHANGED
    relayON(INCUBATOR_HUMIDIFIER_RELAY_PIN);

    humidifierIsON = true;
    humidifierStartTime = currentTime;

    Serial.println(F("Incubator Humidifiers: ON (sensor recovered)"));
  }

  if (humidifierIsON) {

    if (currentTime - humidifierStartTime >=
        HUMIDIFIER_ON_TIME) {

      relayOFF(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
      relayOFF(INCUBATOR_HUMIDIFIER_RELAY_PIN);

      humidifierIsON = false;
      humidifierStartTime = currentTime;

      Serial.println(F("Incubator Humidifier: OFF"));
      Serial.println(F("OFF duration: 1 minutes"));
    }

  }

  else {

    if (currentTime - humidifierStartTime >=
        HUMIDIFIER_OFF_TIME) {

      humidifier1ON();                                // CHANGED
      relayON(INCUBATOR_HUMIDIFIER_RELAY_PIN);

      humidifierIsON = true;
      humidifierStartTime = currentTime;

      Serial.println(F("Incubator Humidifier: ON"));
      Serial.println(F("ON duration: 20 minutes"));
    }

  }
}


// ============================================================
// INCUBATOR FAN CONTROL
// ============================================================

void controlFan(unsigned long currentTime) {

  // Original behavior:
  // Fan turns ON and then immediately turns OFF.

  if (!fanPulseCompleted) {

    relayON(INCUBATOR_FAN_RELAY_PIN);
    Serial.println(F("Incubator Fan: ON"));

    relayOFF(INCUBATOR_FAN_RELAY_PIN);
    Serial.println(F("Incubator Fan: OFF"));

    fanPulseCompleted = true;
    fanStartTime = currentTime;
  }

  // Repeat after 10 minutes

  if (currentTime - fanStartTime >= FAN_OFF_TIME) {

    fanPulseCompleted = false;
  }
}


// ============================================================
// SETUP
// ============================================================

void setup() {

  // Preload inactive relay levels before OUTPUT and any peripheral delays.
  // This avoids an active-low output glitch when the AVR changes pin mode.
  relayOFF(INCUBATOR_FAN_RELAY_PIN);
  relayOFF(INCUBATOR_HUMIDIFIER_RELAY_PIN);
  relayOFF(INCUBATOR_HUMIDIFIER1_RELAY_PIN);
  relayOFF(INCUBATOR_BULB_RELAY_PIN);
  pinMode(INCUBATOR_FAN_RELAY_PIN, OUTPUT);
  pinMode(INCUBATOR_HUMIDIFIER_RELAY_PIN, OUTPUT);
  pinMode(INCUBATOR_HUMIDIFIER1_RELAY_PIN, OUTPUT);
  pinMode(INCUBATOR_BULB_RELAY_PIN, OUTPUT);

  Serial.begin(9600);

  // Initialize DHT22
  dht.begin();

  // Initialize I2C LCD
  lcd.init();
  lcd.backlight();
  lcd.setCursor(0, 0);
  lcd.print(F("CHICKEN D1/21  "));
  lcd.setCursor(0, 1);
  lcd.print(F("Starting...    "));
  delay(2000);
  lcd.clear();

  // ADDED: buzzer
  pinMode(INCUBATOR_BUZZER_PIN, OUTPUT);
  buzzerOFF();

  // ADDED: servo
  incubatorServo.attach(INCUBATOR_SERVO_PIN);
  incubatorServo.write(SERVO_HOME_ANGLE);

  // ADDED: UART to ESP32
  espSerial.begin(ESP_BAUD);

  delay(2000);

  // Humidifiers stay OFF until controlHumidifier() sees a valid sensor sample.

  Serial.println(F("================================"));
  Serial.println(F("SMARTHATCH COMBINED TEST"));
  Serial.println(F("================================"));

  Serial.println(F("DHT22 Sensor: D2"));
  Serial.println(F("Incubator Fan: D12"));
  Serial.println(F("Incubator Humidifier 1: D5"));
  Serial.println(F("Incubator Humidifier: D6"));
  Serial.println(F("Incubator Bulb: D10"));
  Serial.println(F("Incubator Buzzer: D7"));
  Serial.println(F("Incubator Servo: D3"));
  Serial.println(F("ESP32 UART: A0 (RX) / A3 (TX) @ 9600"));

  Serial.println(F("--------------------------------"));
  Serial.println(F("Bulb ON: 37.0 C or below"));
  Serial.println(F("Bulb OFF: 39.0 C or above"));
  Serial.println(F("Between thresholds: Maintain state"));
  Serial.println(F("Sensor Failure: Bulb OFF"));

  Serial.println(F("--------------------------------"));
  Serial.println(F("Humidifier: ON 20 min / OFF 5 min"));
  Serial.println(HUMIDIFIER1_ENABLED ? "Humidifier 1 (D5): ENABLED" : "Humidifier 1 (D5): DISABLED (always OFF)");
  Serial.println(F("Fan: Original timing preserved"));

  Serial.println(F("================================"));
}


// ============================================================
// MAIN LOOP
// ============================================================

void loop() {

  unsigned long currentTime = millis();

  // Read DHT22 every 2 seconds
  if (currentTime - previousSensorTime >= SENSOR_INTERVAL) {

    previousSensorTime = currentTime;

    readTemperature();
  }

  // Control humidifier independently
  controlHumidifier(currentTime);

  // Control fan independently
  controlFan(currentTime);

  // ADDED: buzzer beeping (only while sensor alarm is active)
  updateBuzzer(currentTime);

  // ADDED: read RTC lines from the ESP32 (non-blocking)
  readEspSerial();

  // ADDED: send latest reading to the ESP32 every 30 seconds
  if (currentTime - previousEspSendTime >= ESP_SEND_INTERVAL) {

    previousEspSendTime = currentTime;

    sendReadingToEsp();
  }
}
