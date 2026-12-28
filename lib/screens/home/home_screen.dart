import 'dart:async';

import 'package:flutter/material.dart';
import '../../models/shared_session_id.dart';
import '../../navigation/incubation_routes.dart';
import '../../services/shared_workspace_service.dart';
import '../../services/shared_workspace_binding.dart';
import '../../services/shared_workspace_request_guard.dart';
import '../shared_access/shared_session_screen.dart';
import '../shared_access/shared_access_contract.dart';
import '../../models/farmer_notice.dart';
import '../../widgets/common/farmer_notice_card.dart';
import 'package:egg_incubator_app/navigation/main_navigation.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/controllers/arduino_controller.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/controllers/interruption_inspection_controller.dart';
import 'package:egg_incubator_app/widgets/interruption_inspection_warning.dart';
import 'package:egg_incubator_app/models/app_derived_schedule.dart';
import 'package:egg_incubator_app/widgets/app_derived_schedule.dart';
import 'package:egg_incubator_app/models/batch_data.dart';
import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/screens/history/batch_details_screen.dart';
import 'package:egg_incubator_app/screens/history/history_screen.dart';
import 'package:egg_incubator_app/screens/incubation/incubation_setup_screen.dart';
import 'package:egg_incubator_app/screens/profile/profile_screen.dart';
import 'package:egg_incubator_app/screens/species/species_screen.dart';
import 'package:egg_incubator_app/widgets/cloud_monitoring_readings.dart';
import 'package:egg_incubator_app/widgets/common/section_label.dart';
import 'package:egg_incubator_app/widgets/common/warm_background.dart';
import 'package:egg_incubator_app/widgets/common/status_badge.dart';
import 'package:egg_incubator_app/widgets/hardware/hardware_status_pill.dart';
import 'package:egg_incubator_app/widgets/hardware/live_incubator_status_card.dart';
import 'package:egg_incubator_app/widgets/species_illustration.dart';

