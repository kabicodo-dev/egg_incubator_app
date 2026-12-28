#pragma once
#include "Arduino.h"
class EEPROMClass {
 public:
  std::array<uint8_t, 1024> ram;
  EEPROMClass() { ram.fill(0xff); }
  template <typename T> T& get(int address, T& result) {
    check<T>(address);
    std::memcpy(&result, ram.data() + address, sizeof(T));
    return result;
  }
  template <typename T> const T& put(int address, const T& value) {
    check<T>(address);
    std::memcpy(ram.data() + address, &value, sizeof(T));
    return value;
  }
 private:
  template <typename T> void check(int address) {
    if (address < 0 || static_cast<size_t>(address) + sizeof(T) > ram.size())
      throw std::runtime_error("fake EEPROM access out of range");
  }
};
inline EEPROMClass EEPROM;
