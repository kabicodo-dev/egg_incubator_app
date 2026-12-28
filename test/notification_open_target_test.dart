import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/models/shared_workspace.dart';
import 'package:egg_incubator_app/screens/profile/profile_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/monitor_incubation_view.dart';
import 'package:egg_incubator_app/screens/shared_access/notifications_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_session_screen.dart';
import 'package:egg_incubator_app/services/shared_workspace_request_guard.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';

/// Hand-written ports only: no Supabase call, credential or network is used.
class _NotificationsApi implements SharedAccessApi {
  _NotificationsApi(this.items);

  final List<IncubationNotification> items;
  final List<String> markedRead = <String>[];

  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async => List<IncubationNotification>.of(items);

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    if (state == NotificationState.read) markedRead.add(id);
  }

  @override
  Future<AccessList> listAccess(int sessionId) async => AccessList(
    ownerUserId: '00000000-0000-0000-0000-000000000001',
    members: const <IncubationMember>[],
    activeMonitorCount: 0,
  );

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) =>
      throw UnimplementedError('Not used by these tests.');

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) => throw UnimplementedError('Not used by these tests.');

  @override
  Future<void> revokeMonitor(String membershipId) =>
      throw UnimplementedError('Not used by these tests.');

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) => throw UnimplementedError('Not used by these tests.');
}

class _FakeWorkspace implements SharedWorkspaceReader {
  _FakeWorkspace({this.sessionResult});

  final SharedWorkspaceSession? sessionResult;

  /// These tests never reach the management/action path, which is the only
  /// consumer of the provider client. Creating a real [SupabaseClient] here
  /// would start GoTrue's auto-refresh timer inside the test binding.
  @override
  SupabaseClient get client =>
      throw UnimplementedError('No provider client in these tests.');

  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) async {
    final result = sessionResult;
    if (result == null) throw const SharedWorkspaceUnavailable();
    return result;
  }

  @override
  Future<SharedWorkspace> load() =>
      throw UnimplementedError('Workspace load is not used by these tests.');

  @override
  void dispose() {}
}

/// In-memory stand-in for [SupabaseService]; only session reads are needed.
class _FakeService extends SupabaseService {
  _FakeService(this.sessions);

  final List<Map<String, dynamic>> sessions;

  @override
  String? getDisplayName() => 'Kath';

  @override
  Future<List<Map<String, dynamic>>> getSessions() async => sessions;

  @override
  Future<Map<String, dynamic>?> getSessionById(int id) async {
    for (final row in sessions) {
      if (row['id'] == id) return row;
    }
    return null;
  }
}

SharedWorkspaceSession _session(
  String id, {
  String role = 'owner',
  int quantity = 8,
}) {
  return SharedWorkspaceSession(
    id: SharedSessionId.parse(id),
    species: 'Chicken',
    status: 'Active',
    role: role,
    canManageAccess: role == 'owner',
    quantity: quantity,
  );
}

Map<String, dynamic> _listedSession(
  String id, {
  String role = 'owner',
  int quantity = 8,
}) => <String, dynamic>{
  'id': int.parse(id),
  'egg_type': 'Chicken',
  'egg_quantity': quantity,
  'status': 'Active',
  'start_date': '2026-12-01T00:00:00',
  '_access_role': role,
};

IncubationNotification _notification({
  required String id,
  required NotificationType type,
  String? sessionId,
  NotificationState state = NotificationState.read,
}) {
  return IncubationNotification(
    id: id,
    type: type,
    sessionId: sessionId == null ? null : int.parse(sessionId),
    exactSessionId: sessionId == null
        ? null
        : SharedSessionId.parse(sessionId),
    actionState: state,
    createdAt: DateTime(2026, 12, 8),
  );
}

Future<void> _pumpProfile(
  WidgetTester tester, {
  required _NotificationsApi api,
  required _FakeService service,
  required _FakeWorkspace workspace,
}) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(workspace.dispose);

  await tester.pumpWidget(
    MaterialApp(
      home: ProfileScreen(
        service: service,
        workspaceReader: workspace,
        accessApi: api,
        currentUserId: '00000000-0000-0000-0000-000000000001',
      ),
    ),
  );
  await tester.pumpAndSettle();

  final tile = find.text('Notifications');
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a notification with a readable session opens that batch', (
    tester,
  ) async {
    final api = _NotificationsApi([
      _notification(
        id: 'n-open',
        type: NotificationType.invitationAccepted,
        sessionId: '7',
        state: NotificationState.unread,
      ),
    ]);
    final workspace = _FakeWorkspace(sessionResult: _session('7'));

    await _pumpProfile(
      tester,
      api: api,
      service: _FakeService([_listedSession('7')]),
      workspace: workspace,
    );

    await tester.tap(
      find.byKey(const Key('shared-access-notification-n-open')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SharedSessionScreen), findsOneWidget);
    expect(find.text('Incubation unavailable'), findsNothing);
    expect(find.text('Shared access is unavailable'), findsNothing);
    expect(api.markedRead, ['n-open']);
  });

  testWidgets('a notification without a session stays on the list with a '
      'short information notice', (tester) async {
    final api = _NotificationsApi([
      _notification(
        id: 'n-nobatch',
        type: NotificationType.invitationAccepted,
      ),
    ]);
    final workspace = _FakeWorkspace(sessionResult: _session('7'));

    await _pumpProfile(
      tester,
      api: api,
      service: _FakeService([_listedSession('7')]),
      workspace: workspace,
    );

    await tester.tap(
      find.byKey(const Key('shared-access-notification-n-nobatch')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(find.text('This notification has no batch to open.'), findsOneWidget);
    expect(find.text('Incubation unavailable'), findsNothing);
    expect(find.byType(SharedSessionScreen), findsNothing);
  });

  testWidgets('a monitor tap opens the monitor view, not an unavailable '
      'screen', (tester) async {
    final api = _NotificationsApi([
      _notification(
        id: 'n-monitor',
        type: NotificationType.resultApproved,
        sessionId: '7',
      ),
    ]);
    final workspace = _FakeWorkspace(
      sessionResult: _session('7', role: 'monitor'),
    );

    await _pumpProfile(
      tester,
      api: api,
      service: _FakeService([_listedSession('7', role: 'monitor')]),
      workspace: workspace,
    );

    await tester.tap(
      find.byKey(const Key('shared-access-notification-n-monitor')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MonitorIncubationView), findsOneWidget);
    expect(find.text('Incubation unavailable'), findsNothing);
    expect(find.text('Shared access is unavailable'), findsNothing);
  });

  testWidgets('a listed monitor batch still opens the monitor view when the '
      'exact read fails', (tester) async {
    final api = _NotificationsApi([
      _notification(
        id: 'n-listed-monitor',
        type: NotificationType.resultApproved,
        sessionId: '7',
      ),
    ]);
    // The exact shared read is unavailable, but the batch is still listed for
    // this account. Reporting "unavailable" here would hide a readable batch.
    final workspace = _FakeWorkspace();

    await _pumpProfile(
      tester,
      api: api,
      service: _FakeService([_listedSession('7', role: 'monitor')]),
      workspace: workspace,
    );

    await tester.tap(
      find.byKey(const Key('shared-access-notification-n-listed-monitor')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MonitorIncubationView), findsOneWidget);
    expect(find.byType(NotificationsScreen), findsNothing);
    expect(find.text('Incubation unavailable'), findsNothing);
  });
}
