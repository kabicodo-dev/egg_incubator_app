import 'package:flutter/material.dart';

import '../services/supabase_service.dart';
import '../theme/app_theme.dart';

/// Per-channel state stored by the cloud reading row. These are not derived
/// from numeric ranges and must never be replaced by an invented value.
enum CloudSensorStatus { valid, fault, unavailable, unknown }

/// Trust in the controller clock that produced `measured_at`.
enum CloudClockStatus { synced, unsynced, unknown }

/// Server-owned freshness classification for a reading.
///
/// This is returned by the `latest_reading` RPC. The app must display it as-is
/// and must not recalculate the 2-minute threshold from timestamps on the phone.
enum CloudFreshnessState { fresh, stale, unknown }

/// One batch-scoped cloud sensor report.
///
/// [measuredAt] is the acquisition time stored with the row. [receivedAt] is
/// the server receipt time and is shown separately; it is never substituted
/// for a missing measurement time.
class CloudReadingSnapshot {
  const CloudReadingSnapshot({
    required this.temperatureC,
    required this.humidityPercent,
    required this.temperatureStatus,
    required this.humidityStatus,
    required this.measuredAt,
    required this.receivedAt,
    required this.clockStatus,
    this.freshnessState = CloudFreshnessState.unknown,
    this.freshnessReason,
    this.freshnessCheckedAt,
  });

  factory CloudReadingSnapshot.fromRow(Map<String, dynamic> row) {
    return CloudReadingSnapshot(
      temperatureC: _asDouble(row['temperature_c']),
      humidityPercent: _asDouble(row['humidity_percent']),
      temperatureStatus: _parseSensorStatus(row['temperature_status']),
      humidityStatus: _parseSensorStatus(row['humidity_status']),
      measuredAt: _parseUtc(row['measured_at']),
      receivedAt: _parseUtc(row['received_at']),
      clockStatus: _parseClockStatus(row['clock_status']),
      freshnessState: _parseFreshness(row['freshness_state']),
      freshnessReason: _asTrimmedString(row['freshness_reason']),
      freshnessCheckedAt: _parseUtc(row['freshness_checked_at']),
    );
  }

  final double? temperatureC;
  final double? humidityPercent;
  final CloudSensorStatus temperatureStatus;
  final CloudSensorStatus humidityStatus;
  final DateTime? measuredAt;
  final DateTime? receivedAt;
  final CloudClockStatus clockStatus;
  final CloudFreshnessState freshnessState;
  final String? freshnessReason;
  final DateTime? freshnessCheckedAt;

  String get temperatureText =>
      _channelText(temperatureStatus, temperatureC, '°C');

  String get humidityText => _channelText(humidityStatus, humidityPercent, '%');

  String get clockLabel => switch (clockStatus) {
    CloudClockStatus.synced => 'Clock synced',
    CloudClockStatus.unsynced => 'Clock not synced',
    CloudClockStatus.unknown => 'Clock status unknown',
  };

  String get freshnessLabel => switch (freshnessState) {
    CloudFreshnessState.fresh => 'Reading fresh',
    CloudFreshnessState.stale => 'Reading stale',
    CloudFreshnessState.unknown => 'Freshness unknown',
  };

  /// Farmer-facing translation of the server's reason code. The app does not
  /// derive freshness itself; unknown reason codes stay visible as-is.
  String? get freshnessDetail {
    final reason = freshnessReason;
    if (reason == null || reason.isEmpty) return null;
    return switch (reason) {
      'older_than_threshold' => 'Outside the allowed freshness window.',
      'no_measured_at' => 'No measurement time was supplied.',
      'clock_unsynced' => 'The device clock was not synced.',
      'future_measured_at' => 'Measurement time is ahead of server time.',
      _ => 'Reason: $reason',
    };
  }

