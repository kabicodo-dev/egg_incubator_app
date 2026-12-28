#pragma once
#include "Arduino.h"
class Servo {
  bool isAttached = false;
 public:
  void write(int angle) { fake::servoWrites.push_back(angle); }
  void attach(byte) { isAttached = true; ++fake::servoAttaches; }
  void detach() { isAttached = false; ++fake::servoDetaches; }
  bool attached() const { return isAttached; }
};
