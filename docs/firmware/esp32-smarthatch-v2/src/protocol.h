// Pure SmartHatch UART protocol parsing. No Arduino dependency; the native
// test environment compiles this header directly.
#pragma once

#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "json_flat.h"

// Strict non-negative decimal integer. Rejects empty text, signs, whitespace,
// trailing characters and values outside [minValue, maxValue].
inline bool parseLongStrict(const char *text, long minValue, long maxValue,
                            long &out) {
  if (text == nullptr || *text == '\0') return false;
  for (const char *p = text; *p != '\0'; p++) {
    if (*p < '0' || *p > '9') return false;
  }
  char *end = nullptr;
  const long value = strtol(text, &end, 10);
  if (end == text || end == nullptr || *end != '\0') return false;
  if (value < minValue || value > maxValue) return false;
  out = value;
  return true;
}

struct UnoReading {
  bool isJsonObject = false;
  bool temperatureValid = false;
  bool humidityValid = false;
  float temperatureC = 0.0f;
  float humidityPercent = 0.0f;
};

inline const char *trimLeft(const char *text) {
  if (text == nullptr) return "";
  while (*text == ' ' || *text == '\t') text++;
  return text;
}

inline size_t trimRightLength(const char *text, size_t length) {
  while (length > 0) {
    const char c = text[length - 1];
    if (c != ' ' && c != '\t' && c != '\r' && c != '\n') break;
    length--;
  }
  return length;
}

// Parses the Uno's {"t1":36.80,"h1":55.20}. A null/missing/out-of-range field
// is marked invalid for that field only; the caller emits fault/unavailable
// status instead of dropping the sample.
inline UnoReading parseUnoReading(const char *line) {
  UnoReading reading;
  if (line == nullptr) return reading;

  const char *start = trimLeft(line);
  const size_t length = trimRightLength(start, strlen(start));
  if (length < 2 || start[0] != '{' || start[length - 1] != '}') {
    return reading;
  }

  // Work on a NUL-terminated copy of the trimmed range.
  char buffer[160];
  if (length >= sizeof(buffer)) return reading;
  memcpy(buffer, start, length);
  buffer[length] = '\0';

  reading.isJsonObject = true;
  double temperature = 0.0;
  double humidity = 0.0;
  if (jsonFlatGetDouble(buffer, "t1", temperature) && isfinite(temperature) &&
      temperature >= -20.0 && temperature <= 60.0) {
    reading.temperatureValid = true;
    reading.temperatureC = static_cast<float>(temperature);
  }
  if (jsonFlatGetDouble(buffer, "h1", humidity) && isfinite(humidity) &&
      humidity >= 0.0 && humidity <= 100.0) {
    reading.humidityValid = true;
    reading.humidityPercent = static_cast<float>(humidity);
  }
  return reading;
}

// EVT,COMPLETE,<EGG>,<DAY>
inline bool parseCompletionEvent(const char *line, char *eggName,
                                 size_t nameCapacity, uint16_t &day) {
  if (line == nullptr || nameCapacity == 0) return false;
  if (strncmp(line, "EVT,", 4) != 0) return false;

  const char *p = line + 4;
  const char *comma = strchr(p, ',');
  if (comma == nullptr) return false;
  if (static_cast<size_t>(comma - p) != 8 ||
      strncmp(p, "COMPLETE", 8) != 0) {
    return false;
  }

  const char *name = comma + 1;
  const char *nameEnd = strchr(name, ',');
  if (nameEnd == nullptr) return false;
  const size_t nameLength = static_cast<size_t>(nameEnd - name);
  if (nameLength < 1 || nameLength > 7 || nameLength + 1 > nameCapacity) {
    return false;
  }
  for (size_t i = 0; i < nameLength; i++) {
    const char c = name[i];
    const bool ok = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
                    (c >= '0' && c <= '9');
    if (!ok) return false;
  }
  memcpy(eggName, name, nameLength);
  eggName[nameLength] = '\0';

  long parsedDay = 0;
  if (!parseLongStrict(nameEnd + 1, 1, 250, parsedDay)) return false;
  day = static_cast<uint16_t>(parsedDay);
  return true;
}

// ACK,CFG,<seq>
inline bool parseCfgAck(const char *line, uint16_t &sequence) {
  if (line == nullptr || strncmp(line, "ACK,CFG,", 8) != 0) return false;
  long value = 0;
  if (!parseLongStrict(line + 8, 1, 65535, value)) return false;
  sequence = static_cast<uint16_t>(value);
  return true;
}

// ERR,CFG,<seq>,<CODE>
inline bool parseCfgErr(const char *line, uint16_t &sequence, char *code,
                        size_t codeCapacity) {
  if (line == nullptr || codeCapacity == 0) return false;
  if (strncmp(line, "ERR,CFG,", 8) != 0) return false;

  const char *p = line + 8;
  const char *comma = strchr(p, ',');
  if (comma == nullptr) return false;
  const size_t seqLength = static_cast<size_t>(comma - p);
  if (seqLength == 0 || seqLength >= 8) return false;

  char seqText[8];
  memcpy(seqText, p, seqLength);
  seqText[seqLength] = '\0';
  long value = 0;
  if (!parseLongStrict(seqText, 1, 65535, value)) return false;

  const char *codeStart = comma + 1;
  const size_t codeLength = strlen(codeStart);
  if (codeLength == 0 || codeLength + 1 > codeCapacity) return false;
  for (size_t i = 0; i < codeLength; i++) {
    const char c = codeStart[i];
    const bool ok = (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') ||
                    c == '_';
    if (!ok) return false;
  }
  memcpy(code, codeStart, codeLength);
  code[codeLength] = '\0';
  sequence = static_cast<uint16_t>(value);
  return true;
}
