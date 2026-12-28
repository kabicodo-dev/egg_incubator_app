#pragma once
#include "Arduino.h"
#define DHT22 22
namespace fake {
inline bool dhtPresent = true;
inline float temperature = NAN, humidity = NAN;
inline unsigned int dhtReads = 0, temperatureReads = 0, humidityReads = 0;
}
class DHT {
 public:
  DHT(byte, byte) {}
  void begin() {}
  bool read(bool = false) { ++fake::dhtReads; return fake::dhtPresent; }
  float readHumidity(bool = false) {
    ++fake::humidityReads;
    return fake::dhtPresent ? fake::humidity : NAN;
  }
  float readTemperature(bool = false, bool = false) {
    ++fake::temperatureReads;
    return fake::dhtPresent ? fake::temperature : NAN;
  }
};
