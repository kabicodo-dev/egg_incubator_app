'use strict';

// Display estimate only. This does not validate controller Start or clock trust.
const IncubationElapsed = (() => {
  const DAY_MS = 86400000;
  function calculate(start, now = Date.now(), durationDays = 21) {
    const unavailable = reason => ({day: null, elapsedMs: null, progressPercent: null, reason});
    if (typeof start !== 'string') return unavailable('start-unavailable');
    const parts = start.match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d{1,3})?(Z|[+-]\d{2}:\d{2})$/);
    if (!parts) return unavailable('start-invalid');
    const [, year, month, day, hour, minute, second] = parts.map((value, index) => index > 0 && index < 7 ? Number(value) : value);
    const calendar = new Date(0);
    calendar.setUTCFullYear(year, month - 1, day);
    calendar.setUTCHours(0, 0, 0, 0);
    if (calendar.getUTCFullYear() !== year || calendar.getUTCMonth() !== month - 1 || calendar.getUTCDate() !== day || hour > 23 || minute > 59 || second > 59) return unavailable('start-invalid');
    const startMs = Date.parse(start);
    if (!Number.isFinite(startMs)) return unavailable('start-invalid');
    if (typeof now !== 'number' || !Number.isFinite(new Date(now).getTime())) return unavailable('clock-unavailable');
    if (now < startMs) return unavailable('clock-before-start');
    const elapsedMs = now - startMs;
    return {
      day: Math.floor(elapsedMs / DAY_MS) + 1,
      elapsedMs,
      progressPercent: Number.isFinite(durationDays) && durationDays > 0
        ? Math.min(100, elapsedMs / (durationDays * DAY_MS) * 100) : null,
      reason: null
    };
  }
  return Object.freeze({calculate});
})();
