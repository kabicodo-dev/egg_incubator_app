import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/models/shared_workspace.dart';
import 'package:egg_incubator_app/screens/history/batch_details_screen.dart';
import 'package:egg_incubator_app/screens/history/history_screen.dart';
import 'package:egg_incubator_app/screens/home/home_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/monitor_incubation_view.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/services/shared_workspace_request_guard.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';

/// Simulates MAIN, where `shared_get_workspace` is absent.
class _MissingWorkspaceReader implements SharedWorkspaceReader {
  int loads = 0;
  final requested = <String>[];

  @override
  Future<SharedWorkspace> load() async {
    loads++;
    throw const WorkspaceRpcMissing();
  }

  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) async {
    requested.add(id.value);
    throw StateError('The fallback list never reads a shared session summary.');
  }

  @override
  SupabaseClient get client => throw UnimplementedError();

  @override
  void dispose() {}
}

class _FallbackService extends SupabaseService {
  _FallbackService(this.rows);

  final List<Map<String, dynamic>> rows;
  int reads = 0;

  @override
  Future<List<Map<String, dynamic>>> getSessions() async {
    reads++;
    return rows;
  }

  @override
  Future<Map<String, dynamic>?> getSessionById(int id) async =>
      rows.where((row) => row['id'] == id).firstOrNull;
}

class _MonitorApi implements SharedAccessApi {
  _MonitorApi({this.failAccess = false});

  final bool failAccess;
  final sessionIds = <int>[];

  @override
  Future<AccessList> listAccess(int sessionId) async {
    sessionIds.add(sessionId);
    if (failAccess) throw StateError('private provider payload');
    return const AccessList(
      ownerUserId: 'owner',
      members: [],
      activeMonitorCount: 1,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _row({
  required int id,
  required String role,
  required String status,
}) => {
  'id': id,
  'egg_type': 'Chicken',
  'egg_quantity': 8,
  'start_date': '2026-12-01T00:00:00.000',
  'eggs_hatched': status == 'Completed' ? 4 : null,
  'status': status,
  '_access_role': role,
};

Future<void> _pumpTall(WidgetTester tester, Widget home) async {
  // These screens scroll; give the test surface room so taps are on-screen.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: home));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Home lists owned and monitor rows and opens the monitor view for the shared batch',
    (tester) async {
      final reader = _MissingWorkspaceReader();
      final service = _FallbackService([
        _row(id: 7, role: 'owner', status: 'Completed'),
        _row(id: 8, role: 'monitor', status: 'Active'),
      ]);
      final api = _MonitorApi();

      await _pumpTall(
        tester,
        HomeScreen(
          workspaceReader: reader,
          service: service,
          sharedAccessApi: api,
        ),
      );

      expect(reader.loads, 1);
      expect(service.reads, 1);
      // The owned batch keeps the derived numbering; the shared row keeps its
      // exact session label instead of borrowing the owner's "Batch #1".
      expect(find.textContaining('Batch #1'), findsWidgets);
      expect(find.textContaining('Batch #8'), findsWidgets);
      expect(
        find.textContaining('Showing your batches and incubations shared with'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Showing only your owned batches'),
        findsNothing,
      );

      await tester.tap(find.text('View Active Incubation'));
      await tester.pumpAndSettle();

      expect(find.byType(MonitorIncubationView), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('monitor-view-heading'))).data,
        'Batch #8',
      );
      expect(api.sessionIds, [8]);
      expect(find.textContaining('unavailable for this account'), findsNothing);
      expect(find.text('Incubation unavailable'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('History lists the monitor row and opens the monitor view', (
    tester,
  ) async {
    final reader = _MissingWorkspaceReader();
    final service = _FallbackService([
      _row(id: 8, role: 'monitor', status: 'Active'),
      _row(id: 7, role: 'owner', status: 'Completed'),
    ]);
    final api = _MonitorApi();

    await _pumpTall(
      tester,
      HistoryScreen(
        workspaceReader: reader,
        service: service,
        sharedAccessApi: api,
      ),
    );

    expect(find.text('Batch #8'), findsWidgets);
    expect(find.text('Batch #1'), findsWidgets);
    expect(
      find.textContaining('Showing your batches and incubations shared with'),
      findsOneWidget,
    );

    await tester.tap(find.text('View details').first);
    await tester.pumpAndSettle();

    expect(find.byType(MonitorIncubationView), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('monitor-view-heading'))).data,
      'Batch #8',
    );
    expect(api.sessionIds, [8]);
    expect(find.text('Incubation unavailable'), findsNothing);
    expect(find.textContaining('unavailable for this account'), findsNothing);
  });

  testWidgets(
    'a shared view that cannot load shows an honest notice, not "unavailable"',
    (tester) async {
      final reader = _MissingWorkspaceReader();
      final service = _FallbackService([
        _row(id: 8, role: 'monitor', status: 'Active'),
      ]);
      final api = _MonitorApi(failAccess: true);

      await _pumpTall(
        tester,
        HomeScreen(
          workspaceReader: reader,
          service: service,
          sharedAccessApi: api,
        ),
      );

      await tester.tap(find.text('View Active Incubation'));
      await tester.pumpAndSettle();

      expect(find.byType(MonitorIncubationView), findsOneWidget);
      expect(find.text('Shared incubation not loaded'), findsOneWidget);
      expect(find.text('Incubation unavailable'), findsNothing);
      expect(find.textContaining('unavailable for this account'), findsNothing);
      expect(api.sessionIds, [8]);
    },
  );

  testWidgets('owned History rows still open the owner batch details', (
    tester,
  ) async {
    final reader = _MissingWorkspaceReader();
    final service = _FallbackService([
      _row(id: 7, role: 'owner', status: 'Completed'),
    ]);
    final api = _MonitorApi();

    await _pumpTall(
      tester,
      HistoryScreen(
        workspaceReader: reader,
        service: service,
        sharedAccessApi: api,
      ),
    );

    expect(find.text('Batch #1'), findsWidgets);

    await tester.tap(find.text('View details').first);
    await tester.pumpAndSettle();

    expect(find.byType(BatchDetailsScreen), findsOneWidget);
    expect(find.byType(MonitorIncubationView), findsNothing);
    expect(api.sessionIds, isEmpty);
  });

  testWidgets('empty fallback keeps the History empty state', (tester) async {
    final reader = _MissingWorkspaceReader();
    final service = _FallbackService([]);

    await _pumpTall(
      tester,
      HistoryScreen(workspaceReader: reader, service: service),
    );

    expect(find.text('No batches yet'), findsOneWidget);
    expect(find.textContaining('Batch #'), findsNothing);
  });

  testWidgets('empty fallback keeps the Home empty state', (tester) async {
    final reader = _MissingWorkspaceReader();
    final service = _FallbackService([]);

    await _pumpTall(
      tester,
      HomeScreen(workspaceReader: reader, service: service),
    );

    expect(
      find.text('No batches are assigned to this account yet.'),
      findsOneWidget,
    );
    expect(find.textContaining('Batch #'), findsNothing);
  });
}
