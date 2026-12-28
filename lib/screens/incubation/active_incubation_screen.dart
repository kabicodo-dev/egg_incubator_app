import 'package:flutter/material.dart';
import 'package:egg_incubator_app/dialogs/finish_batch_dialog.dart';
import 'package:egg_incubator_app/models/confirmed_incubation_time.dart';
import 'package:egg_incubator_app/models/incubation_settings.dart';
import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/navigation/main_navigation.dart';
import 'package:egg_incubator_app/screens/history/history_screen.dart';
import 'package:egg_incubator_app/screens/incubation/incubation_settings_screen.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/cloud_monitoring_readings.dart';
import 'package:egg_incubator_app/widgets/hardware/hardware_status_pill.dart';
import 'package:egg_incubator_app/widgets/incubator_readings.dart';
import 'package:egg_incubator_app/widgets/incubation_settings_card.dart';
import 'package:egg_incubator_app/models/egg_turning_progress.dart';
import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:egg_incubator_app/widgets/current_batch_overview.dart';

import '../../navigation/incubation_routes.dart';

/// Farmer monitoring and manual record entry only. No actuator/serial controls.
class ActiveIncubationScreen extends StatefulWidget {
  const ActiveIncubationScreen({
    super.key,
    required this.species,
    required this.eggCount,
    required this.batchId,
    required this.sessionId,
    required this.startDate,
    this.confirmedTime,
    this.turningProgress,
    this.notices = const [],
    this.service,
    this.now,
  });

  final SpeciesData species;
  final int eggCount;
  final String batchId;
  final int sessionId;
  final DateTime? startDate;
  final ConfirmedIncubationTime? confirmedTime;
  final EggTurningProgress? turningProgress;
  final List<FarmerNotice> notices;
  final SupabaseService? service;

  /// Optional clock seam for deterministic widget tests and age wording.
  final DateTime Function()? now;

  @override
  State<ActiveIncubationScreen> createState() => _ActiveIncubationScreenState();
}

class _ActiveIncubationScreenState extends State<ActiveIncubationScreen> {
  Map<String, dynamic>? _session;
  bool _sessionLoading = true;
  bool _sessionMissing = false;
  IncubationSettings? _savedSettings;
  bool _settingsLoading = true;

  /// The same cloud snapshot the monitoring section loaded. The pill reads it
  /// from here, so the screen never issues a second `getLatestReading` call.
  CloudReadingSnapshot? _cloudReading;
  bool _cloudLoading = true;
  bool _cloudUnavailable = false;

  SupabaseService get _service => widget.service ?? SupabaseService();

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  Future<void> _loadSession() async {
    try {
      final row = await _service.getSessionById(widget.sessionId);
      if (!mounted) return;
      setState(() {
        _session = row;
        _sessionMissing = row == null;
        _sessionLoading = false;
      });
      // This screen's settings card belongs to the scoped owner view. Resolve
      // access first; monitor/unassigned routes must not start owner reads.
      if (row?['_access_role'] == 'owner') await _loadSettings();
    } catch (_) {
      // Without a scoped record, do not expose global controller readings or
      // caller-supplied owner actions as a substitute for this account's data.
      if (mounted) {
        setState(() {
          _sessionLoading = false;
          _sessionMissing = true;
        });
      }
    }
  }

