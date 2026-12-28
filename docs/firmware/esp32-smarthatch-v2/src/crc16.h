// CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF, no reflection, no final xor).
// Shared by the ESP32 CFG sender and the native parser tests. Arduino-free.
#pragma once

#include <stddef.h>
#include <stdint.h>
#include <string.h>

inline uint16_t crc16CcittFalse(const uint8_t *data, size_t length) {
  uint16_t crc = 0xFFFF;
  if (data == nullptr) return crc;
  for (size_t i = 0; i < length; i++) {
    crc ^= static_cast<uint16_t>(data[i]) << 8;
    for (uint8_t bit = 0; bit < 8; bit++) {
      if (crc & 0x8000) {
        crc = static_cast<uint16_t>((crc << 1) ^ 0x1021);
      } else {
        crc = static_cast<uint16_t>(crc << 1);
      }
    }
  }
  return crc;
}

inline uint16_t crc16CcittFalse(const char *text) {
  if (text == nullptr) return 0xFFFF;
  return crc16CcittFalse(reinterpret_cast<const uint8_t *>(text), strlen(text));
}
