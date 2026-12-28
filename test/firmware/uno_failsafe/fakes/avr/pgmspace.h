#pragma once
#include <cstdint>
#include <cstring>
#include <cctype>

#define PROGMEM
#define PSTR(text) text
#define memcpy_P std::memcpy

inline int fake_strcasecmp(const char* left, const char* right) {
  while (*left && *right) {
    const int a = std::tolower(static_cast<unsigned char>(*left++));
    const int b = std::tolower(static_cast<unsigned char>(*right++));
    if (a != b) return a - b;
  }
  return static_cast<unsigned char>(*left) - static_cast<unsigned char>(*right);
}
#ifdef strcasecmp
#undef strcasecmp
#endif
#define strcasecmp fake_strcasecmp
#define strcasecmp_P fake_strcasecmp

// AVR words/dwords are 16/32 bits, NOT host unsigned int/long.
// memcpy also avoids unaligned or strict-aliasing violations on host machines.
inline uint8_t pgm_read_byte(const void* p) {
  uint8_t result; std::memcpy(&result, p, sizeof(result)); return result;
}
inline uint16_t pgm_read_word(const void* p) {
  uint16_t result; std::memcpy(&result, p, sizeof(result)); return result;
}
inline uint32_t pgm_read_dword(const void* p) {
  uint32_t result; std::memcpy(&result, p, sizeof(result)); return result;
}
inline float pgm_read_float(const void* p) {
  float result; std::memcpy(&result, p, sizeof(result)); return result;
}
