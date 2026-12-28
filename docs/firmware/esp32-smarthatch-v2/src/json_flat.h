// Minimal flat-JSON reader for the SmartHatch device-settings response and the
// Uno's {"t1":..,"h1":..} line. Deliberately small: the server contract is one
// flat object of scalars, so a full JSON library would add flash and another
// dependency. Unknown keys are ignored; malformed input is reported as missing
// rather than guessed at. Arduino-free so it can be tested on the host.
#pragma once

#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum class JsonFlatType : uint8_t {
  Missing = 0,
  String,
  Number,
  Bool,
  Null,
  Other,
};

struct JsonFlatValue {
  JsonFlatType type = JsonFlatType::Missing;
  const char *text = nullptr;  // inside the quotes for a string
  size_t length = 0;
  double number = 0.0;
  bool boolean = false;
};

namespace jsonflat_detail {

inline bool isSpace(char c) {
  return c == ' ' || c == '\t' || c == '\r' || c == '\n';
}

inline const char *skipSpace(const char *p) {
  while (p != nullptr && *p != '\0' && isSpace(*p)) p++;
  return p;
}

// p points at the opening quote. Returns the character after the closing quote.
inline const char *skipString(const char *p) {
  if (p == nullptr || *p != '"') return nullptr;
  p++;
  while (*p != '\0') {
    if (*p == '\\') {
      p++;
      if (*p == '\0') return nullptr;
      p++;
      continue;
    }
    if (*p == '"') return p + 1;
    p++;
  }
  return nullptr;
}

// Skip any value. Handles strings, nested objects/arrays and primitives.
inline const char *skipValue(const char *p) {
  p = skipSpace(p);
  if (p == nullptr || *p == '\0') return nullptr;
  if (*p == '"') return skipString(p);
  if (*p == '{' || *p == '[') {
    int depth = 0;
    bool inString = false;
    bool escaped = false;
    for (; *p != '\0'; p++) {
      const char c = *p;
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (c == '\\') {
          escaped = true;
        } else if (c == '"') {
          inString = false;
        }
        continue;
      }
      if (c == '"') {
        inString = true;
      } else if (c == '{' || c == '[') {
        depth++;
      } else if (c == '}' || c == ']') {
        depth--;
        if (depth == 0) return p + 1;
      }
    }
    return nullptr;
  }
  while (*p != '\0' && *p != ',' && *p != '}' && *p != ']') p++;
  return p;
}

}  // namespace jsonflat_detail

// Find a top-level key in a flat JSON object. `out.text` points into `json`.
inline bool jsonFlatFind(const char *json, const char *key, JsonFlatValue &out) {
  out = JsonFlatValue();
  if (json == nullptr || key == nullptr) return false;

  const char *p = jsonflat_detail::skipSpace(json);
  if (*p != '{') return false;
  p++;

  for (;;) {
    p = jsonflat_detail::skipSpace(p);
    if (*p == '}') return false;
    if (*p != '"') return false;

    const char *keyStart = p + 1;
    const char *keyEnd = jsonflat_detail::skipString(p);
    if (keyEnd == nullptr) return false;
    const size_t keyLength = static_cast<size_t>(keyEnd - 1 - keyStart);

    p = jsonflat_detail::skipSpace(keyEnd);
    if (*p != ':') return false;
    p++;

    const char *valueStart = jsonflat_detail::skipSpace(p);
    const bool match =
        strlen(key) == keyLength && strncmp(key, keyStart, keyLength) == 0;

    if (match) {
      out.text = valueStart;
      if (*valueStart == '"') {
        const char *valueEnd = jsonflat_detail::skipString(valueStart);
        if (valueEnd == nullptr) return false;
        out.type = JsonFlatType::String;
        out.text = valueStart + 1;
        out.length = static_cast<size_t>(valueEnd - 1 - (valueStart + 1));
      } else if (*valueStart == 't' && strncmp(valueStart, "true", 4) == 0) {
        out.type = JsonFlatType::Bool;
        out.boolean = true;
        out.length = 4;
      } else if (*valueStart == 'f' && strncmp(valueStart, "false", 5) == 0) {
        out.type = JsonFlatType::Bool;
        out.boolean = false;
        out.length = 5;
      } else if (*valueStart == 'n' && strncmp(valueStart, "null", 4) == 0) {
        out.type = JsonFlatType::Null;
        out.length = 4;
      } else if (*valueStart == '{' || *valueStart == '[') {
        out.type = JsonFlatType::Other;
      } else {
        char *end = nullptr;
        const double number = strtod(valueStart, &end);
        if (end == valueStart) return false;
        out.type = JsonFlatType::Number;
        out.number = number;
        out.length = static_cast<size_t>(end - valueStart);
      }
      return true;
    }

    const char *next = jsonflat_detail::skipValue(valueStart);
    if (next == nullptr) return false;
    p = jsonflat_detail::skipSpace(next);
    if (*p == ',') {
      p++;
      continue;
    }
    if (*p == '}') return false;
    return false;
  }
}