// ══════════════════════════════════════════════
// HOME SCREEN — Improved hierarchy
// ══════════════════════════════════════════════

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.inspectionController,
    this.notice,
    this.service,
    this.workspaceReader,
    this.sharedAccessApi,
    this.now,
  });
  final SupabaseService? service;
  final SharedWorkspaceReader? workspaceReader;
  final SharedAccessApi? sharedAccessApi;
  final FarmerNotice? notice;

  final InterruptionInspectionController? inspectionController;

  /// Optional clock seam for deterministic tests of the reading refresh. It
  /// never feeds a freshness decision: the server classifies every reading.
  final DateTime Function()? now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final InterruptionInspectionController _inspectionController;
  List<BatchData> _batches = [];
  bool _loading = true;
  bool _tabActive = true;
  FarmerNotice? _loadError;
  FarmerNotice? _fallbackNotice;
  SupabaseService? _fallbackService;
  final Map<Object, String> _roles = {};
  SharedWorkspaceReader? _workspaceReader;
  bool _initialized = false;
  int _request = 0;

  /// The Active batch's cloud snapshot, loaded by this screen's bounded
  /// refresh. The floating pill reads only this, so no rebuild ever issues a
  /// read and no phone-side value is ever substituted.
  CloudReadingSnapshot? _activeReading;
  DateTime? _activeReadingAt;
  bool _readingLoading = false;
  bool _readingUnavailable = false;
  bool _readingInFlight = false;

  /// Identity of the batch the reading state above belongs to. A different
  /// Active batch never inherits the previous batch's snapshot.
  int? _readingBatchId;
  Timer? _readingTimer;
  bool _appVisible = true;
  SupabaseService? _boundReadingService;

  /// Bounded refresh cadence while Home is actually on screen. There is no
  /// background polling: the timer is cancelled on pause, on an inactive tab
  /// and on dispose.
  static const readingRefreshInterval = Duration(seconds: 30);

  /// The server's own `latest_reading` freshness window, mirrored only to stop
  /// presenting an older successful classification once refreshes fail. It
  /// never assigns a state: Online/Offline/Unknown still come only from the
  /// server's `freshness_state`.
  static const readingValidityWindow = Duration(minutes: 2);

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _workspaceReader =
          widget.workspaceReader ??
          (widget.service == null ? sharedWorkspaceReaderFor(context) : null);
      _loadData();
    }
    final active = TabShell.isActive(context);
    if (active && !_tabActive) {
      _loadData();
    } else if (!active) {
      // An inactive tab is not being watched: stop the bounded refresh.
      _stopReadingRefresh();
    }
    _tabActive = active;
  }

  final ArduinoController _arduino = ArduinoController.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inspectionController =
        widget.inspectionController ?? InterruptionInspectionController();
    _inspectionController.refresh();
    _arduino.addListener(_onArduinoChanged);
  }

  void _onArduinoChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _appVisible = true;
      if (_tabActive) {
        // One immediate re-read on return, then the bounded cadence resumes.
        _readActiveBatchReading();
        _startReadingRefresh();
      }
      return;
    }
    // Paused/hidden/detached: no background polling.
    _appVisible = false;
    _stopReadingRefresh();
  }

  @override
  void dispose() {
    _request++;
    WidgetsBinding.instance.removeObserver(this);
    _stopReadingRefresh();
    if (widget.workspaceReader == null) _workspaceReader?.dispose();
    _arduino.removeListener(_onArduinoChanged);
    if (widget.inspectionController == null) _inspectionController.dispose();
    super.dispose();
  }

  /// P6.2 - at most ONE batch is ever Active (enforced in the service and by
  /// the database index), so the first Active row IS the current batch.
  BatchData? get _activeBatch => _batches.cast<BatchData?>().firstWhere(
    (b) => b!.status == 'Active',
    orElse: () => null,
  );

  /// The same service path `CloudMonitoringSection` uses: one batch-scoped
  /// `getLatestReading` call on the account's own client. The workspace path
  /// binds the legacy service to the reader's client, so Home never creates a
  /// second client or session.
  SupabaseService? get _readingService {
    final injected = widget.service ?? _fallbackService;
    if (injected != null) return injected;
    final reader = _workspaceReader;
    if (reader == null) return null;
    return _boundReadingService ??= SupabaseService(client: reader.client);
  }

  /// Exact numeric session id the reading RPC takes, or null when the identity
  /// cannot be expressed as one. A shared identity is never rounded.
  static int? _readingSessionId(BatchData batch) {
    final id = batch.id;
    if (id is int) return id;
    if (id is SharedSessionId) return id.exactLegacyInt;
    return null;
  }

  /// The batch-scoped session id currently described by the pill, if any.
  int? get _activeReadingSessionId {
    final batch = _activeBatch;
    return batch == null ? null : _readingSessionId(batch);
  }

  /// Starts the 30 s re-read while Home is actually visible with an Active
  /// batch. Always cancels an existing timer first, so re-entering the screen
  /// never stacks a second cadence.
  void _startReadingRefresh() {
    _stopReadingRefresh();
    if (!mounted || !_appVisible || !_tabActive) return;
    if (_activeReadingSessionId == null) return;
    _readingTimer = Timer.periodic(readingRefreshInterval, (_) {
      _readActiveBatchReading();
    });
  }

  void _stopReadingRefresh() {
    _readingTimer?.cancel();
    _readingTimer = null;
  }

  /// True when the last successful read can no longer be presented: its
  /// server classification was made longer ago than the server's own window.
  bool get _readingExpired {
    final at = _activeReadingAt;
    if (_activeReading == null || at == null) return false;
    return _now().difference(at) > readingValidityWindow;
  }

  /// What the pill may show. An aged-out snapshot is withheld instead of being
  /// presented as a current classification.
  CloudReadingSnapshot? get _pillReading =>
      _readingExpired ? null : _activeReading;

  /// Lines the pill up with the Active batch: clears a snapshot that belongs
  /// to another batch, (re)starts the bounded refresh and performs one read.
  Future<void> _syncActiveReading() async {
    if (!mounted) return;
    final sessionId = _activeReadingSessionId;
    if (sessionId == null) {
      // No Active batch to describe: no read, no timer, and no pill at all
      // (so no batch is ever given a misleading "Unknown").
      _stopReadingRefresh();
      if (_readingBatchId != null ||
          _activeReading != null ||
          _activeReadingAt != null ||
          _readingLoading ||
          _readingUnavailable) {
        setState(() {
          _readingBatchId = null;
          _activeReading = null;
          _activeReadingAt = null;
          _readingLoading = false;
          _readingUnavailable = false;
        });
      }
      return;
    }
    if (sessionId != _readingBatchId) {
      setState(() {
        _readingBatchId = sessionId;
        _activeReading = null;
        _activeReadingAt = null;
        _readingUnavailable = false;
      });
    }
    _startReadingRefresh();
    await _readActiveBatchReading();
  }

  /// One batch-scoped `getLatestReading` call through the same service path
  /// `CloudMonitoringSection` uses. Reads never overlap: a tick that arrives
  /// while a read is in flight is skipped rather than queued.
  Future<void> _readActiveBatchReading() async {
    if (!mounted || _readingInFlight) return;
    final sessionId = _activeReadingSessionId;
    if (sessionId == null) return;
    final service = _readingService;
    if (service == null) {
      // The snapshot cannot be requested at all; that is a state of this
      // screen, never evidence that the hardware is offline.
      setState(() {
        _readingLoading = false;
        _readingUnavailable = true;
      });
      return;
    }
    _readingInFlight = true;
    setState(() {
      _readingLoading = true;
      _readingUnavailable = false;
    });
    CloudReadingSnapshot? reading;
    var failed = false;
    try {
      final row = await service.getLatestReading(sessionId: sessionId);
      reading = row == null ? null : CloudReadingSnapshot.fromRow(row);
    } on CloudReadingsSignedOutException {
      // No signed-in verified account is not a sensor or service failure, but
      // there is still no new reading to show.
      failed = true;
    } catch (_) {
      failed = true;
    } finally {
      _readingInFlight = false;
    }
    if (!mounted) return;
    // A load that replaced the Active batch while this read was in flight must
    // not apply its row to the new batch.
    if (sessionId != _activeReadingSessionId) return;
    setState(() {
      _readingLoading = false;
      if (failed) {
        // Keep the last successful server classification: a failed refresh is
        // not a stale sensor, and `_readingExpired` retires it once it is too
        // old to present.
        _readingUnavailable = true;
      } else {
        _activeReading = reading;
        _activeReadingAt = _now();
        _readingUnavailable = false;
      }
    });
  }

  /// One short automatic retry after a transient auth/network failure. The
  /// screen never loops, and a genuine failure is still shown to the farmer.
  static const _recoveryRetryDelay = Duration(milliseconds: 400);

  Future<void> _loadData({bool allowRetry = true}) async {
    final request = ++_request;
    Object? failure;
    try {
      final reader = _workspaceReader;
      final workspace = reader == null ? null : await reader.load();
      final sessions = workspace == null
          ? await (widget.service ??
                    (throw StateError('Account scope required')))
                .getSessions()
          : <Map<String, dynamic>>[];
      if (mounted && request == _request) {
        setState(() {
          // Display only: "Batch #1" for this account's oldest batch, derived
          // from the list loaded here. The stored id is never changed.
          _batches = BatchData.numberedForDisplay(
            workspace == null
                ? sessions.map(BatchData.fromSession).toList()
                : workspace.sessions.map(BatchData.fromShared).toList(),
          );
          _roles
            ..clear()
            ..addEntries(
              workspace != null
                  ? workspace.sessions.map(
                      (s) => MapEntry<Object, String>(s.id, s.role),
                    )
                  : sessions.map(
                      (s) => MapEntry(s['id'] as int, '${s['_access_role']}'),
                    ),
            );
          _loading = false;
          // Never leave a stale error card above freshly loaded records.
          _loadError = null;
          _fallbackNotice = null;
          _fallbackService = null;
        });
        await _syncActiveReading();
      }
      return;
    } on WorkspaceRpcMissing catch (error) {
      failure = error;
    } catch (error) {
      failure = error;
    }
    if (!mounted || request != _request) return;

    // A failed workspace read gets one account-scoped fallback attempt so the
    // farmer does not have to tap Home again. It uses the same client and the
    // server still scopes every row; this never widens access.
    final fallbackFailure = await _loadFallbackSessions(request);
    if (!mounted || request != _request) return;
    if (fallbackFailure == null) {
      await _syncActiveReading();
      return;
    }

    if (allowRetry &&
        (isTransientWorkspaceFailure(failure) ||
            isTransientWorkspaceFailure(fallbackFailure))) {
      await Future<void>.delayed(_recoveryRetryDelay);
      if (mounted && request == _request) {
        await _loadData(allowRetry: false);
      }
      return;
    }

    if (mounted && request == _request) {
      setState(() {
        _loading = false;
        _batches = [];
        _roles.clear();
        _fallbackNotice = null;
        _fallbackService = null;
        // No batch list means no Active batch to describe, so the floating
        // pill is not shown and its previous state is dropped.
        _readingBatchId = null;
        _activeReading = null;
        _activeReadingAt = null;
        _readingLoading = false;
        _readingUnavailable = false;
        _loadError = const FarmerNotice(
          title: 'Batch records could not be loaded',
          message:
              'The app could not retrieve your saved batches. Check your internet connection and try again. Incubator operation is not confirmed by this screen.',
          tone: FarmerNoticeTone.error,
        );
      });
      _stopReadingRefresh();
    }
  }

  /// Narrow recovery: reads the same account-scoped session rows through the
  /// legacy service on the same client. Owned batches and batches shared with
  /// this account as a monitor are both kept; nothing extra is fetched and the
  /// server still scopes every row. Returns the failure when it could not read,
  /// or null when it succeeded (or the request was superseded).
  Future<Object?> _loadFallbackSessions(int request) async {
    try {
      final reader = _workspaceReader;
      if (reader == null) throw StateError('Account scope required');
      // Bind the legacy read to the same client the guarded reader uses.
      final service = widget.service ?? SupabaseService(client: reader.client);
      final sessions = await service.getSessions();
      final batches = _fallbackBatches(sessions);
      if (mounted && request == _request) {
        setState(() {
          _batches = batches;
          _roles
            ..clear()
            ..addEntries(
              sessions.map(
                (s) => MapEntry<Object, String>(
                  s['id'] as int,
                  s['_access_role'] as String? ?? 'owner',
                ),
              ),
            );
          _loading = false;
          _loadError = null;
          _fallbackService = service;
          // Neutral, one-line information: records are present and readable.
          _fallbackNotice = const FarmerNotice(
            title: 'Batches',
            message: 'Showing your batches and incubations shared with you.',
            tone: FarmerNoticeTone.information,
          );
        });
      }
      return null;
    } catch (error) {
      return error;
    }
  }

  /// Owned rows keep the derived "Batch #N" label. A shared/monitor row never
  /// reuses the owner's numbering: it keeps its exact session label, which is
  /// also the identity its monitor view opens.
  static List<BatchData> _fallbackBatches(List<Map<String, dynamic>> sessions) {
    final owned = sessions
        .where((s) => (s['_access_role'] as String? ?? 'owner') != 'monitor')
        .map(BatchData.fromSession)
        .toList();
    final labels = <int, String>{
      for (final batch in BatchData.numberedForDisplay(owned))
        batch.id as int: batch.batchNumber,
    };
    final batches = <BatchData>[];
    for (final session in sessions) {
      final batch = BatchData.fromSession(session);
      final monitor =
          (session['_access_role'] as String? ?? 'owner') == 'monitor';
      batches.add(
        monitor
            ? batch
            : batch.withBatchNumber(
                labels[batch.id as int] ?? batch.batchNumber,
              ),
      );
    }
    return batches;
  }

  Widget _details(BatchData batch) {
    // Owned rows reached through the narrow fallback use the legacy route,
    // bound to the same Supabase client the workspace reader already holds.
    final service = widget.service ?? _fallbackService;
    if (batch.id is SharedSessionId) {
      return SharedSessionScreen(
        id: batch.id as SharedSessionId,
        reader: _workspaceReader!,
      );
    }
    // A batch shared with this account as a monitor is never an owner route and
    // is never "unavailable" while its row is listed: open the existing
    // read-only monitor view with the exact session id.
    if (_roles[batch.id] == 'monitor') {
      return MonitorIncubationRoute(
        sessionId: batch.id,
        eggQuantity: batch.eggsTotal,
        status: batch.status,
        api: widget.sharedAccessApi,
      );
    }
    return batch.status == 'Active'
        ? activeIncubationScreenForBatch(batch, service: service)
        : BatchDetailsScreen(batch: batch);
  }

  /// Home's primary full-width pill in the readable dark orange with white
  /// AA-contrast labels. The label is flexible, so the button can never
  /// overflow on narrow screens - it shortens with an ellipsis instead.
  Widget _primaryPill({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryDark,
          minimumSize: const Size(48, 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          foregroundColor: Colors.white,
          shadowColor: AppColors.primaryDark.withValues(alpha: 0.35),
          elevation: 3,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasOwnedBatch = _roles.values.contains('owner');
    final totalBatches = _batches.length;
    final completedBatches = _batches
        .where((b) => b.status == 'Completed')
        .toList();
    final bestRate = completedBatches.isNotEmpty
        ? completedBatches
              .map((b) => b.eggsTotal > 0 ? b.eggsHatched / b.eggsTotal : 0.0)
              .reduce((a, b) => a > b ? a : b)
        : 0.0;
    final topSpecies = _batches.isNotEmpty
        ? (() {
            final counts = <String, int>{};
            for (final b in _batches) {
              counts[b.species] = (counts[b.species] ?? 0) + 1;
            }
            return (counts.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value)))
                .first
                .key;
          })()
        : '-';

    // P6.2 - at most ONE batch is ever Active (enforced in the service and
    // by the database index), so the first Active row IS the current batch.
    final activeBatch = _activeBatch;
    // "Last Batch" shows only the most recently COMPLETED batch - an
    // incubating batch is never presented as a finished result.
    final lastCompleted = completedBatches.isNotEmpty
        ? completedBatches.first
        : null;

    return WarmBackground(
      child: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                // Room for the floating pill so the last card always clears
                // it instead of hiding behind it. The pill's two lines can
                // wrap at a large text scale, so the reserved space grows with
                // the scale rather than clipping text behind the pill.
                activeBatch == null
                    ? AppSpacing.xl
                    : 96.0 * MediaQuery.textScalerOf(context).scale(1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _HomeHeader(
                    onProfileTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProfileScreen(
                            workspaceReader: _workspaceReader,
                            service: widget.service,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  if (widget.notice != null) ...[
                    FarmerNoticeCard(notice: widget.notice!),
                    const SizedBox(height: 20),
                  ],
                  if (_loadError != null) ...[
                    FarmerNoticeCard(notice: _loadError!),
                    const SizedBox(height: 20),
                  ],
                  if (_fallbackNotice != null) ...[
                    FarmerNoticeCard(notice: _fallbackNotice!),
                    const SizedBox(height: 20),
                  ],

                  // Primary action: a full-width pill in the readable dark orange
                  // with white AA-contrast labels. The label is flexible, so the
                  // button can never overflow on narrow screens - it shortens with
                  // an ellipsis instead.
                  //
                  // P6.2 - one active batch: while a batch is incubating, Home
                  // offers only "View Active Incubation"; "Start New Incubation"
                  // appears solely when no batch is running.
                  if (activeBatch != null) ...[
                    const SectionLabel(text: 'CURRENT INCUBATION'),
                    const SizedBox(height: 10),
                    _CurrentIncubationCard(
                      batch: activeBatch,
                      now: _now(),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _details(activeBatch),
                          ),
                        );
                        if (mounted) _loadData();
                      },
                    ),
                    const SizedBox(height: 16),
                    _primaryPill(
                      icon: Icons.visibility_outlined,
                      label: 'View Active Incubation',
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _details(activeBatch),
                          ),
                        );
                        if (mounted) _loadData();
                      },
                    ),
                  ] else if (hasOwnedBatch)
                    _primaryPill(
                      icon: Icons.add,
                      label: 'Start a new incubation',
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const IncubationSetupScreen(),
                          ),
                        );
                        // Returning from setup/starting a batch refreshes Home so
                        // the Current Incubation card appears immediately.
                        if (mounted) _loadData();
                      },
                    ),
                  const SizedBox(height: 24),

                  for (final batch in _batches.where(
                    (b) => b.status == 'Active' && b.id != activeBatch?.id,
                  )) ...[
                    _CurrentIncubationCard(
                      batch: batch,
                      now: _now(),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => _details(batch)),
                        );
                        if (mounted) _loadData();
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (hasOwnedBatch && _workspaceReader == null) ...[
                    InterruptionInspectionWarning(
                      controller: _inspectionController,
                    ),
                    const SizedBox(height: 16),
                    // Live incubator status (visible on the dashboard, no navigation needed)
                    LiveIncubatorStatusCard(controller: _arduino),
                  ],
                  if (_workspaceReader != null && activeBatch != null)
                    const FarmerNoticeCard(
                      notice: FarmerNotice(
                        title: 'Readings unavailable',
                        message:
                            'Session-linked readings and turning are unavailable. '
                            'Saved batch status does not confirm current incubator operation.',
                        tone: FarmerNoticeTone.information,
                      ),
                    ),
                  const SizedBox(height: 24),

                  const SectionLabel(text: 'OVERVIEW'),
                  const SizedBox(height: 10),
                  _OverviewCards(
                    totalBatches: '$totalBatches',
                    bestSuccess: '${(bestRate * 100).round()}%',
                    topSpecies: topSpecies,
                    onTotalBatchesTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => HistoryScreen(
                            workspaceReader: _workspaceReader,
                            service: widget.service,
                            sharedAccessApi: widget.sharedAccessApi,
                          ),
                        ),
                      );
                    },
                    onBestSuccessTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => HistoryScreen(
                            workspaceReader: _workspaceReader,
                            service: widget.service,
                            sharedAccessApi: widget.sharedAccessApi,
                          ),
                        ),
                      );
                    },
                    onTopSpeciesTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SpeciesScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // P6.2 - only a COMPLETED batch is shown as a finished result;
                  // active batches live in the Current Incubation card above.
                  const SectionLabel(text: 'LAST COMPLETED BATCH'),
                  const SizedBox(height: 10),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else if (lastCompleted != null)
                    _LastBatchCard(
                      batch: lastCompleted,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _details(lastCompleted),
                          ),
                        );
                        if (mounted) _loadData();
                      },
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(
                          color: AppColors.primaryDark.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          _batches.isEmpty
                              ? 'No batches are assigned to this account yet.'
                              : 'No completed batches yet. Your hatch results '
                                    'will appear here.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.4,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          // Floating hardware status pill. It is shown only while an Active
          // batch exists (there is nothing honest to describe otherwise) and
          // reports only the server's freshness classification of that
          // batch's latest reading. The shell keeps the bottom navigation in
          // its own Scaffold slot, so this floats above it, never over it.
          if (activeBatch != null)
            HardwareStatusPill(
              reading: _pillReading,
              loading: _readingLoading,
              unavailable: _readingUnavailable || _readingExpired,
            ),
        ],
      ),
    );
  }
}

