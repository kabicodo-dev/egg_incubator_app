import 'package:flutter/material.dart';
import '../../models/access_history.dart';
import '../../models/shared_session_id.dart';
import '../../models/farmer_notice.dart';
import '../../services/shared_workspace_service.dart';
import '../../widgets/common/farmer_notice_card.dart';
import '../../theme/app_theme.dart';

class AccessHistoryScreen extends StatefulWidget {
  const AccessHistoryScreen({
    super.key,
    required this.id,
    required this.workspace,
    required this.history,
  });
  final SharedSessionId id;
  final SharedWorkspaceReader workspace;
  final AccessHistoryReader history;
  @override
  State<AccessHistoryScreen> createState() => _AccessHistoryScreenState();
}

class _AccessHistoryScreenState extends State<AccessHistoryScreen> {
  List<AccessHistoryEvent> _events = [];
  bool _loading = true;
  bool _failed = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _events = [];
      _loading = true;
      _failed = false;
    });
    try {
      final session = await widget.workspace.session(widget.id);
      if (session.role != 'owner' || !session.canManageAccess) {
        throw StateError('Owner scope required');
      }
      final events = await widget.history.accessHistory(widget.id);
      if (mounted && generation == _generation) {
        setState(() => _events = events);
      }
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _failed = true);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Access history')),
    body: ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const Text(
          'Saved access and result activity for this incubation. '
          'Times are database audit-record times, not physical events. '
          'Activities that were never recorded cannot appear here.',
        ),
        const SizedBox(height: AppSpacing.md),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_failed)
          const FarmerNoticeCard(
            notice: FarmerNotice(
              title: 'Access history unavailable',
              message:
                  'Only the current owner can read this history. Refresh to check your access. '
                  'This does not change a saved hatch result.',
              tone: FarmerNoticeTone.information,
            ),
          )
        else if (_events.isEmpty)
          const Text('No saved access activity.')
        else
          for (final event in _events)
            Card(
              child: ListTile(
                leading: const Icon(Icons.history),
                title: Text(event.description),
                subtitle: Text(
                  'Database record time (UTC): ${event.createdAt.toUtc().toIso8601String()}\n'
                  '${event.actorId == null ? 'Actor attribution unavailable.' : 'Account attribution recorded; name unavailable.'}',
                ),
              ),
            ),
        OutlinedButton(
          onPressed: _loading ? null : _load,
          child: const Text('Refresh history'),
        ),
      ],
    ),
  );
}