inline bool jsonFlatGetDouble(const char *json, const char *key, double &out) {
  JsonFlatValue value;
  if (!jsonFlatFind(json, key, value) || value.type != JsonFlatType::Number) {
    return false;
  }
  if (!isfinite(value.number)) return false;
  out = value.number;
  return true;
}

inline bool jsonFlatGetLong(const char *json, const char *key, long &out) {
  JsonFlatValue value;
  if (!jsonFlatFind(json, key, value) || value.type != JsonFlatType::Number) {
    return false;
  }
  if (!isfinite(value.number)) return false;
  if (value.number < -9007199254740991.0 ||
      value.number > 9007199254740991.0) {
    return false;
  }
  if (floor(value.number) != value.number) return false;
  out = static_cast<long>(value.number);
  return true;
}

inline bool jsonFlatGetBool(const char *json, const char *key, bool &out) {
  JsonFlatValue value;
  if (!jsonFlatFind(json, key, value) || value.type != JsonFlatType::Bool) {
    return false;
  }
  out = value.boolean;
  return true;
}

// Copy a string value, decoding the standard short escapes. \uXXXX is not
// needed by the SmartHatch contract; it becomes '?' rather than failing.
inline bool jsonFlatGetString(const char *json, const char *key, char *out,
                              size_t capacity) {
  JsonFlatValue value;
  if (out == nullptr || capacity == 0) return false;
  if (!jsonFlatFind(json, key, value) || value.type != JsonFlatType::String) {
    return false;
  }

  size_t written = 0;
  for (size_t i = 0; i < value.length && written + 1 < capacity; i++) {
    char c = value.text[i];
    if (c == '\\' && i + 1 < value.length) {
      const char escape = value.text[++i];
      switch (escape) {
        case '"': c = '"'; break;
        case '\\': c = '\\'; break;
        case '/': c = '/'; break;
        case 'b': c = '\b'; break;
        case 'f': c = '\f'; break;
        case 'n': c = '\n'; break;
        case 'r': c = '\r'; break;
        case 't': c = '\t'; break;
        case 'u':
          if (i + 4 < value.length) {
            i += 4;
            c = '?';
          } else {
            return false;
          }
          break;
        default: c = '?'; break;
      }
    }
    out[written++] = c;
  }
  out[written] = '\0';
  return true;
}

// Accept either a JSON string or an integral number (the batch id may be
// rendered as "123" or 123 depending on the server build).
inline bool jsonFlatGetStringOrIntegral(const char *json, const char *key,
                                        char *out, size_t capacity) {
  if (out == nullptr || capacity == 0) return false;
  JsonFlatValue value;
  if (!jsonFlatFind(json, key, value)) return false;
  if (value.type == JsonFlatType::String) {
    return jsonFlatGetString(json, key, out, capacity);
  }
  if (value.type != JsonFlatType::Number) return false;
  if (!isfinite(value.number) || floor(value.number) != value.number) {
    return false;
  }
  const long long number = static_cast<long long>(value.number);
  snprintf(out, capacity, "%lld", number);
  return true;
}
