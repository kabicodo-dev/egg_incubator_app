
// ============================================================
// SMARTHATCH - COMBINED RELAY TEST
// Arduino Uno + 4-Channel Relay + Humidifier Relay
//
// Incubator Fan       : D12 (Active LOW)
// Incubator Humidifier: D6  (Active LOW)
// Brooder Bulb        : D10 (Active LOW) - ALWAYS ON
// ============================================================

const byte INCUBATOR_FAN_RELAY_PIN = 12;
const byte INCUBATOR_HUMIDIFIER_RELAY_PIN = 6;
const byte BROODER_BULB_RELAY_PIN = 10;

// Active-LOW relay configuration
#define RELAY_ACTIVE_LOW true

// Humidifier timing
const unsigned long HUMIDIFIER_ON_TIME = 1200000UL;  // 20 minutes
const unsigned long HUMIDIFIER_OFF_TIME = 300000UL;   // 5 minute

void relayON(byte relayPin) {
  digitalWrite(relayPin, RELAY_ACTIVE_LOW ? LOW : HIGH);
}

void relayOFF(byte relayPin) {
  digitalWrite(relayPin, RELAY_ACTIVE_LOW ? HIGH : LOW);
}

void setup() {
  Serial.begin(9600);

  // Configure relay pins
  pinMode(INCUBATOR_FAN_RELAY_PIN, OUTPUT);
  pinMode(INCUBATOR_HUMIDIFIER_RELAY_PIN, OUTPUT);
  pinMode(BROODER_BULB_RELAY_PIN, OUTPUT);

  // Initially turn all relays OFF
  relayOFF(INCUBATOR_FAN_RELAY_PIN);
  relayOFF(INCUBATOR_HUMIDIFIER_RELAY_PIN);
  relayOFF(BROODER_BULB_RELAY_PIN);

  delay(1000);

  // Humidifier ON initially
  relayON(INCUBATOR_HUMIDIFIER_RELAY_PIN);

  // Brooder bulb ALWAYS ON
  relayON(BROODER_BULB_RELAY_PIN);

  Serial.println("================================");
  Serial.println("SMARTHATCH COMBINED RELAY TEST");
  Serial.println("================================");
  Serial.println("Incubator Fan: Timed ON/OFF");
  Serial.println("Humidifier: ON 20 min / OFF 1 min");
  Serial.println("Brooder Bulb: ON");
  Serial.println("================================");
}

void loop() {

  // ------------------------------------------
  // INCUBATOR FAN ON
  // ------------------------------------------
  relayON(INCUBATOR_FAN_RELAY_PIN);
  Serial.println("Incubator Fan: ON");

  // Run fan for 1 minute
  delay(60000);

  // ------------------------------------------
  // INCUBATOR FAN OFF
  // ------------------------------------------
  relayOFF(INCUBATOR_FAN_RELAY_PIN);
  Serial.println("Incubator Fan: OFF");

  // Fan OFF for 10 minutes
  delay(600000);

  // ------------------------------------------
  // HUMIDIFIER OFF FOR 1 MINUTE
  // ------------------------------------------
  relayOFF(INCUBATOR_HUMIDIFIER_RELAY_PIN);
  Serial.println("Incubator Humidifier: OFF");

  delay(HUMIDIFIER_OFF_TIME);

  // ------------------------------------------
  // HUMIDIFIER ON FOR 20 MINUTES
  // ------------------------------------------
  relayON(INCUBATOR_HUMIDIFIER_RELAY_PIN);
  Serial.println("Incubator Humidifier: ON");

  delay(HUMIDIFIER_ON_TIME);

  // ------------------------------------------
  // MAINTAIN BROODER BULB ON
  // ------------------------------------------
  relayON(BROODER_BULB_RELAY_PIN);
}
