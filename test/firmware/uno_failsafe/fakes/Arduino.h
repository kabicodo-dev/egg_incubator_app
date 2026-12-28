#pragma once

#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iomanip>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>
#include "avr/pgmspace.h"

using byte = uint8_t;
using std::isnan;
using std::isfinite;
constexpr byte LOW = 0, HIGH = 1, INPUT = 0, OUTPUT = 1;
constexpr byte A0 = 14, A3 = 17;
#define F(text) text

namespace fake {
struct PinEvent {
  enum Kind { Write, Mode, Delay } kind;
  unsigned long time;
  int pin;
  int value;
  int latch;
};
// Each variant is one translation unit, so header-local state is intentional.
static unsigned long now = 0;
static std::array<int, 32> values{};
static std::array<int, 32> modes{};
static std::vector<PinEvent> events;
static bool interruptsEnabled = true;
static unsigned int servoAttaches = 0, servoDetaches = 0;
static std::vector<int> servoWrites;
inline void checkPin(int pin) {
  if (pin < 0 || pin >= static_cast<int>(values.size()))
    throw std::runtime_error("fake pin out of range");
}
}

inline unsigned long millis() { return fake::now; }
inline void digitalWrite(byte pin, byte value) {
  fake::checkPin(pin);
  fake::values[pin] = value;
  fake::events.push_back({fake::PinEvent::Write, millis(), pin, value, value});
}
inline void pinMode(byte pin, byte mode) {
  fake::checkPin(pin);
  fake::modes[pin] = mode;
  fake::events.push_back(
      {fake::PinEvent::Mode, millis(), pin, mode, fake::values[pin]});
}
inline int digitalRead(byte pin) {
  fake::checkPin(pin);
  return fake::values[pin];
}
inline void delay(unsigned long duration) {
  fake::events.push_back({fake::PinEvent::Delay, millis(), -1, 0, 0});
  fake::now += duration;
}
inline void noInterrupts() { fake::interruptsEnabled = false; }
inline void interrupts() { fake::interruptsEnabled = true; }

// Only the Print/Stream operations exercised by these two production files.
// Serial is captured memory, never an OS serial port.
class Stream {
 public:
  std::string output;
  void begin(long) {}
  int available() const { return 0; }
  int read() { return -1; }
  void print(const char* value) { output += value; }
  void print(char value) { output += value; }
  void print(unsigned char value) { output += std::to_string(value); }
  void print(signed char value) { output += std::to_string(value); }
  template <typename T> void print(T value) {
    std::ostringstream text;
    text << value;
    output += text.str();
  }
  void print(float value, int digits) {
    std::ostringstream text;
    text << std::fixed << std::setprecision(digits) << value;
    output += text.str();
  }
  void println() { output += '\n'; }
  template <typename T> void println(T value) { print(value); println(); }
};
static Stream Serial;
