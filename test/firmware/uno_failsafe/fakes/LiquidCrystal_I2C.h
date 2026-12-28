#pragma once
#include "Arduino.h"
class LiquidCrystal_I2C : public Stream {
 public:
  LiquidCrystal_I2C(byte, byte, byte) {}
  void init() {}
  void backlight() {}
  void clear() { output.clear(); }
  void setCursor(byte, byte) {}
};
