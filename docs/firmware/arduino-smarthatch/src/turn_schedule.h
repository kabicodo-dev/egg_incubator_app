// Turning schedule for the SmartHatch Uno (Arduino-free, host-testable).
//
// The schedule is anchored to the batch start date, not to boot:
//   * day numbering is the UTC calendar date difference, so Day 1 is the
//     start date and Day N starts at 00:00:00Z of that date;
//   * one movement is due at the start of every 4-hour slot measured from
//     00:00:00Z on the start date (6 turns/day);
//   * turning stops from lockdownDay onward (day >= lockdownDay).
//
// startEpoch must be 00:00:00Z of the EGG line's date:
//   startEpoch = (days since 1970-01-01) * 86400
// nowEpoch is the ESP32 RTC line extrapolated with millis().
#pragma once

#include <stdint.h>

namespace smarthatch {

static constexpr uint32_t kTurnSecondsPerDay = 86400UL;
static constexpr uint32_t kTurnSlotSeconds = 4UL * 3600UL;

enum class TurnDecision : uint8_t {
  BeforeStart = 0,  // now is earlier than the recorded start date
  Lockdown,         // calendar day >= lockdownDay: turning must stop
  NotDue,           // no new 4-hour slot since the last recorded turn
  Turn,             // a new slot is due
};

inline uint32_t turnUtcDayNumber(uint32_t epoch) {
  return epoch / kTurnSecondsPerDay;
}

// Day 1 = the start date. Returns 0 when now is before the start date.
inline uint32_t turnDayNumber(uint32_t startEpoch, uint32_t nowEpoch) {
  if (nowEpoch < startEpoch) return 0;
  return (turnUtcDayNumber(nowEpoch) - turnUtcDayNumber(startEpoch)) + 1;
}

// 0 during the first 4 hours after the start instant.
inline uint32_t turnSlotNumber(uint32_t startEpoch, uint32_t nowEpoch) {
  if (nowEpoch < startEpoch) return 0;
  return (nowEpoch - startEpoch) / kTurnSlotSeconds;
}

inline TurnDecision turnDecision(uint32_t startEpoch, uint32_t nowEpoch,
                                 uint32_t lastTurnedSlot, uint8_t lockdownDay,
                                 uint32_t &dayOut, uint32_t &slotOut) {
  dayOut = turnDayNumber(startEpoch, nowEpoch);
  slotOut = turnSlotNumber(startEpoch, nowEpoch);
  if (nowEpoch < startEpoch) return TurnDecision::BeforeStart;
  if (dayOut >= static_cast<uint32_t>(lockdownDay)) {
    return TurnDecision::Lockdown;
  }
  if (slotOut == 0 || slotOut <= lastTurnedSlot) {
    return TurnDecision::NotDue;
  }
  return TurnDecision::Turn;
}

}  // namespace smarthatch
