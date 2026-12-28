import 'dart:async';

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

  /// Compact clock time for the "Updated ..." affordance. It describes when
  /// the app last asked the server, not when the sensor measured anything.
  static String formatClockTime(DateTime value) {
    final pht = value.toUtc().add(const Duration(hours: 8));
    final hour = pht.hour % 12 == 0 ? 12 : pht.hour % 12;
    final minute = pht.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${pht.hour < 12 ? 'AM' : 'PM'} PHT';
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
    this.onRefresh,
    this.refreshing = false,
    this.updatedAt,
  });

  final CloudReadingSnapshot? reading;
  final bool loading;
  final bool failed;
  final DateTime now;

  /// A cloud read was refused because there is no signed-in, verified account.
  /// This is never reported as a service or sensor failure.
  final bool signedOut;

  /// Asks for a newer cloud row. Null keeps the card read-only.
  final VoidCallback? onRefresh;

  /// True while a refresh this card triggered is still in flight.
  final bool refreshing;

  /// When this card last completed a successful server read. This is the app's
  /// check time, never a measurement time.
  final DateTime? updatedAt;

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
    return _CloudReadingCard(
      reading: value,
      now: now,
      onRefresh: onRefresh,
      refreshing: refreshing,
      updatedAt: updatedAt,
    );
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

/// Loads one batch-scoped cloud row on mount, re-reads it every 60 seconds
/// while the section is mounted and the app is visible, and re-reads once on
/// app resume.
///
/// A periodic refresh is a new read, not a retry of the previous one: every
/// row carries the server's own freshness classification. A failed read is
/// shown as failed with no sensor values; it never falls back to an older row
/// on the phone.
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

  /// Reports every settled state produced by this section, including the
  /// states produced by periodic and resume refreshes. Callers must read the
  /// outcome from here; they must not call `getLatestReading` again.
  final ValueChanged<CloudMonitoringView>? onStateChanged;

  @override
  State<CloudMonitoringSection> createState() => _CloudMonitoringSectionState();
}

class _CloudMonitoringSectionState extends State<CloudMonitoringSection>
    with WidgetsBindingObserver {
  /// Re-read cadence while the section is mounted and visible. The timer is
  /// cancelled on pause and on dispose; there is no background polling.
  static const refreshInterval = Duration(seconds: 60);

  CloudReadingSnapshot? _reading;
  bool _loading = true;
  bool _failed = false;
  bool _signedOut = false;
  bool _refreshing = false;
  bool _inFlight = false;
  bool _appVisible = true;
  int _request = 0;
  DateTime? _lastCheckedAt;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimer();
    _load();
  }

  @override
  void didUpdateWidget(covariant CloudMonitoringSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The service instance is not part of the identity: screens such as the
    // Active batch build it from a getter, so comparing it would restart the
    // load on every parent rebuild. Subsequent reads use the current service.
    if (oldWidget.sessionId == widget.sessionId) return;
    // A different batch must never inherit the previous row. A result still in
    // flight for the old session is discarded by [_request].
    _request++;
    _inFlight = false;
    _reading = null;
    _failed = false;
    _signedOut = false;
    _refreshing = false;
    _lastCheckedAt = null;
    _loading = true;
    _startTimer();
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _appVisible = true;
      _startTimer();
      // One immediate re-read on return. A read already in flight is not
      // duplicated.
      _load();
      return;
    }
    // Paused, hidden, inactive or detached: stop the cadence instead of
    // polling in the background.
    _appVisible = false;
    _stopTimer();
  }

  @override
  void dispose() {
    _request++;
    _stopTimer();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _startTimer() {
    _stopTimer();
    if (!mounted || !_appVisible) return;
    _timer = Timer.periodic(refreshInterval, (_) => _load());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  /// One server read. Reads never overlap: a tick that arrives while a read is
  /// in flight is skipped rather than queued.
  Future<void> _load() async {
    if (!mounted || _inFlight) return;
    final request = ++_request;
    _inFlight = true;
    // Only a first load replaces the card with the full loading state. A
    // refresh keeps the settled card visible and shows the small spinner.
    if (!_loading) {
      setState(() => _refreshing = true);
    }
    CloudReadingSnapshot? reading;
    var failed = false;
    var signedOut = false;
    try {
      final row = await widget.service.getLatestReading(
        sessionId: widget.sessionId,
      );
      reading = row == null ? null : CloudReadingSnapshot.fromRow(row);
    } on CloudReadingsSignedOutException {
      signedOut = true;
    } catch (_) {
      failed = true;
    }
    if (request == _request) _inFlight = false;
    // A result that arrives after unmount, or after the batch changed, is
    // ignored.
    if (!mounted || request != _request) return;
    setState(() {
      _reading = failed || signedOut ? null : reading;
      _failed = failed;
      _signedOut = signedOut;
      _loading = false;
      _refreshing = false;
      if (!failed && !signedOut) {
        _lastCheckedAt = widget.now?.call() ?? DateTime.now();
      }
    });
    _publishState();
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
      onRefresh: _load,
      refreshing: _refreshing,
      updatedAt: _lastCheckedAt,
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
  const _CloudReadingCard({
    required this.reading,
    required this.now,
    this.onRefresh,
    this.refreshing = false,
    this.updatedAt,
  });

  final CloudReadingSnapshot reading;
  final DateTime now;
  final VoidCallback? onRefresh;
  final bool refreshing;
  final DateTime? updatedAt;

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
          const SizedBox(height: 12),
          _RefreshAffordance(
            updatedAt: updatedAt,
            refreshing: refreshing,
            onRefresh: onRefresh,
          ),
        ],
      ),
    );
  }
}

/// Subtle "Updated ..." + Refresh control. It reports when this app last
/// completed a server read; it is not a liveness indicator for the sensor.
class _RefreshAffordance extends StatelessWidget {
  const _RefreshAffordance({
    required this.updatedAt,
    required this.refreshing,
    required this.onRefresh,
  });

  final DateTime? updatedAt;
  final bool refreshing;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final updated = updatedAt;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        if (updated != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.update,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Updated ${CloudReadingSnapshot.formatClockTime(updated)}',
                  key: const ValueKey('cloud-updated-at'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        TextButton.icon(
          key: const ValueKey('cloud-refresh'),
          onPressed: refreshing ? null : onRefresh,
          icon: refreshing
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh, size: 16),
          label: const Text('Refresh'),
          style: TextButton.styleFrom(
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    );
  }
}

class _FreshnessLine extends StatelessWidget {
  const _FreshnessLine({required this.reading});

  final CloudReadingSnapshot reading;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (reading.freshnessState) {
      CloudFreshnessState.fresh => (Icons.verified_outlined, AppColors.success),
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
