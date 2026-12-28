#include <Arduino.h>
#include <WiFi.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>
#include <Wire.h>
#include <RTClib.h>          // "RTClib" by Adafruit (install via Library Manager)

// ============================================================
// SMARTHATCH - ESP32 bridge (egg-profile version)
//
//  - DS1307 RTC on I2C (SDA GPIO21, SCL GPIO22)
//  - UART2 to Arduino Uno (RX2 = GPIO16, TX2 = GPIO17, 9600 baud)
//  - Sends the RTC time to the Uno every 5 seconds
//  - Forwards the Uno's {"t1":..,"h1":..} readings to Supabase
//    table: public.sensor_readings
//
// NEW IN THIS VERSION
//  1. EGG SETTINGS: reads the egg type and Day-1 date from Supabase
//     table public.incubator_settings (row id = 1) every 60 s and sends
//        EGG,CHICKEN,2026,12,8
//     to the Uno every 30 s (the Uno saves it to EEPROM).
//     For bench testing you can also type the same line in the USB
//     Serial Monitor:  EGG,QUAIL,2026,12,8   or   EGG,NONE
//     (with ENABLE_SETTINGS_POLL = 1 the cloud value wins within 60 s)
//  2. COMPLETION EVENT: when the Uno sends  EVT,COMPLETE,<EGG>,<DAY>
//     the ESP32 inserts a row into public.incubator_events and answers
//     ACK,COMPLETE. Your app can notify from that row (Realtime / webhook).
//     The Uno repeats the event every 30 s until it gets the ACK.
//
// FIRST-TIME RTC SETUP (pick one):
//  A) Serial Monitor (115200 baud, newline ending), type:
//        SET,2026,11,23,14,30,00
//  B) Set SET_RTC_FROM_COMPILE_TIME to 1, upload ONCE, then set it
//     back to 0 and upload again.
// ============================================================

// ---- FILL THESE IN ----
// Do not commit this file with real values to a public repository.
const char* WIFI_SSID    = "YOUR_WIFI_NAME";
const char* WIFI_PASS    = "YOUR_WIFI_PASSWORD";
const char* SUPABASE_URL = "https://YOUR-PROJECT.supabase.co";
const char* SUPABASE_KEY = "YOUR_SUPABASE_ANON_KEY";   // anon key ONLY, never service_role
// -----------------------

#define SET_RTC_FROM_COMPILE_TIME 0

// Posts ONE fake reading at boot (0.00/0.00) to prove the cloud path.
#define RUN_CLOUD_SELFTEST 0

// 1 = poll public.incubator_settings for the egg type / start date
// 0 = only use the EGG line typed in the USB Serial Monitor
#define ENABLE_SETTINGS_POLL 1

// ---------------- PINS ----------------
const int RTC_SDA_PIN = 21;
const int RTC_SCL_PIN = 22;
const int UART_RX2_PIN = 16;   // <- Uno A3 (through the 1k/2k divider)
const int UART_TX2_PIN = 17;   // -> Uno A0
const long UART_BAUD = 9600;   // must match the Uno

// ---------------- TIMING ----------------
const unsigned long RTC_SEND_INTERVAL      = 5000UL;
const unsigned long WIFI_RETRY_INTERVAL    = 30000UL;
const unsigned long POST_RETRY_INTERVAL    = 5000UL;
const unsigned long STATUS_INTERVAL        = 10000UL;
const unsigned long SETTINGS_POLL_INTERVAL = 60000UL;
const unsigned long EGG_SEND_INTERVAL      = 30000UL;
const int           HTTP_TIMEOUT_MS        = 8000;

RTC_DS1307 rtc;
bool rtcFound = false;

const char* SUPABASE_TABLE          = "sensor_readings";    // current_temperature, current_humidity, recorded_at
const char* SUPABASE_SETTINGS_TABLE = "incubator_settings"; // id, egg_type, start_date
const char* SUPABASE_EVENTS_TABLE   = "incubator_events";   // event_type, egg_type, incubation_day, message

