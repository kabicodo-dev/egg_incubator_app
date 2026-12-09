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
///
/// Every state paints an **opaque** surface. A translucent tint let the screen
/// content behind the floating pill show through its own text, which made the
/// label unreadable; the surfaces below are the same opaque solids the notice
/// cards use (`FarmerNoticeStyle`), so the pill looks identical over the cream
/// page, a white card or a reading row.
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

  // ── Opaque state surfaces ───────────────────────────────────────────────
  //
  // Every value is fully opaque (alpha 0xFF). A translucent tint let the app
  // content behind the floating pill show through its own label. The surfaces
  // and borders repeat the notice-card tones (`FarmerNoticeStyle`), so a green
  // "Online" here matches a green success notice. Labels keep their existing
  // strong colours; measured WCAG contrast of the primary label on its surface:
  //
  //   Online   #2E7D32 on #F0F7F0 = 4.70:1
  //   Offline  #9A5B00 on #FFF3DA = 4.93:1
  //   Unknown  #5A5A5E on #F4F1EB = 6.09:1
  //
  // (Secondary detail text stays #5A5A5E: 6.30:1 / 6.24:1 / 6.09:1.)
  static const Color _onlineSurface = Color(0xFFF0F7F0);
  static const Color _onlineBorder = Color(0xFFB9D9BA);
  static const Color _offlineSurface = Color(0xFFFFF3DA);
  static const Color _offlineBorder = Color(0xFFE8C27E);
  static const Color _unknownSurface = Color(0xFFF4F1EB);
  static const Color _unknownBorder = Color(0xFFDCD4C8);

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
        _onlineSurface,
        _onlineBorder,
      ),
      HardwareStatusPillState.offline => (
        Icons.sensors_off,
        AppColors.warning,
        _offlineSurface,
        _offlineBorder,
      ),
      HardwareStatusPillState.unknown => (
        Icons.help_outline,
        AppColors.textSecondary,
        _unknownSurface,
        _unknownBorder,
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
              // Lifted past the plain card shadow: the pill floats over live
              // content and its tinted surface sits close to the cream page, so
              // the existing 4% card shadow was not enough to separate them.
              // Same elevation as the floating navigation pill.
              boxShadow: AppShadows.navigationPill,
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
