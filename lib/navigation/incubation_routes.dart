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

/// Every entry point resolves a fresh account-scoped row. Caller-provided rows
/// and cached batch models never choose an owner route or authorize an action.
Widget activeIncubationScreenFor(Map<String, dynamic> row) =>
    AccountIncubationRoute(sessionId: row['id'] as int? ?? 0);

Widget activeIncubationScreenForBatch(BatchData batch) =>
    AccountIncubationRoute(sessionId: batch.id);

class AccountIncubationRoute extends StatefulWidget {
  const AccountIncubationRoute({
    super.key,
    required this.sessionId,
    this.service,
    this.api,
  });
  final int sessionId;
  final SupabaseService? service;
  final SharedAccessApi? api;

  @override
  State<AccountIncubationRoute> createState() => _AccountIncubationRouteState();
}

class _AccountIncubationRouteState extends State<AccountIncubationRoute> {
  late final SupabaseService _service = widget.service ?? SupabaseService();
  late final Future<Map<String, dynamic>?> _row = _service.getSessionById(
    widget.sessionId,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: _row,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final row = snapshot.data;
      if (snapshot.hasError || row == null) return _unavailable();
      if (row['_access_role'] == 'owner') {
        return ActiveIncubationScreen(
          species: speciesDataForName(row['egg_type'] as String? ?? ''),
          eggCount: row['egg_quantity'] as int? ?? 0,
          batchId: 'Batch #${row['id']}',
          sessionId: widget.sessionId,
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
        sessionId: widget.sessionId,
        originalQuantity: row['egg_quantity'] as int? ?? 0,
        ownerLabel: 'the owner',
        isMonitor: true,
        resultEntryEnabled: row['status'] == 'Active',
        onBack: () => Navigator.of(context).pop(),
      );
    },
  );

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