String insertUrl;
String eventsUrl;
String settingsUrl;
unsigned long lastRtcSend = 0;
unsigned long lastWifiAttempt = 0;
unsigned long lastStatusPrint = 0;
unsigned long lastNoDataWarn = 0;
unsigned long lastSettingsPoll = 0;
bool settingsPolledOnce = false;
unsigned long lastEggSend = 0;
String usbLine;

// Egg line forwarded to the Uno, e.g. "EGG,CHICKEN,2026,12,8"
String eggLine = "";

// Last completion event that Supabase accepted (avoids duplicate rows)
String lastCompleteKey = "";
bool lastCompleteAcked = false;

// ---- DIAGNOSTIC COUNTERS ----
unsigned long bytesFromUno = 0;
unsigned long linesFromUno = 0;
unsigned long goodPayloads = 0;
unsigned long postsOk = 0;
unsigned long postsFailed = 0;

// ---- LAST READING AWAITING A SUCCESSFUL POST ----
String pendingPayload = "";
unsigned long pendingSince = 0;


// ============================================================
// WIFI
// ============================================================

void connectWifi(bool force = false) {
  if (WiFi.status() == WL_CONNECTED) return;
  if (!force && millis() - lastWifiAttempt < WIFI_RETRY_INTERVAL) return;
  lastWifiAttempt = millis();

  Serial.print("Connecting to WiFi");
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 15000) {
    delay(500);
    Serial.print(".");
  }
  if (WiFi.status() == WL_CONNECTED) {
    Serial.print("\nConnected, IP: ");
    Serial.println(WiFi.localIP());
  } else {
    Serial.println("\nWiFi failed, will retry");
  }
}


// ============================================================
// SUPABASE
// ============================================================

// POSTs JSON to any table URL. Returns true only on a 2xx response.
bool postJson(const String& url, const String& json) {
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("POST skipped: no WiFi");
    return false;
  }

  WiFiClientSecure client;
  client.setInsecure();                 // no certificate check (test only)
  HTTPClient http;
  http.setTimeout(HTTP_TIMEOUT_MS);

  if (!http.begin(client, url)) {
    Serial.println("POST failed: http.begin() could not parse the URL");
    return false;
  }

  http.addHeader("apikey", SUPABASE_KEY);
  http.addHeader("Authorization", String("Bearer ") + SUPABASE_KEY);
  http.addHeader("Content-Type", "application/json");
  http.addHeader("Accept", "application/json");
  http.addHeader("Prefer", "return=representation");   // echo the row back

  int code = http.POST(json);
  String body = http.getString();
  http.end();

  Serial.print("POST ");
  Serial.print(json);
  Serial.print(" -> HTTP ");
  Serial.println(code);

  if (code >= 200 && code < 300) {
    postsOk++;
    if (body.length()) Serial.println(body);   // the inserted row
    return true;
  }

  postsFailed++;
  if (body.length()) Serial.println(body);     // the PostgREST error
  return false;
}

bool postReading(const String& json) {
  return postJson(insertUrl, json);
}

// GET a URL. Returns true on HTTP 200 and fills body.
bool httpGet(const String& url, String& body, int& code) {
  body = "";
  code = -1;
  if (WiFi.status() != WL_CONNECTED) return false;

  WiFiClientSecure client;
  client.setInsecure();                 // no certificate check (test only)
  HTTPClient http;
  http.setTimeout(HTTP_TIMEOUT_MS);

  if (!http.begin(client, url)) return false;

  http.addHeader("apikey", SUPABASE_KEY);
  http.addHeader("Authorization", String("Bearer ") + SUPABASE_KEY);
  http.addHeader("Accept", "application/json");

  code = http.GET();
  body = http.getString();
  http.end();
  return code == 200;
}