  /// Saved targets are an optional read; a failure leaves the species default
  /// visible and never invents a saved row.
  Future<void> _loadSettings() async {
    try {
      final saved = await _service.getBatchSettings(widget.sessionId);
      if (!mounted) return;
      setState(() {
        _savedSettings = saved;
        _settingsLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _settingsLoading = false);
    }
  }

  Future<void> _editSettings(SpeciesData species) async {
    final session = _session;
    if (session == null || session['_access_role'] != 'owner') return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => IncubationSettingsScreen(
          sessionId: widget.sessionId,
          species: species,
          batchLabel: widget.batchId,
          initialSettings: _savedSettings,
          readOnlyReason: _isActive
              ? null
              : 'This batch record is closed. Its saved targets stay as a '
                    'record and cannot be changed here.',
          service: _service,
        ),
      ),
    );
    if (saved == true && mounted) await _loadSettings();
  }

  bool get _isActive =>
      !_sessionMissing &&
      (_session == null || '${_session!['status']}'.toLowerCase() == 'active');

  /// Keeps the floating pill in step with the cloud section's single read.
  /// Unknown/failed states stay neutral; a local controller value is never
  /// consulted here.
  void _onCloudStateChanged(CloudMonitoringView view) {
    if (!mounted) return;
    final unavailable = view.failed || view.signedOut;
    if (identical(_cloudReading, view.reading) &&
        _cloudLoading == view.loading &&
        _cloudUnavailable == unavailable) {
      return;
    }
    setState(() {
      _cloudReading = view.reading;
      _cloudLoading = view.loading;
      _cloudUnavailable = unavailable;
    });
  }

  Future<void> _confirmFinish() async {
    final session = _session;
    if (session == null || session['_access_role'] != 'owner') return;
    final done = await showFinishBatchDialog(context, session: session);
    if (done && mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => MainNavigation(
            service: widget.service,
            notice: FarmerNotice(
              title: 'Hatch results saved',
              message:
                  '${widget.batchId} completed. Hatch results saved in History.',
              tone: FarmerNoticeTone.success,
            ),
          ),
        ),
        (route) => false,
      );
    }
  }

  void _goHome() => Navigator.pushAndRemoveUntil(
    context,
    MaterialPageRoute(builder: (_) => const MainNavigation()),
    (route) => false,
  );

  @override
  Widget build(BuildContext context) {
    if (_sessionLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Current Incubation')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_session?['_access_role'] == 'monitor') {
      return AccountIncubationRoute(
        sessionId: widget.sessionId,
        service: SupabaseService(),
      );
    }
    if (_session != null && _session?['_access_role'] != 'owner') {
      return Scaffold(
        appBar: AppBar(title: const Text('Incubation')),
        body: const Center(child: Text('Owner access could not be confirmed.')),
      );
    }
    if (!_isActive) {
      final completed = _session?['status'] == 'Completed';
      return Scaffold(
        appBar: AppBar(title: const Text('Batch record')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(
                completed
                    ? Icons.check_circle_outline
                    : _sessionMissing
                    ? Icons.error_outline
                    : Icons.folder_outlined,
                size: 48,
                color: completed
                    ? AppColors.success
                    : _sessionMissing
                    ? AppColors.danger
                    : AppColors.textSecondary,
              ),
              const SizedBox(height: 16),
              Text(
                _sessionMissing
                    ? 'Batch record unavailable'
                    : 'This batch record is closed',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                _sessionMissing
                    ? 'We couldn’t find ${widget.batchId}. Check History.'
                    : 'View the saved hatch results in History.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HistoryScreen()),
                ),
                child: const Text('View History'),
              ),
              TextButton(
                onPressed: _goHome,
                child: const Text('Back to Dashboard'),
              ),
            ],
          ),
        ),
      );
    }

    final species = widget.species;
    final speciesName = _session?['egg_type'] as String? ?? species.name;
    final effectiveSpecies = speciesName == species.name
        ? species
        : speciesDataForName(speciesName);
    final eggs = _session?['egg_quantity'] as int? ?? widget.eggCount;
    final overview = CurrentBatchOverview(
      species: effectiveSpecies,
      batchId: widget.batchId,
      eggCount: eggs,
      incubationDays: _savedSettings?.incubationDays,
      // Readings were rendered below from the batch-scoped cloud row. Local
      // controller/serial telemetry stays in Hardware diagnostics only.
      reading: const ActualReadingSnapshot(
        state: ActualReadingState.unavailable,
      ),
      time: widget.confirmedTime,
      turning: widget.turningProgress,
      showReadings: false,
      includeReadingNotices: false,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Current Incubation')),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              96,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    overview,
                    const SizedBox(height: 16),
                    if (!_settingsLoading)
                      IncubationSettingsCard(
                        savedSettings: _savedSettings?.toMap(),
                        species: effectiveSpecies,
                        onEdit:
                            _session?['_access_role'] == 'owner' && _isActive
                            ? () => _editSettings(effectiveSpecies)
                            : null,
                      ),
                    if (!_settingsLoading) const SizedBox(height: 16),
                    CloudMonitoringSection(
                      service: _service,
                      sessionId: widget.sessionId,
                      now: widget.now,
                      onStateChanged: _onCloudStateChanged,
                    ),
                    for (final notice in [
                      ...overview.notices,
                      ...widget.notices,
                    ]) ...[
                      const SizedBox(height: 16),
                      FarmerNoticeCard(notice: notice),
                    ],
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _session?['_access_role'] == 'owner'
                            ? _confirmFinish
                            : null,
                        icon: const Icon(Icons.assignment_turned_in_outlined),
                        label: const Text('Finish Batch'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryDark,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 54),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Save the hatch count and close this batch record. This does not switch off the incubator.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _goHome,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: const BorderSide(color: AppColors.borderWarm),
                          minimumSize: const Size(48, 50),
                        ),
                        child: const Text('Back to Dashboard'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const HistoryScreen(),
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('View History'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Floating hardware status pill: only on an Active batch, and only
          // from the server's freshness classification of the batch reading.
          HardwareStatusPill(
            reading: _cloudReading,
            loading: _cloudLoading,
            unavailable: _cloudUnavailable,
          ),
        ],
      ),
    );
  }
}
