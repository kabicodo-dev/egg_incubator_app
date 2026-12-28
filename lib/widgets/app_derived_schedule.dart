import 'package:flutter/material.dart';
import '../models/app_derived_schedule.dart';

class AppSchedule extends StatelessWidget {
  const AppSchedule({
    super.key,
    required this.storedStart,
    this.now,
    this.incubationDays,
  });
  final Object? storedStart;
  final DateTime? now;

  /// Species/preset duration used only for a clearly labelled app estimate.
  /// A saved per-batch duration can be supplied by the caller.
  final int? incubationDays;

  static String _dateOnly(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)}';
  }

  static String _longDate(DateTime value) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[value.month - 1]} ${value.day}, ${value.year}';
  }

  @override
  Widget build(BuildContext context) {
    final schedule = AppDerivedSchedule.fromStoredStart(
      storedStart,
      now ?? DateTime.now(),
    );
    final start = schedule.startUtc;
    final day = schedule.day;
    final days = incubationDays;
    final hatch = days == null ? null : schedule.expectedHatchUtc(days);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          start == null
              ? 'Saved start date unavailable'
              : 'Saved start: ${_dateOnly(start)}',
          key: const ValueKey('app-derived-schedule'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (day != null)
          Text(
            days == null ? 'App-derived · Day $day' : 'Day $day of $days',
            key: const ValueKey('app-derived-day'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        if (hatch != null)
          Text(
            'Expected hatch: ${_longDate(hatch)} (UTC estimate)',
            key: const ValueKey('app-derived-hatch'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        const SizedBox(height: 2),
        Text(
          day == null
              ? 'The incubation day needs a confirmed start time.'
              : 'App-derived estimate from the saved start; not confirmed '
                    'physical Start or hatch completion.',
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}
