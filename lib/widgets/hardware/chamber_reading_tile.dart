import 'package:flutter/material.dart';

import '../../models/chamber_console_models.dart';
import '../../theme/app_theme.dart';

/// Current/stale/unknown/fault sensor reading tile. Missing telemetry is
/// rendered as a dash with an explicit state badge, never as a target or zero.
class ChamberReadingTile extends StatelessWidget {
  const ChamberReadingTile({
    super.key,
    required this.label,
    required this.reading,
    required this.unit,
    required this.icon,
    this.decimals = 1,
  });

  final String label;
  final ChamberReading reading;
  final String unit;
  final IconData icon;
  final int decimals;

  String get _valueText {
    final value = reading.value;
    if (value == null || !value.isFinite) return '—';
    return '${value.toStringAsFixed(decimals)} $unit';
  }

  @override
  Widget build(BuildContext context) {
    final (statusColor, statusSurface, statusBorder, statusIcon) =
        switch (reading.status) {
          ReadingStatus.current => (
            AppColors.primaryDark,
            AppColors.peach,
            const Color(0xFFE8C27E),
            Icons.sensors_rounded,
          ),
          ReadingStatus.unknown => (
            AppColors.textSecondary,
            const Color(0xFFF4F1EB),
            const Color(0xFFDCD4C8),
            Icons.help_outline_rounded,
          ),
          ReadingStatus.stale => (
            AppColors.warning,
            const Color(0xFFFFF3DA),
            const Color(0xFFE8C27E),
            Icons.update_disabled_rounded,
          ),
          ReadingStatus.fault => (
            AppColors.danger,
            const Color(0xFFFBEBEA),
            const Color(0xFFE8B4B1),
            Icons.error_outline_rounded,
          ),
        };
    final isStaleWithValue =
        reading.status == ReadingStatus.stale && reading.value != null;
    final semantics = '$label: $_valueText, ${reading.status.label}';
    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderWarm),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _valueText,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: isStaleWithValue
                    ? AppColors.textSecondary
                    : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusSurface,
                    borderRadius: BorderRadius.circular(AppRadius.badge),
                    border: Border.all(color: statusBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 12, color: statusColor),
                      const SizedBox(width: 4),
                      Text(
                        reading.status.label,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isStaleWithValue)
                  const Text(
                    'Last reported value — not current',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