// Extracts a numeric value that follows "key" in a small JSON line.
// Accepts optional spaces; rejects null/nan/empty.
bool extractNumber(const String& line, const char* key, float& value) {
  int k = line.indexOf(key);
  if (k < 0) return false;

  int colon = line.indexOf(':', k + strlen(key));
  if (colon < 0) return false;

  int end = colon + 1;
  while (end < (int)line.length()) {
    char c = line[end];
    if (c == ',' || c == '}' || c == ' ' || c == '\r' || c == '\n') break;
    end++;
  }

  String v = line.substring(colon + 1, end);
  v.trim();
  if (v.length() == 0) return false;
  if (v.equalsIgnoreCase("null") || v.equalsIgnoreCase("nan")) return false;

  value = v.toFloat();
  return true;
}

// Extracts a quoted string value: "key":"value". Returns false for null.
bool extractString(const String& src, const char* key, String& out) {
  String needle = String("\"") + key + "\"";
  int k = src.indexOf(needle);
  if (k < 0) return false;

  int colon = src.indexOf(':', k + needle.length());
  if (colon < 0) return false;

  int q1 = colon + 1;
  while (q1 < (int)src.length() && src[q1] == ' ') q1++;
  if (q1 >= (int)src.length() || src[q1] != '"') return false;

  int q2 = src.indexOf('"', q1 + 1);
  if (q2 < 0) return false;

  out = src.substring(q1 + 1, q2);
  return true;
}

// Converts the Uno's {"t1":36.80,"h1":55.20} into the table's column names:
// {"current_temperature":36.80,"current_humidity":55.20}
// recorded_at is left out so the database default (now()) fills it in.
bool buildPayload(const String& line, String& out) {
  float temp, hum;
  if (!extractNumber(line, "\"t1\"", temp)) return false;
  if (!extractNumber(line, "\"h1\"", hum)) return false;

  if (hum < 0 || hum > 100 || temp < -40 || temp > 80) return false;   // sanity check

  out = String("{\"current_temperature\":") + String(temp, 2) +
        ",\"current_humidity\":" + String(hum, 2) + "}";
  return true;
}


// ============================================================
// EGG SETTINGS  (Supabase -> ESP32 -> Uno)
// ============================================================

void sendEggToUno(bool force = false) {
  if (eggLine.length() == 0) return;
  if (!force && millis() - lastEggSend < EGG_SEND_INTERVAL) return;
  lastEggSend = millis();

  Serial2.println(eggLine);
  Serial.print("Egg -> Uno: ");
  Serial.println(eggLine);
}

// Reads incubator_settings row id=1: [{"egg_type":"CHICKEN","start_date":"2026-12-08"}]
void pollSettings() {
#if ENABLE_SETTINGS_POLL
  if (WiFi.status() != WL_CONNECTED) return;
  if (settingsPolledOnce && millis() - lastSettingsPoll < SETTINGS_POLL_INTERVAL) return;
  settingsPolledOnce = true;
  lastSettingsPoll = millis();

  String body;
  int code;
  if (!httpGet(settingsUrl, body, code)) {
    Serial.print("[settings] poll failed, HTTP ");
    Serial.print(code);
    Serial.println(" (table missing or no read policy? keeping the last egg)");
    return;
  }

  String type, date;
  if (!extractString(body, "egg_type", type) || !extractString(body, "start_date", date)) {
    Serial.println("[settings] no egg configured yet");
    return;
  }

  type.trim();
  type.toUpperCase();
  date.trim();

  bool nameOk = type.length() >= 1 && type.length() <= 7;
  for (unsigned int i = 0; nameOk && i < type.length(); i++) {
    if (!isalnum((unsigned char)type[i])) nameOk = false;
  }

  // start_date must look like YYYY-MM-DD
  bool dateOk = date.length() >= 10 && date[4] == '-' && date[7] == '-';
  int y = 0, m = 0, d = 0;
  if (dateOk) {
    y = date.substring(0, 4).toInt();
    m = date.substring(5, 7).toInt();
    d = date.substring(8, 10).toInt();
    dateOk = y >= 2000 && y <= 2099 && m >= 1 && m <= 12 && d >= 1 && d <= 31;
  }

  if (!nameOk || !dateOk) {
    Serial.print("[settings] ignored, bad egg_type/start_date: ");
    Serial.println(body);
    return;
  }

  String line = "EGG," + type + "," + String(y) + "," + String(m) + "," + String(d);
  if (line != eggLine) {
    eggLine = line;
    Serial.print("[settings] egg set from Supabase: ");
    Serial.println(eggLine);
    sendEggToUno(true);
  }
#endif
}


