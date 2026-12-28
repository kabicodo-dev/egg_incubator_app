import 'package:flutter/material.dart';

import '../../models/shared_session_id.dart';
import '../../models/shared_workspace.dart';
import '../../models/farmer_notice.dart';
import '../../models/species_data.dart';
import '../../services/shared_workspace_service.dart';
import '../../widgets/common/farmer_notice_card.dart';
import '../../widgets/incubation_settings_card.dart';
import '../../widgets/species_illustration.dart';
import '../../widgets/shared_access/monitor_result_card.dart';
import '../../widgets/current_batch_overview.dart';
import '../../widgets/incubator_readings.dart';
import '../../theme/app_theme.dart';
import '../incubation/incubation_settings_screen.dart';
import 'incubation_access_screen.dart';
import 'shared_access_controller.dart';
import 'access_history_screen.dart';
import '../startup/auth_gate.dart';
import '../../services/shared_incubation_access_service.dart';
import '../../services/account_auth_service.dart';

/// One exact, fresh authorized session for both owners and monitors.
/// No legacy session, global readings, hardware or settings fallback.
class SharedSessionScreen extends StatefulWidget {
  const SharedSessionScreen({
    super.key,
    required this.id,
    required this.reader,
    this.actions,
    this.selectedResultId,
  });
  final SharedSessionId id;
  final SharedWorkspaceReader reader;
  final SharedSessionActions? actions;
  final String? selectedResultId;

  @override
  State<SharedSessionScreen> createState() => _SharedSessionScreenState();
}

class _SharedSessionScreenState extends State<SharedSessionScreen> {
  SharedWorkspaceSession? _session;
  FarmerNotice? _notice;
  bool _loading = true;
  bool _busy = false;
  int _generation = 0;
  Object? _loadedToken;
  SharedWorkspaceIdentity? get _identity =>
      widget.reader is SharedWorkspaceIdentity
      ? widget.reader as SharedWorkspaceIdentity
      : null;
  bool _current(Object? token, String? account, int generation) =>
      mounted &&
      generation == _generation &&
      account != null &&
      _identity?.accountId == account &&
      _identity?.sessionToken == token;
  final _scrollController = ScrollController();
  SharedIncubationAccessService? _accessService;