  /// Clearly labelled age from the best actual timestamp, without declaring a
  /// freshness threshold. A measurement time is used only while the row says
  /// the clock is synced; otherwise the server receipt time is the fallback.
  String ageLabel(DateTime now) {
    final usableMeasuredAt = clockStatus == CloudClockStatus.synced
        ? measuredAt
        : null;
    final reference = usableMeasuredAt ?? receivedAt;
    final usesMeasured = usableMeasuredAt != null;
    if (reference == null) {
      return usesMeasured
          ? 'Last reading time unavailable'
          : 'Last report time unavailable';
    }
    final age = now.toUtc().difference(reference.toUtc());
    if (age.isNegative) {
      return usesMeasured
          ? 'Last reading time is after the phone clock'
          : 'Last report time is after the phone clock';
    }
    final prefix = usesMeasured ? 'Last reading' : 'Last report received';
    return '$prefix ${_formatAge(age)}';
  }

  static String _channelText(
    CloudSensorStatus status,
    double? value,
    String unit,
  ) {
    switch (status) {
      case CloudSensorStatus.fault:
        return 'Sensor fault';
      case CloudSensorStatus.unavailable:
        return 'Sensor unavailable';
      case CloudSensorStatus.unknown:
        return 'Status unknown';
      case CloudSensorStatus.valid:
        if (value == null || !value.isFinite) return 'Reading unavailable';
        return '${value.toStringAsFixed(1)} $unit';
    }
  }

  static CloudSensorStatus _parseSensorStatus(Object? value) {
    return switch ('${value ?? ''}'.trim().toLowerCase()) {
      'valid' => CloudSensorStatus.valid,
      'fault' => CloudSensorStatus.fault,
      'unavailable' => CloudSensorStatus.unavailable,
      _ => CloudSensorStatus.unknown,
    };
  }

  static CloudClockStatus _parseClockStatus(Object? value) {
    return switch ('${value ?? ''}'.trim().toLowerCase()) {
      'synced' => CloudClockStatus.synced,
      'unsynced' => CloudClockStatus.unsynced,
      _ => CloudClockStatus.unknown,
    };
  }

  static CloudFreshnessState _parseFreshness(Object? value) {
    return switch ('${value ?? ''}'.trim().toLowerCase()) {
      'fresh' => CloudFreshnessState.fresh,
      'stale' => CloudFreshnessState.stale,
      _ => CloudFreshnessState.unknown,
    };
  }

  static String? _asTrimmedString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static DateTime? _parseUtc(Object? value) {
    if (value is DateTime) return value.toUtc();
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }

  static double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static String _formatAge(Duration age) {
    if (age.inMinutes < 1) return 'just now';
    final days = age.inDays;
    final hours = age.inHours % 24;
    final minutes = age.inMinutes % 60;
    if (days > 0) {
      return hours > 0 ? '$days d $hours h ago' : '$days d ago';
    }
    if (age.inHours > 0) {
      return minutes > 0
          ? '${age.inHours} h $minutes min ago'
          : '${age.inHours} h ago';
    }
    return '${age.inMinutes} min ago';
  }

  static String formatTimestamp(DateTime value) {
    final pht = value.toUtc().add(const Duration(hours: 8));
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = pht.hour % 12 == 0 ? 12 : pht.hour % 12;
    final minute = pht.minute.toString().padLeft(2, '0');
    return '${pht.day} ${months[pht.month - 1]} ${pht.year} · '
        '$hour:$minute ${pht.hour < 12 ? 'AM' : 'PM'} PHT';
  }
}

/// Farmer-facing cloud monitoring readout. It shows only batch-scoped cloud
/// rows and never falls back to local controller/serial telemetry.
class CloudMonitoringReadings extends StatelessWidget {
  const CloudMonitoringReadings({
    super.key,
    required this.reading,
    required this.loading,
    required this.failed,
    required this.now,
    this.signedOut = false,
  });

  final CloudReadingSnapshot? reading;
  final bool loading;
  final bool failed;
  final DateTime now;