// ============================================================
// COMPLETION EVENT  (Uno -> ESP32 -> Supabase)
// ============================================================

// EVT,COMPLETE,<EGG>,<DAY>
void handleUnoEvent(const String& line) {
  int c1 = line.indexOf(',');
  int c2 = (c1 < 0) ? -1 : line.indexOf(',', c1 + 1);
  int c3 = (c2 < 0) ? -1 : line.indexOf(',', c2 + 1);
  if (c1 < 0 || c2 < 0 || c3 < 0) {
    Serial.print("Bad event from Uno, ignored: ");
    Serial.println(line);
    return;
  }

  String type = line.substring(c1 + 1, c2);
  String eggName = line.substring(c2 + 1, c3);
  int day = line.substring(c3 + 1).toInt();

  if (type != "COMPLETE") {
    Serial.print("Unknown event from Uno: ");
    Serial.println(line);
    return;
  }

  // The egg name goes into JSON, so allow letters and digits only.
  bool nameOk = eggName.length() >= 1 && eggName.length() <= 7;
  for (unsigned int i = 0; nameOk && i < eggName.length(); i++) {
    if (!isalnum((unsigned char)eggName[i])) nameOk = false;
  }
  if (!nameOk || day < 1 || day > 250) {
    Serial.print("Bad event values, ignored: ");
    Serial.println(line);
    return;
  }

  String key = eggName + "," + String(day);

  // Already stored: just repeat the ACK (the first ACK may have been lost).
  if (lastCompleteAcked && key == lastCompleteKey) {
    Serial2.println("ACK,COMPLETE");
    return;
  }

  String payload = String("{\"event_type\":\"HATCH_COMPLETE\",\"egg_type\":\"") + eggName +
                   "\",\"incubation_day\":" + String(day) +
                   ",\"message\":\"" + eggName + " incubation complete (day " + String(day) + ")\"}";

  Serial.println("Incubation complete - posting event");
  if (postJson(eventsUrl, payload)) {
    lastCompleteKey = key;
    lastCompleteAcked = true;
    Serial2.println("ACK,COMPLETE");
    Serial.println("Event stored, ACK sent to Uno");
  } else {
    Serial.println("Event POST failed, the Uno will send it again in 30 s");
  }
}


// ============================================================
// RTC
// ============================================================

bool initRtc() {
  Wire.begin(RTC_SDA_PIN, RTC_SCL_PIN);
  if (!rtc.begin(&Wire)) {
    rtcFound = false;
    Serial.println("RTC ERROR: DS1307 not found (check SDA GPIO21, SCL GPIO22, power)");
    return false;
  }
  rtcFound = true;

#if SET_RTC_FROM_COMPILE_TIME
  rtc.adjust(DateTime(F(__DATE__), F(__TIME__)));
  Serial.println("RTC set from compile time. Set SET_RTC_FROM_COMPILE_TIME back to 0 and re-upload.");
#endif

  if (!rtc.isrunning()) {
    Serial.println("RTC WARNING: DS1307 is not running. Set the time (see header).");
  }
  return true;
}