/// The farmer's single source of truth for the batch incubating right now
/// (P6.2): real batch number, species, egg quantity, actual start date, the
/// saved date retained as metadata, not confirmed elapsed-time evidence.
/// The whole card opens
/// the Active Incubation screen.
class _CurrentIncubationCard extends StatelessWidget {
  const _CurrentIncubationCard({
    required this.batch,
    required this.onTap,
    required this.now,
  });

  final BatchData batch;
  final VoidCallback onTap;
  final DateTime now;

  static String _formatDate(DateTime d) {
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
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    // Keep the card's visible date on the same UTC calendar date the day
    // counter uses; never re-parse the stored string into the device's zone.
    final start = AppDerivedSchedule.fromStoredStart(
      batch.appStartDate,
      now,
    ).startUtc;
    final species = speciesDataForName(batch.species);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.card,
      ),
      child: Semantics(
        button: true,
        label: 'Open current incubation, ${batch.batchNumber}',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SpeciesIllustration(species: batch.species, size: 48),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${batch.batchNumber} \u00B7 ${batch.species}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${batch.eggsTotal} eggs \u00B7 '
                              '${start == null ? 'Start date unavailable' : 'App start date: ${_formatDate(start)}'}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const StatusBadge(
                    label: 'Open batch',
                    color: AppColors.warning,
                    icon: Icons.play_circle_outline,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  // No approved original-Start mapping exists for BatchData.
                  AppSchedule(
                    storedStart: batch.appStartDate,
                    now: now,
                    incubationDays: species.incubationDays,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  final VoidCallback onProfileTap;
  const _HomeHeader({required this.onProfileTap});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final months = [
      '',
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
    final days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final dateStr = '${days[now.weekday - 1]}, ${months[now.month]} ${now.day}';

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Brand mark: the SmartHatch logo on a soft peach badge
                  // (matches the onboarding branding; egg icon as fallback).
                  Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                      color: AppColors.peach,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Semantics(
                        image: true,
                        label: 'SmartHatch logo',
                        excludeSemantics: true,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SizedBox(
                              width: 26,
                              height: 26,
                              child: Image.asset(
                                'assets/logo.png',
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) =>
                                    const Icon(
                                      Icons.egg_outlined,
                                      size: 20,
                                      color: AppColors.primaryDark,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'SmartHatch',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDarkPressed,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 13,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      dateStr,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        // Profile shortcut - a 48px target, labelled for screen readers.
        Semantics(
          button: true,
          label: 'Open profile',
          child: Material(
            color: Colors.transparent,
            clipBehavior: Clip.antiAlias,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onProfileTap,
              customBorder: const CircleBorder(),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.card,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primaryDark.withValues(alpha: 0.16),
                  ),
                  boxShadow: AppShadows.card,
                ),
                child: const Icon(
                  Icons.person_outline,
                  size: 24,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _OverviewCards extends StatelessWidget {
  final String totalBatches;
  final String bestSuccess;
  final String topSpecies;
  final VoidCallback onTotalBatchesTap;
  final VoidCallback onBestSuccessTap;
  final VoidCallback onTopSpeciesTap;

  const _OverviewCards({
    required this.totalBatches,
    required this.bestSuccess,
    required this.topSpecies,
    required this.onTotalBatchesTap,
    required this.onBestSuccessTap,
    required this.onTopSpeciesTap,
  });

  @override
  Widget build(BuildContext context) {
    // IntrinsicHeight + stretch gives the three cards one shared height
    // (tidy aligned bottoms) without assuming a fixed height - stretch alone
    // is invalid inside the scroll view's unbounded height.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GestureDetector(
              onTap: onTotalBatchesTap,
              child: _OverviewCard(
                value: totalBatches,
                label: 'TOTAL BATCHES',
                supportingText: 'completed',
                icon: Icons.inventory_2_outlined,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: GestureDetector(
              onTap: onBestSuccessTap,
              child: _OverviewCard(
                value: bestSuccess,
                label: 'BEST HATCH\nSUCCESS',
                supportingText: 'batch success',
                icon: Icons.emoji_events_outlined,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: GestureDetector(
              onTap: onTopSpeciesTap,
              child: _OverviewCard(
                value: topSpecies,
                label: 'TOP SPECIES',
                supportingText: '',
                icon: Icons.egg_outlined,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final String value;
  final String label;
  final String supportingText;
  final IconData icon;

  const _OverviewCard({
    required this.value,
    required this.label,
    required this.supportingText,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Warm icon badge keeps the accent friendly and on-brand.
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.peach,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primaryDark, size: 20),
          ),
          const SizedBox(height: 12),
          // Scales long values (e.g. a species name) down instead of clipping
          // them on narrow screens.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.4,
              height: 1.3,
            ),
          ),
          if (supportingText.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              supportingText,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LastBatchCard extends StatelessWidget {
  final BatchData batch;

  /// Opens the full details of this batch. The whole card is tappable,
  /// including the "View Details" footer.
  final VoidCallback onTap;

  const _LastBatchCard({required this.batch, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hatchRate = batch.eggsTotal > 0
        ? batch.eggsHatched / batch.eggsTotal
        : 0.0;
    final percentage = '${(hatchRate * 100).round()}%';

    return Container(
      decoration: BoxDecoration(
        // Subtle cream highlight + warm hairline: noticeable, but clearly a
        // summary card - not an "active/incubating" status.
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: AppColors.primaryDark.withValues(alpha: 0.14),
        ),
        boxShadow: AppShadows.card,
      ),
      // The whole card is one navigation target: a farmer can tap anywhere -
      // including the "View Details" footer - to open the batch details.
      child: Semantics(
        button: true,
        label: 'View details for ${batch.batchNumber}',
        child: Material(
          // Transparent so the cream card below still shows through; the ink
          // splash then paints above it and gives visible tap feedback.
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      // Batch's species illustration; unknown species keep a
                      // generic egg mark in the same peach circle.
                      SpeciesIllustration(species: batch.species, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              batch.batchNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${batch.species.toUpperCase()} \u2022 ${batch.startDate}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textSecondary,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          // Hatch percentage only - green here is a result
                          // figure, not a claim that the batch is running.
                          color: AppColors.success.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(AppRadius.badge),
                        ),
                        child: Text(
                          percentage,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Divider(height: 1, color: AppColors.borderWarm),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RESULT',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${batch.eggsHatched}/${batch.eggsTotal} hatched',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: AppColors.borderWarm,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AVG TEMP',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              batch.temperature,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // Navigation affordance, styled like the History card's
                  // orange "View details" link with its chevron.
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'View Details',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