  void _revealNotice() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) _scrollController.jumpTo(0);
    });
  }

  @override
  void dispose() {
    _generation++;
    _scrollController.dispose();
    _accessService?.dispose();
    super.dispose();
  }

  SharedSessionActions? get _actions =>
      widget.actions ??
      (widget.reader is SharedSessionActions
          ? widget.reader as SharedSessionActions
          : null);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final token = _identity?.sessionToken;
    setState(() {
      _loading = true;
      _session = null;
    });
    try {
      final session = await widget.reader.session(widget.id);
      if (!mounted || generation != _generation) return;
      if (widget.selectedResultId != null &&
          !session.results.any((r) => r.id == widget.selectedResultId)) {
        throw StateError('The matching result is unavailable');
      }
      setState(() {
        _session = session;
        _loadedToken = token;
        _loading = false;
      });
      _revealNotice();
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _notice = const FarmerNotice(
          title: 'Incubation unavailable',
          message:
              'Return to Home and refresh your account access. No other batch was substituted.',
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  Future<void> _submit(int count) async {
    if (_busy) throw StateError('A result action is already pending');
    final account = _identity?.accountId, token = _loadedToken;
    final generation = _generation;
    if (!_current(token, account, generation)) {
      throw StateError('Refresh account access');
    }
    final actions = _actions;
    if (actions == null) throw StateError('Result service unavailable');
    setState(() => _busy = true);
    try {
      final current = await widget.reader.session(widget.id);
      if (!_current(token, account, generation)) {
        throw StateError('Account access changed');
      }
      if (!current.canSubmitResult || count < 0 || count > current.quantity) {
        throw StateError('Result entry no longer available');
      }
      final id = await actions.submit(widget.id, count);
      if (!_current(token, account, generation)) {
        throw StateError('Account access changed');
      }
      final saved = await widget.reader.session(widget.id);
      if (!_current(token, account, generation)) {
        throw StateError('Account access changed');
      }
      final matches = saved.results.where(
        (r) =>
            r.id == id &&
            r.count == count &&
            r.submittedBy == account &&
            !current.results.any((old) => old.id == r.id),
      );
      final expected = current.role == 'owner'
          ? 'approved'
          : 'pending_owner_confirmation';
      if (matches.length != 1 ||
          matches.single.status != expected ||
          (expected == 'approved' &&
              (saved.status != 'Completed' ||
                  saved.hatched != count ||
                  matches.single.reviewedBy != account ||
                  matches.single.reviewedAt == null))) {
        throw StateError('Result readback unavailable');
      }
      if (!mounted) return;
      setState(() {
        _session = saved;
        _notice = FarmerNotice(
          title: expected == 'approved'
              ? 'Hatch results saved'
              : 'Waiting for owner confirmation',
          message:
              'The saved result was verified. This does not send a physical Stop command.',
          tone: expected == 'approved'
              ? FarmerNoticeTone.success
              : FarmerNoticeTone.information,
        );
      });
      _revealNotice();
    } catch (_) {
      if (mounted) {
        setState(() {
          _session = null;
          _notice = const FarmerNotice(
            title: 'Result not confirmed',
            message: 'Refresh to check the saved result before trying again.',
            tone: FarmerNoticeTone.error,
          );
        });
      }
      _revealNotice();
      rethrow;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(SharedWorkspaceResult result, bool approve) async {
    if (_busy || _session == null) return;
    final account = _identity?.accountId, token = _loadedToken;
    final generation = _generation;
    if (!_current(token, account, generation)) return;
    final quantity = _session!.quantity;
    setState(() => _busy = true);
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          approve ? 'Approve this result?' : 'Disapprove this result?',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${result.count} of $quantity eggs recorded as hatched.\n\n'
                '${approve ? 'Approval marks the cloud batch Completed.' : 'The result will be returned for correction.'} '
                'This does not stop the physical incubator.',
              ),
              if (!approve)
                TextField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'Reason (optional)',
                  ),
                  minLines: 1,
                  maxLines: 3,
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(approve ? 'Approve' : 'Disapprove'),
          ),
        ],
      ),
    );
    final trimmedNote = noteController.text.trim();
    final reviewNote = trimmedNote.isEmpty ? null : trimmedNote;
    noteController.dispose();
    if (confirmed != true || !_current(token, account, generation)) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      // Re-read just before mutation; capability hints never grant authority.
      final current = await widget.reader.session(widget.id);
      if (!_current(token, account, generation)) return;
      if (current.role != 'owner' ||
          !current.canReviewResult ||
          !current.results.any(
            (r) =>
                r.id == result.id &&
                r.count == result.count &&
                r.submittedBy == result.submittedBy &&
                r.submittedAt == result.submittedAt &&
                r.status == 'pending_owner_confirmation',
          )) {
        throw StateError('Review no longer available');
      }
      final actions = _actions;
      if (actions == null) throw StateError('Review unavailable');
      await actions.review(result.id, approve: approve, note: reviewNote);
      if (!_current(token, account, generation)) return;
      final saved = await widget.reader.session(widget.id);
      if (!_current(token, account, generation)) return;
      final expected = approve ? 'approved' : 'returned';
      if (saved.role != 'owner' ||
          !saved.results.any(
            (r) =>
                r.id == result.id &&
                r.count == result.count &&
                r.submittedBy == result.submittedBy &&
                r.submittedAt == result.submittedAt &&
                r.reviewedBy == account &&
                r.reviewedAt != null &&
                (reviewNote == null || r.note == reviewNote) &&
                r.status == expected,
          ) ||
          (approve &&
              (saved.status != 'Completed' || saved.hatched != result.count))) {
        throw StateError('Review readback unavailable');
      }
      if (!mounted) return;
      setState(() {
        _session = saved;
        _notice = FarmerNotice(
          title: approve ? 'Result approved' : 'Result disapproved',
          message:
              'The saved review was verified. No physical Stop command was sent.',
          tone: FarmerNoticeTone.success,
        );
      });
      _revealNotice();
    } catch (_) {
      if (!mounted) return;
      // Do not leave stale action controls after an uncertain save.
      setState(() {
        _session = null;
        _notice = const FarmerNotice(
          title: 'Review not confirmed',
          message: 'Refresh to check the saved result before trying again.',
          tone: FarmerNoticeTone.error,
        );
      });
      _revealNotice();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editSettings(SharedWorkspaceSession session) async {
    if (_busy) return;
    final account = _identity?.accountId, token = _loadedToken;
    final generation = _generation;
    if (!_current(token, account, generation)) return;
    if (session.role != 'owner' || !session.canEditSettings) return;
    final actions = _actions;
    if (actions == null) return;
    final species = speciesDataForName(session.species);
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => IncubationSettingsScreen(
          sessionId: session.id,
          species: species,
          batchLabel: 'Batch #${session.id.value}',
          initialSettings: session.incubationSettings,
          readOnlyReason: session.status == 'Active'
              ? null
              : 'This batch record is closed. Its saved targets stay as a '
                    'record and cannot be changed here.',
          service: SharedSessionSettingsPort(
            reader: widget.reader,
            actions: actions,
          ),
        ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final species = session == null
        ? null
        : speciesDataForName(session.species);
    final savedSettings = session?.incubationSettings;
    final canEditSettings =
        session != null &&
        session.role == 'owner' &&
        session.canEditSettings &&
        session.status == 'Active';
    return Scaffold(
      appBar: AppBar(title: const Text('Incubation')),
      body: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_notice != null) FarmerNoticeCard(notice: _notice!),
            if (_loading) const Center(child: CircularProgressIndicator()),
            if (session != null) ...[
              if (session.status != 'Completed')
                CurrentBatchOverview(
                  species: species!,
                  batchId: 'Batch #${session.id.value}',
                  eggCount: session.quantity,
                  incubationDays: savedSettings?.incubationDays,
                  reading: const ActualReadingSnapshot(
                    state: ActualReadingState.unavailable,
                  ),
                )
              else ...[
                Center(
                  child: SpeciesIllustration(
                    species: session.species,
                    size: 100,
                  ),
                ),
                Center(
                  child: Text(
                    session.species,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                Center(
                  child: Text(
                    'Batch #${session.id.value} · ${session.quantity} eggs',
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Text('Status: ${session.status} · Your access: ${session.role}'),
              if (session.waitingForOwner &&
                  _notice?.title != 'Waiting for owner confirmation')
                const Text('Waiting for owner confirmation'),
              if (session.status == 'Completed')
                Text(
                  'Saved hatch result: ${session.hatched ?? 'Unavailable'} / ${session.quantity}',
                )
              else ...[
                const SizedBox(height: AppSpacing.lg),
                IncubationSettingsCard(
                  savedSettings: session.settings,
                  species: species,
                  onEdit: canEditSettings && _actions != null
                      ? () => _editSettings(session)
                      : null,
                ),
                const SizedBox(height: AppSpacing.lg),
                const FarmerNoticeCard(
                  notice: FarmerNotice(
                    title: 'Readings unavailable',
                    message:
                        'Session-linked temperature, humidity, turning and reading time are unavailable. '
                        'A saved Active record does not confirm current incubator operation.',
                    tone: FarmerNoticeTone.information,
                  ),
                ),
              ],
              if (session.storedStart != null)
                Text(
                  'Saved start: ${session.storedStart} (time zone unrecorded). '
                  'Confirmed incubation day and estimated hatch time are unavailable.',
                ),
              for (final result in session.results)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (result.id == widget.selectedResultId)
                          const Text('Matching notification result'),
                        Text(
                          '${result.count} hatched · ${result.displayStatus}',
                        ),
                        if (result.note != null) Text(result.note!),
                        if (session.role == 'owner' &&
                            session.canReviewResult &&
                            result.status == 'pending_owner_confirmation') ...[
                          FilledButton(
                            onPressed:
                                _busy || _actions == null || _identity == null
                                ? null
                                : () => _review(result, true),
                            child: const Text('Review and approve'),
                          ),
                          TextButton(
                            onPressed:
                                _busy || _actions == null || _identity == null
                                ? null
                                : () => _review(result, false),
                            child: const Text('Review and disapprove'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (session.canSubmitResult)
                MonitorResultCard(
                  originalQuantity: session.quantity,
                  ownerSubmission: session.role == 'owner',
                  confirmSubmission: true,
                  readOnly: _actions == null || _identity == null,
                  onSubmit: _submit,
                ),
              if (session.canManageAccess && session.id.exactLegacyInt != null)
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => IncubationAccessScreen(
                              controller: SharedAccessController(
                                _accessService ??=
                                    SharedIncubationAccessService(
                                      widget.reader.client,
                                      auth: AccountSessionScope.maybeOf(
                                        context,
                                      ),
                                    ),
                              ),
                              sessionId: session.id.exactLegacyInt!,
                              batchLabel: 'Batch #${session.id.value}',
                              currentUserId:
                                  switch (AccountSessionScope.maybeOf(
                                    context,
                                  )) {
                                    AccountSessionIdentity identity =>
                                      identity.accountIdentity,
                                    _ => null,
                                  },
                            ),
                          ),
                        ),
                  child: const Text('Manage monitor access'),
                ),
              if (session.canManageAccess && session.id.exactLegacyInt == null)
                const FarmerNoticeCard(
                  notice: FarmerNotice(
                    title: 'Monitor management unavailable',
                    message:
                        'Inviting and removing monitors for this record requires an updated management view. '
                        'Its saved results and access history remain available.',
                    tone: FarmerNoticeTone.information,
                  ),
                ),
              if (session.role == 'owner' &&
                  session.canManageAccess &&
                  widget.reader is AccessHistoryReader)
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AccessHistoryScreen(
                              id: session.id,
                              workspace: widget.reader,
                              history: widget.reader as AccessHistoryReader,
                            ),
                          ),
                        ),
                  child: const Text('View access history'),
                ),
            ],
            OutlinedButton(
              onPressed: _busy || _loading ? null : _load,
              child: const Text('Refresh incubation'),
            ),
          ],
        ),
      ),
    );
  }
}