void sendRtcToUno() {
  // Retry init if the RTC was missing at boot or was unplugged
  if (!rtcFound) {
    if (!initRtc()) {
      Serial2.println("RTCERR,NOT_FOUND");
      return;
    }
  }

  Wire.beginTransmission(0x68);
  if (Wire.endTransmission() != 0) {
    rtcFound = false;
    Serial.println("RTC ERROR: DS1307 stopped responding");
    Serial2.println("RTCERR,NOT_FOUND");
    return;
  }

  if (!rtc.isrunning()) {
    Serial.println("RTC ERROR: DS1307 not running");
    Serial2.println("RTCERR,NOT_RUNNING");
    return;
  }

  DateTime now = rtc.now();
  char buf[40];
  snprintf(buf, sizeof(buf), "RTC,%d,%d,%d,%d,%d,%d",
           now.year(), now.month(), now.day(),
           now.hour(), now.minute(), now.second());
  Serial2.println(buf);

  Serial.print("RTC -> Uno: ");
  Serial.println(buf);
}

// USB Serial Monitor commands:
//   SET,YYYY,M,D,H,M,S      set the RTC
//   EGG,<NAME>,YYYY,M,D     select an egg for testing (or EGG,NONE)
void handleUsbCommand(const String& lineIn) {
  String line = lineIn;
  line.toUpperCase();

  if (line.startsWith("EGG,")) {
    eggLine = line;
    Serial.print("Egg set from USB: ");
    Serial.println(eggLine);
    sendEggToUno(true);
    return;
  }

  if (!line.startsWith("SET,")) return;

  int v[6];
  int pos = 4;
  for (int i = 0; i < 6; i++) {
    int comma = line.indexOf(',', pos);
    String part = (comma < 0) ? line.substring(pos) : line.substring(pos, comma);
    if (part.length() == 0) { Serial.println("Format: SET,2026,11,23,14,30,00"); return; }
    v[i] = part.toInt();
    pos = (comma < 0) ? line.length() : comma + 1;
  }

  if (v[0] < 2000 || v[0] > 2099 || v[1] < 1 || v[1] > 12 || v[2] < 1 || v[2] > 31 ||
      v[3] < 0 || v[3] > 23 || v[4] < 0 || v[4] > 59 || v[5] < 0 || v[5] > 59) {
    Serial.println("Invalid date/time. Format: SET,2026,11,23,14,30,00");
    return;
  }

  if (!rtcFound && !initRtc()) {
    Serial.println("Cannot set time: RTC not found.");
    return;
  }

  rtc.adjust(DateTime(v[0], v[1], v[2], v[3], v[4], v[5]));
  Serial.println("RTC time set.");
  sendRtcToUno();
}

void readUsbSerial() {
  while (Serial.available()) {
    char c = Serial.read();
    if (c == '\n') {
      usbLine.trim();
      handleUsbCommand(usbLine);
      usbLine = "";
    } else if (c != '\r' && usbLine.length() < 60) {
      usbLine += c;
    }
  }
}


// ============================================================
// UNO -> ESP32 -> SUPABASE
// ============================================================

// Reads ALL complete lines already waiting, not just one.
void drainUnoSerial() {
  while (Serial2.available()) {
    String line = Serial2.readStringUntil('\n');
    bytesFromUno += line.length() + 1;
    line.trim();
    if (line.length() == 0) continue;

    linesFromUno++;

    if (line.length() > 2 && line.startsWith("{") && line.endsWith("}")) {
      String payload;
      if (!buildPayload(line, payload)) {
        Serial.print("Bad reading from Uno, ignored: ");
        Serial.println(line);
        continue;
      }

      goodPayloads++;
      Serial.print("Uno reading: ");
      Serial.println(line);

      if (WiFi.status() != WL_CONNECTED) {
        pendingPayload = payload;
        pendingSince = millis();
        Serial.println("No WiFi, reading queued for retry");
      } else if (postReading(payload)) {
        pendingPayload = "";
      } else {
        pendingPayload = payload;
        pendingSince = millis();
        Serial.println("POST failed, queued for retry");
      }
    }
    else if (line.startsWith("EVT,")) {
      handleUnoEvent(line);
    }
    else {
      // Not a JSON reading or an event. If this is garbage, suspect baud or wiring.
      Serial.print("Uno (non-reading line): ");
      Serial.println(line);
    }
  }
}