  /// A cloud read was refused because there is no signed-in, verified account.
  /// This is never reported as a service or sensor failure.
  final bool signedOut;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Container(
        key: const ValueKey('cloud-loading'),
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.borderWarm),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Checking cloud readings…')),
          ],
        ),
      );
    }
    if (signedOut) {
      return const _CloudStateCard(
        key: ValueKey('cloud-read-signed-out'),
        icon: Icons.lock_outline,
        color: AppColors.textSecondary,
        title: 'Sign in to see cloud readings',
        message:
            'Cloud readings are linked to the signed-in account with a '
            'verified email. This is not a sensor fault.',
      );
    }
    if (failed) {
      return const _CloudStateCard(
        key: ValueKey('cloud-read-failed'),
        icon: Icons.cloud_off_outlined,
        color: AppColors.warning,
        title: 'Cloud readings unavailable',
        message:
            'Cloud readings could not be read. No sensor values are shown. '
            'This is not a sensor fault.',
      );
    }
    final value = reading;
    if (value == null) {
      return const _CloudStateCard(
        key: ValueKey('cloud-no-readings'),
        icon: Icons.cloud_off_outlined,
        color: AppColors.textSecondary,
        title: 'No readings received yet',
        message:
            'This batch has no cloud sensor readings. No temperature or '
            'humidity values are shown.',
      );
    }
    return _CloudReadingCard(reading: value, now: now);
  }
}

/// One observed state of [CloudMonitoringSection].
///
/// It exists so a caller can present the very snapshot this section already
/// loaded instead of issuing a second read.
typedef CloudMonitoringView = ({
  CloudReadingSnapshot? reading,
  bool loading,
  bool failed,
  bool signedOut,
});

/// Loads one batch-scoped cloud row exactly once. There is deliberately no
/// automatic retry: a failed read stays a failed read until the screen is
/// rebuilt, so stale data can never appear fresh by retrying.
class CloudMonitoringSection extends StatefulWidget {
  const CloudMonitoringSection({
    super.key,
    required this.service,
    required this.sessionId,
    this.now,
    this.onStateChanged,
  });

  final SupabaseService service;
  final int sessionId;
  final DateTime Function()? now;

  /// Reports the state produced by this section's single read. Callers must
  /// read the outcome from here; they must not call `getLatestReading` again.
  final ValueChanged<CloudMonitoringView>? onStateChanged;

  @override
  State<CloudMonitoringSection> createState() => _CloudMonitoringSectionState();
}

