import 'package:flutter/material.dart';

import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/cloud_monitoring_readings.dart';

/// What the latest batch reading actually proves about the hardware.
///
/// The value is derived only from the server's `freshness_state` for the batch
/// row. It is never derived from a phone-side timer, a local controller/serial
/// connection or a locally computed threshold, so it cannot claim more than the
/// stored reading shows.
enum HardwareStatusPillState {
  /// The server classified the latest reading as fresh.
  online,

  /// The server classified the latest reading as stale.
  offline,

  /// No reading, or the server did not classify the latest one.
  unknown,
}

/// Small floating status pill for the monitoring screen.
///
/// It reports one of three honest states for the batch's cloud reading:
/// `Online` (server says fresh), `Offline` (server says stale) and `Unknown`
/// (no reading, or no server classification). It deliberately says nothing
/// about a physical device, an ESP32 or a Bluetooth link: a fresh reading is
/// the evidence it shows, and nothing stronger.
///
/// Place it as the last child of a [Stack] over the scrolling content; it is
/// safe-area aware and aligns itself to the bottom centre.
class HardwareStatusPill extends StatelessWidget {
  const HardwareStatusPill({
    super.key,
    required this.reading,
    this.loading = false,
    this.unavailable = false,
  });

  /// The batch-scoped reading the screen already loaded through
  /// `getLatestReading`. Null means no server-classified snapshot is held yet.
  final CloudReadingSnapshot? reading;

  /// The cloud read is still in flight. The pill stays neutral.
  final bool loading;

  /// The cloud read failed or was refused for this account. Also neutral, with
  /// its own wording, because a failed read is not a stale sensor.
  final bool unavailable;

  HardwareStatusPillState get state {
    final value = reading;
    if (value == null) return HardwareStatusPillState.unknown;
    return switch (value.freshnessState) {
      CloudFreshnessState.fresh => HardwareStatusPillState.online,
      CloudFreshnessState.stale => HardwareStatusPillState.offline,
      CloudFreshnessState.unknown => HardwareStatusPillState.unknown,
    };
  }

  /// Primary label. Kept to one word so it stays readable when narrow.
  String get label => switch (state) {
    HardwareStatusPillState.online => 'Online',
    HardwareStatusPillState.offline => 'Offline',
    HardwareStatusPillState.unknown => 'Unknown',
  };

  /// Secondary text: the measured time, or an honest statement that there is
  /// nothing to measure yet. It never substitutes receipt time for a missing
  /// measurement time.
  String get detail {
    final value = reading;
    if (value == null) {
      if (loading) return 'checking readings…';
      if (unavailable) return 'readings unavailable';
      return 'no readings yet';
    }
    final measuredAt = value.measuredAt;
    if (measuredAt == null) return 'measured time unavailable';
    return 'measured ${CloudReadingSnapshot.formatTimestamp(measuredAt)}';
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color, background, border) = switch (state) {
      HardwareStatusPillState.online => (
        Icons.sensors,
        AppColors.success,
        AppColors.success.withValues(alpha: 0.10),
        AppColors.success.withValues(alpha: 0.45),
      ),
      HardwareStatusPillState.offline => (
        Icons.sensors_off,
        AppColors.warning,
        AppColors.warning.withValues(alpha: 0.10),
        AppColors.warning.withValues(alpha: 0.45),
      ),
      HardwareStatusPillState.unknown => (
        Icons.help_outline,
        AppColors.textSecondary,
        AppColors.card,
        AppColors.borderWarm,
      ),
    };
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Container(
            key: const ValueKey('hardware-status-pill'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(AppRadius.badge),
              border: Border.all(color: border),
              boxShadow: AppShadows.card,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        key: const ValueKey('hardware-status-pill-label'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                      Text(
                        detail,
                        key: const ValueKey('hardware-status-pill-detail'),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
