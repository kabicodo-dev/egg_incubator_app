import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/batch_data.dart';
import '../models/species_data.dart';
import '../screens/incubation/active_incubation_screen.dart';
import '../screens/shared_access/monitor_incubation_view.dart';
import '../screens/shared_access/shared_access_contract.dart';
import '../screens/shared_access/shared_access_controller.dart';
import '../services/shared_incubation_access_service.dart';
import '../services/supabase_service.dart';
import '../services/shared_workspace_service.dart';
import '../services/shared_workspace_binding.dart';
import '../models/shared_session_id.dart';
import '../screens/shared_access/shared_session_screen.dart';

/// Every entry point resolves a fresh account-scoped row. Caller-provided rows
/// and cached batch models never choose an owner route or authorize an action.
Widget activeIncubationScreenFor(
  Map<String, dynamic> row, {
  SupabaseService? service,
}) => AccountIncubationRoute(sessionId: row['id'] ?? 0, service: service);

Widget activeIncubationScreenForBatch(
  BatchData batch, {
  SupabaseService? service,
}) => AccountIncubationRoute(sessionId: batch.id, service: service);

class AccountIncubationRoute extends StatefulWidget {
  const AccountIncubationRoute({
    super.key,
    required this.sessionId,
    this.service,
    this.api,
    this.workspaceReader,
  });
  final Object sessionId;
  final SupabaseService? service;
  final SharedAccessApi? api;
  final SharedWorkspaceReader? workspaceReader;

  @override
  State<AccountIncubationRoute> createState() => _AccountIncubationRouteState();
}

class _AccountIncubationRouteState extends State<AccountIncubationRoute> {
  SharedWorkspaceReader? _reader;
  Future<Map<String, dynamic>?>? _row;
  bool _bound = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bound) return;
    _bound = true;
    if (widget.workspaceReader != null) {
      _reader = widget.workspaceReader;
    } else if (widget.service == null) {
      _reader = sharedWorkspaceReaderFor(context);
    } else if (widget.sessionId is int) {
      _row = widget.service!.getSessionById(widget.sessionId as int);
    }
  }

  @override
  void dispose() {
    if (widget.workspaceReader == null) _reader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reader = _reader;
    if (reader != null) {
      final id = widget.sessionId;
      final exact = id is SharedSessionId
          ? id
          : id is int && id > 0 && id <= 9007199254740991
          ? SharedSessionId.parse('$id')
          : null;
      return exact == null
          ? _unavailable()
          : SharedSessionScreen(id: exact, reader: reader);
    }
    if (_row == null) return _unavailable();
    return FutureBuilder<Map<String, dynamic>?>(
      future: _row,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final row = snapshot.data;
        if (snapshot.hasError || row == null) return _unavailable();
        if (row['_access_role'] == 'owner') {
          return ActiveIncubationScreen(
            service: widget.service,
            species: speciesDataForName(row['egg_type'] as String? ?? ''),
            eggCount: row['egg_quantity'] as int? ?? 0,
            batchId: 'Batch #${row['id']}',
            sessionId: widget.sessionId as int,
            startDate: DateTime.tryParse('${row['start_date']}'),
          );
        }
        if (row['_access_role'] != 'monitor') return _unavailable();
        SharedAccessApi api;
        try {
          api =
              widget.api ??
              SharedAccessController(
                SharedIncubationAccessService(Supabase.instance.client),
              );
        } catch (_) {
          return _unavailable();
        }
        return MonitorIncubationView(
          api: api,
          sessionId: widget.sessionId as int,
          originalQuantity: row['egg_quantity'] as int? ?? 0,
          ownerLabel: 'the owner',
          isMonitor: true,
          resultEntryEnabled: row['status'] == 'Active',
          onBack: () => Navigator.of(context).pop(),
        );
      },
    );
  }

  Widget _unavailable() => Scaffold(
    appBar: AppBar(title: const Text('Incubation')),
    body: const Padding(
      padding: EdgeInsets.all(24),
      child: Text(
        'This incubation is unavailable for this account. '
        'Return to Home and refresh your shared access.',
      ),
    ),
  );
}