void retryPending() {
  if (pendingPayload.length() == 0) return;
  if (WiFi.status() != WL_CONNECTED) return;
  if (millis() - pendingSince < POST_RETRY_INTERVAL) return;

  pendingSince = millis();
  Serial.print("Retrying queued reading: ");
  Serial.println(pendingPayload);
  if (postReading(pendingPayload)) pendingPayload = "";
}

void printStatus() {
  if (millis() - lastStatusPrint < STATUS_INTERVAL) return;
  lastStatusPrint = millis();

  Serial.print("[status] wifi=");
  Serial.print(WiFi.status() == WL_CONNECTED ? "up" : "down");
  Serial.print(" ip=");
  Serial.print(WiFi.localIP());
  Serial.print(" uno_bytes=");
  Serial.print(bytesFromUno);
  Serial.print(" uno_lines=");
  Serial.print(linesFromUno);
  Serial.print(" good=");
  Serial.print(goodPayloads);
  Serial.print(" posts_ok=");
  Serial.print(postsOk);
  Serial.print(" posts_fail=");
  Serial.print(postsFailed);
  Serial.print(" egg=");
  Serial.println(eggLine.length() ? eggLine : String("none"));

  if (linesFromUno == 0 && millis() > 15000 && millis() - lastNoDataWarn > 30000) {
    lastNoDataWarn = millis();
    Serial.println("[status] WARNING: no data from the Uno yet.");
    Serial.println("[status] Check: common GND, Uno A3 -> 1k -> GPIO16 (2k to GND), ESP32 GPIO17 -> Uno A0.");
  }
}


// ============================================================
// SETUP / LOOP
// ============================================================

void setup() {
  Serial.begin(115200);
  Serial2.begin(UART_BAUD, SERIAL_8N1, UART_RX2_PIN, UART_TX2_PIN);
  Serial2.setTimeout(100);

  insertUrl   = String(SUPABASE_URL) + "/rest/v1/" + SUPABASE_TABLE;
  eventsUrl   = String(SUPABASE_URL) + "/rest/v1/" + SUPABASE_EVENTS_TABLE;
  settingsUrl = String(SUPABASE_URL) + "/rest/v1/" + SUPABASE_SETTINGS_TABLE +
                "?id=eq.1&select=egg_type,start_date";

  Serial.println();
  Serial.println("SMARTHATCH ESP32 bridge (egg-profile version)");
  Serial.print("Readings: ");
  Serial.println(insertUrl);
  Serial.print("Events:   ");
  Serial.println(eventsUrl);
#if ENABLE_SETTINGS_POLL
  Serial.print("Settings: ");
  Serial.println(settingsUrl);
#endif

  initRtc();
  connectWifi(true);

#if RUN_CLOUD_SELFTEST
  if (WiFi.status() == WL_CONNECTED) {
    Serial.println("SELFTEST: posting one reading to Supabase");
    postReading("{\"current_temperature\":0.00,\"current_humidity\":0.00}");
    Serial.println("SELFTEST: done");
  } else {
    Serial.println("SELFTEST: skipped, no WiFi");
  }
#endif
}

void loop() {
  connectWifi();
  readUsbSerial();

  // Send RTC time to the Uno
  if (millis() - lastRtcSend >= RTC_SEND_INTERVAL) {
    lastRtcSend = millis();
    sendRtcToUno();
  }

  // Egg type / start date: Supabase -> Uno
  pollSettings();
  sendEggToUno();

  // Readings and events from the Uno -> Supabase
  drainUnoSerial();

  // Retry a reading that failed while the network was down
  retryPending();

  printStatus();
}