class _CloudMonitoringSectionState extends State<CloudMonitoringSection> {
  CloudReadingSnapshot? _reading;
  bool _loading = true;
  bool _failed = false;
  bool _signedOut = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final row = await widget.service.getLatestReading(
        sessionId: widget.sessionId,
      );
      if (!mounted) return;
      setState(() {
        _reading = row == null ? null : CloudReadingSnapshot.fromRow(row);
        _failed = false;
        _signedOut = false;
        _loading = false;
      });
    } on CloudReadingsSignedOutException {
      if (!mounted) return;
      setState(() {
        _reading = null;
        _failed = false;
        _signedOut = true;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reading = null;
        _failed = true;
        _signedOut = false;
        _loading = false;
      });
    }
    if (mounted) _publishState();
  }

  /// Hands the settled state to the caller. This never triggers another read;
  /// it only lets the screen present the same snapshot elsewhere.
  void _publishState() {
    widget.onStateChanged?.call((
      reading: _reading,
      loading: _loading,
      failed: _failed,
      signedOut: _signedOut,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return CloudMonitoringReadings(
      reading: _reading,
      loading: _loading,
      failed: _failed,
      signedOut: _signedOut,
      now: widget.now?.call() ?? DateTime.now(),
    );
  }
}

class _CloudStateCard extends StatelessWidget {
  const _CloudStateCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color == AppColors.textSecondary
                        ? AppColors.textPrimary
                        : color,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CloudReadingCard extends StatelessWidget {
  const _CloudReadingCard({required this.reading, required this.now});

  final CloudReadingSnapshot reading;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('cloud-monitoring-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.cloud_outlined,
                size: 20,
                color: AppColors.primaryDark,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cloud monitoring',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Readings uploaded for this batch. They do not confirm that the '
            'incubator is running.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final temperature = _ChannelTile(
                label: 'Temperature',
                value: reading.temperatureText,
                status: reading.temperatureStatus,
                valueKey: 'cloud-temperature-value',
                icon: Icons.thermostat_outlined,
              );
              final humidity = _ChannelTile(
                label: 'Humidity',
                value: reading.humidityText,
                status: reading.humidityStatus,
                valueKey: 'cloud-humidity-value',
                icon: Icons.water_drop_outlined,
              );
              if (constraints.maxWidth < 320 ||
                  MediaQuery.textScalerOf(context).scale(14) > 21) {
                return Column(
                  children: [temperature, const SizedBox(height: 8), humidity],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: temperature),
                  const SizedBox(width: 8),
                  Expanded(child: humidity),
                ],
              );
            },
          ),
          const Divider(height: 28, color: AppColors.borderWarm),
          if (reading.measuredAt != null)
            _TimeLine(
              icon: Icons.schedule,
              label: 'Measured',
              value: CloudReadingSnapshot.formatTimestamp(reading.measuredAt!),
              valueKey: 'cloud-measured-time',
            )
          else
            const _TimeLine(
              icon: Icons.schedule,
              label: 'Measured',
              value: 'Measurement time unavailable',
              valueKey: 'cloud-measured-unavailable',
            ),
          const SizedBox(height: 8),
          if (reading.receivedAt != null)
            _TimeLine(
              icon: Icons.cloud_download_outlined,
              label: 'Received',
              value: CloudReadingSnapshot.formatTimestamp(reading.receivedAt!),
              valueKey: 'cloud-received-time',
            ),
          const SizedBox(height: 8),
          _TimeLine(
            icon: reading.clockStatus == CloudClockStatus.synced
                ? Icons.lock_clock
                : Icons.lock_open_outlined,
            label: 'Clock',
            value: reading.clockLabel,
            valueKey: 'cloud-clock-status',
          ),
          const SizedBox(height: 12),
          _FreshnessLine(reading: reading),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.history,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    reading.ageLabel(now),
                    key: const ValueKey('cloud-reading-age'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FreshnessLine extends StatelessWidget {
  const _FreshnessLine({required this.reading});

  final CloudReadingSnapshot reading;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (reading.freshnessState) {
      CloudFreshnessState.fresh => (
        Icons.verified_outlined,
        AppColors.success,
      ),
      CloudFreshnessState.stale => (
        Icons.warning_amber_outlined,
        AppColors.warning,
      ),
      CloudFreshnessState.unknown => (
        Icons.help_outline,
        AppColors.textSecondary,
      ),
    };
    final detail = reading.freshnessDetail;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reading.freshnessLabel,
                  key: const ValueKey('cloud-freshness-state'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    key: const ValueKey('cloud-freshness-reason'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.label,
    required this.value,
    required this.status,
    required this.valueKey,
    required this.icon,
  });

  final String label;
  final String value;
  final CloudSensorStatus status;
  final String valueKey;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final (color, background, border) = switch (status) {
      CloudSensorStatus.fault => (
        AppColors.danger,
        AppColors.danger.withValues(alpha: 0.06),
        AppColors.danger.withValues(alpha: 0.3),
      ),
      CloudSensorStatus.unavailable => (
        AppColors.warning,
        AppColors.warning.withValues(alpha: 0.06),
        AppColors.warning.withValues(alpha: 0.3),
      ),
      CloudSensorStatus.unknown => (
        AppColors.textSecondary,
        AppColors.background,
        AppColors.borderWarm,
      ),
      CloudSensorStatus.valid => (
        AppColors.textPrimary,
        AppColors.background,
        AppColors.borderWarm,
      ),
    };
    final valueStyle = TextStyle(
      fontSize: status == CloudSensorStatus.valid ? 23 : 15,
      fontWeight: FontWeight.w800,
      color: color,
    );
    final statusIcon = switch (status) {
      CloudSensorStatus.valid => icon,
      CloudSensorStatus.fault => Icons.error_outline,
      CloudSensorStatus.unavailable => Icons.sensors_off,
      CloudSensorStatus.unknown => Icons.help_outline,
    };
    return Semantics(
      label: '$label: $value',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(statusIcon, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(value, key: ValueKey(valueKey), style: valueStyle),
          ],
        ),
      ),
    );
  }
}

class _TimeLine extends StatelessWidget {
  const _TimeLine({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final IconData icon;
  final String label;
  final String value;
  final String valueKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.textSecondary),
        const SizedBox(width: 8),
        SizedBox(
          width: 74,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            key: ValueKey(valueKey),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
