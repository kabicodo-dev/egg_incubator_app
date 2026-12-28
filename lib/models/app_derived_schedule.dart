/// A saved app timestamp is scheduling metadata, never proof of physical Start.
///
/// Accepted stored formats:
/// * ISO-8601 with an explicit `Z` or `±HH:MM` offset, e.g.
///   `2026-10-29T15:59:00Z`.
/// * A Supabase/PostgreSQL `timestamp without time zone` value, with a `T` or
///   space separator, seconds and optional 1-6 fractional digits, e.g.
///   `2026-12-09 21:03:23.333346`. An offset-less value is read as a UTC
///   wall-clock instant because Supabase writes `now()`/`start_incubation` in
///   UTC; it is never silently attached to the device's local timezone.
/// * A date-only `YYYY-MM-DD` (the `device-settings` shape), read as 00:00 UTC.
///
/// Day 1 is the UTC calendar date of the start; PHT is display-only. Malformed
/// or future values stay unavailable.
class AppDerivedSchedule {
  const AppDerivedSchedule._(this.day, this.startUtc);

  factory AppDerivedSchedule.fromStoredStart(Object? value, DateTime now) {
    if (value is! String) return const AppDerivedSchedule._(null, null);
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})'
      r'(?:[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?'
      r'(Z|[+-]\d{2}:\d{2})?)?$',
    ).firstMatch(value);
    if (match == null) return const AppDerivedSchedule._(null, null);
    final parts = [
      for (var i = 1; i <= 6; i++) int.parse(match.group(i) ?? '0'),
    ];
    final calendar = DateTime.utc(parts[0], parts[1], parts[2]);
    if (calendar.year != parts[0] ||
        calendar.month != parts[1] ||
        calendar.day != parts[2] ||
        parts[3] > 23 ||
        parts[4] > 59 ||
        parts[5] > 59) {
      return const AppDerivedSchedule._(null, null);
    }
    final fraction = match.group(7);
    var millisecond = 0;
    var microsecond = 0;
    if (fraction != null) {
      final digits = fraction.padRight(6, '0');
      millisecond = int.parse(digits.substring(0, 3));
      microsecond = int.parse(digits.substring(3, 6));
    }
    var start = DateTime.utc(
      parts[0],
      parts[1],
      parts[2],
      parts[3],
      parts[4],
      parts[5],
      millisecond,
      microsecond,
    );
    final zone = match.group(8);
    if (zone != null && zone != 'Z') {
      final offsetHours = int.parse(zone.substring(1, 3));
      final offsetMinutes = int.parse(zone.substring(4, 6));
      if (offsetHours > 23 || offsetMinutes > 59) {
        return const AppDerivedSchedule._(null, null);
      }
      final sign = zone.startsWith('+') ? 1 : -1;
      start = start.subtract(
        Duration(hours: sign * offsetHours, minutes: sign * offsetMinutes),
      );
    }
    if (start.isAfter(now)) {
      return const AppDerivedSchedule._(null, null);
    }
    return AppDerivedSchedule._(
      now.toUtc().difference(start).inSeconds ~/ 86400 + 1,
      start,
    );
  }

  final int? day;

  /// The stored start under the project's UTC convention, or null when the
  /// stored value is missing, malformed, ambiguous in shape or in the future.
  final DateTime? startUtc;

  /// The estimated hatch instant: start + [incubationDays] 24-hour days.
  /// It is an app-derived estimate, not a guarantee or automatic completion.
  DateTime? expectedHatchUtc(int incubationDays) {
    final start = startUtc;
    if (start == null || incubationDays <= 0) return null;
    return start.add(Duration(days: incubationDays));
  }

  String get label =>
      day == null ? 'Schedule unavailable' : 'App-derived · Day $day';
  static const limitation =
      'Based only on the saved app start date; not confirmed physical Start, '
      'Running, turning, lockdown or hatch completion.';
}
