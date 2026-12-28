import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/batch_data.dart';
import '../models/farmer_notice.dart';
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
import '../theme/app_theme.dart';
import '../widgets/common/farmer_notice_card.dart';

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

/// Read-only route for a batch this account can already read as a monitor.
///
/// Listings that fall back when `shared_get_workspace` is absent still read the
/// same account-scoped session rows, so a listed shared batch is not
/// "unavailable": its exact session id goes straight to the existing monitor
/// view. No owner screen is ever substituted, no extra read is made here, and
/// the server still decides what this account may read or submit.
class MonitorIncubationRoute extends StatefulWidget {
  const MonitorIncubationRoute({
    super.key,
    required this.sessionId,
    required this.eggQuantity,
    this.status,
    this.api,
  });

  /// Exact session identity: a legacy int or a [SharedSessionId]. An identity
  /// wider than the int-based view stays unavailable instead of being rounded.
  final Object sessionId;
  final int eggQuantity;
  final String? status;

  /// Injected for tests/callers that already hold the access port.
  final SharedAccessApi? api;

  @override
  State<MonitorIncubationRoute> createState() => _MonitorIncubationRouteState();
}

class _MonitorIncubationRouteState extends State<MonitorIncubationRoute> {
  late final SharedAccessApi? _api = widget.api ?? _resolveApi();

  static SharedAccessApi? _resolveApi() {
    try {
      return SharedAccessController(
        SharedIncubationAccessService(Supabase.instance.client),
      );
    } catch (_) {
      return null;
    }
  }

  int? get _legacyId {
    final id = widget.sessionId;
    if (id is int) return id > 0 ? id : null;
    if (id is SharedSessionId) return id.exactLegacyInt;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final id = _legacyId;
    final api = _api;
    if (id == null || api == null) return _notOpened(id);
    return MonitorIncubationView(
      api: api,
      sessionId: id,
      originalQuantity: widget.eggQuantity,
      ownerLabel: 'the owner',
      isMonitor: true,
      resultEntryEnabled: widget.status == 'Active',
      onBack: () => Navigator.of(context).maybePop(),
    );
  }

  /// Honest wording for the rare case where the monitor view cannot even be
  /// built: the listed batch is still shared, it is simply not opened here.
  Widget _notOpened(int? id) => Scaffold(
    appBar: AppBar(title: const Text('Incubation')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          FarmerNoticeCard(
            notice: FarmerNotice(
              title: 'Shared view not opened',
              message: id == null
                  ? 'This shared batch is still listed for this account. '
                        'The monitor view could not be opened on this device. '
                        'No other batch was substituted.'
                  : 'Batch #$id is still shared with this account. The monitor '
                        'view could not be opened on this device. No other '
                        'batch was substituted.',
              tone: FarmerNoticeTone.information,
            ),
          ),
        ],
      ),
    ),
  );
}
