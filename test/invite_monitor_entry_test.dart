import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:egg_incubator_app/models/batch_data.dart';
import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/screens/history/batch_details_screen.dart';
import 'package:egg_incubator_app/screens/profile/profile_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/incubation_access_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';

/// Hand-written fake of the owner-facing port. No Supabase, credentials or
/// network are used; server authority stays with the real service.
class _FakeAccessApi implements SharedAccessApi {
  final String ownerUserId = 'owner-user-id';
  final List<int> listAccessCalls = <int>[];

  @override
  Future<AccessList> listAccess(int sessionId) async {
    listAccessCalls.add(sessionId);
    return AccessList(
      ownerUserId: ownerUserId,
      ownerUserIdRedacted: false,
      members: const <IncubationMember>[],
      activeMonitorCount: 0,
      monitorLimit: 5,
    );
  }

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) async {
    throw UnimplementedError('Not used by these entry-point tests.');
  }

  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async {
    throw UnimplementedError('Not used by these entry-point tests.');
  }

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    throw UnimplementedError('Not used by these entry-point tests.');
  }

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) async {
    throw UnimplementedError('Not used by these entry-point tests.');
  }

  @override
  Future<void> revokeMonitor(String membershipId) async {
    throw UnimplementedError('Not used by these entry-point tests.');
  }

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) async {
    throw UnimplementedError('Not used by these entry-point tests.');
  }
}

/// In-memory stand-in for [SupabaseService]: the entry points only need the
/// session reads, so no client, credentials or network are involved.
class _FakeService extends SupabaseService {
  _FakeService(this.sessions, {this.sessionRow});

  final List<Map<String, dynamic>> sessions;
  final Map<String, dynamic>? sessionRow;

  @override
  String? getDisplayName() => 'Kath';

  @override
  Future<List<Map<String, dynamic>>> getSessions() async => sessions;

  @override
  Future<Map<String, dynamic>?> getSessionById(int id) async => sessionRow;

  @override
  Future<Map<String, dynamic>?> getLatestReading({int? sessionId}) async =>
      null;

  @override
  Future<List<Map<String, dynamic>>> getPresets() async =>
      const <Map<String, dynamic>>[];
}

Map<String, dynamic> _session(
  int id, {
  String eggType = 'Chicken',
  String? role = 'owner',
  String? ownerUserId,
}) {
  return <String, dynamic>{
    'id': id,
    'egg_type': eggType,
    'start_date': '2026-11-01',
    'status': 'Active',
    '_access_role': ?role,
    'owner_user_id': ?ownerUserId,
  };
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

Future<void> _pumpProfile(
  WidgetTester tester, {
  required _FakeService service,
  required _FakeAccessApi api,
  double width = 390,
  double scale = 1,
}) {
  return _pump(
    tester,
    ProfileScreen(
      service: service,
      accessApi: api,
      currentUserId: 'owner-user-id',
    ),
    width: width,
    scale: scale,
  );
}

const _batch = BatchData(
  id: 24,
  batchNumber: 'Batch #24',
  species: 'Quail',
  startDate: '2026-11-02',
  endDate: '',
  eggsTotal: 20,
  eggsHatched: 0,
  temperature: '37.7\u00B0C',
  status: 'Active',
  isSuccess: false,
);

Future<void> _pumpDetails(
  WidgetTester tester, {
  required _FakeService service,
  required _FakeAccessApi api,
  double width = 390,
  double scale = 1,
}) {
  return _pump(
    tester,
    BatchDetailsScreen(
      batch: _batch,
      service: service,
      accessApi: api,
      currentUserId: 'owner-user-id',
    ),
    width: width,
    scale: scale,
  );
}

void main() {
  testWidgets('profile shows Invite a monitor and opens the single batch', (
    tester,
  ) async {
    final api = _FakeAccessApi();
    final service = _FakeService([_session(11)]);

    await _pumpProfile(tester, service: service, api: api);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('profile-invite-monitor')), findsOneWidget);
    expect(find.text('Invite a monitor'), findsOneWidget);

    await tester.tap(find.byKey(const Key('profile-invite-monitor')));
    await tester.pumpAndSettle();

    expect(find.byType(IncubationAccessScreen), findsOneWidget);
    final screen = tester.widget<IncubationAccessScreen>(
      find.byType(IncubationAccessScreen),
    );
    expect(screen.sessionId, 11);
    expect(screen.currentUserId, 'owner-user-id');
    expect(screen.batchLabel, 'Chicken \u2022 Batch #11');
    expect(api.listAccessCalls, [11]);
  });

  testWidgets('profile offers no tile when there is no batch to share', (
    tester,
  ) async {
    final api = _FakeAccessApi();
    final service = _FakeService(const <Map<String, dynamic>>[]);

    await _pumpProfile(tester, service: service, api: api);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('profile-invite-monitor')), findsNothing);
    expect(find.text('Invite a monitor'), findsNothing);
    expect(find.text('No batch to share yet'), findsOneWidget);
  });

  testWidgets('the chooser lists only batches this account owns', (
    tester,
  ) async {
    final api = _FakeAccessApi();
    final service = _FakeService([
      _session(11),
      _session(12, eggType: 'Duck'),
      // Explicitly monitor-shared: never offered as an owned batch.
      _session(13, role: 'monitor'),
      // Owned by a different account: the id comparison excludes it. No role
      // column here, so the owner_user_id fallback is what decides.
      _session(14, role: null, ownerUserId: 'someone-else'),
      // No role column, but the owner column matches the signed-in account.
      _session(15, role: null, ownerUserId: 'owner-user-id'),
      // No role and no owner column: the RPC already scoped this row, so it
      // must still be offered rather than hidden by a missing column.
      _session(16, role: null),
    ]);

    await _pumpProfile(tester, service: service, api: api);

    await tester.tap(find.byKey(const Key('profile-invite-monitor')));
    await tester.pumpAndSettle();

    expect(find.text('Choose a batch to share'), findsOneWidget);
    expect(find.byKey(const Key('profile-invite-choose-11')), findsOneWidget);
    expect(find.byKey(const Key('profile-invite-choose-12')), findsOneWidget);
    expect(find.byKey(const Key('profile-invite-choose-13')), findsNothing);
    expect(find.byKey(const Key('profile-invite-choose-14')), findsNothing);
    expect(find.byKey(const Key('profile-invite-choose-15')), findsOneWidget);
    expect(find.byKey(const Key('profile-invite-choose-16')), findsOneWidget);
    expect(find.textContaining('Batch #13'), findsNothing);
    expect(find.textContaining('Batch #14'), findsNothing);

    await tester.tap(find.byKey(const Key('profile-invite-choose-12')));
    await tester.pumpAndSettle();

    final screen = tester.widget<IncubationAccessScreen>(
      find.byType(IncubationAccessScreen),
    );
    expect(screen.sessionId, 12);
    expect(screen.batchLabel, 'Duck \u2022 Batch #12');
  });

  testWidgets('batch details shows Invite a monitor for the owned batch', (
    tester,
  ) async {
    final api = _FakeAccessApi();
    final service = _FakeService(
      const <Map<String, dynamic>>[],
      sessionRow: <String, dynamic>{'id': 24, '_access_role': 'owner'},
    );

    await _pumpDetails(tester, service: service, api: api);

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('batch-details-invite-monitor')),
      findsOneWidget,
    );
    expect(find.text('Invite a monitor'), findsOneWidget);

    await tester.tap(find.byKey(const Key('batch-details-invite-monitor')));
    await tester.pumpAndSettle();

    final screen = tester.widget<IncubationAccessScreen>(
      find.byType(IncubationAccessScreen),
    );
    expect(screen.sessionId, 24);
    expect(screen.batchLabel, 'Quail \u2022 Batch #24');
    expect(api.listAccessCalls, [24]);
  });

  testWidgets('batch details still invites when ownership is unknown', (
    tester,
  ) async {
    final api = _FakeAccessApi();
    // A failed/unknown role read must not hide the entry.
    final service = _FakeService(
      const <Map<String, dynamic>>[],
      sessionRow: <String, dynamic>{'id': 24},
    );

    await _pumpDetails(tester, service: service, api: api);

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('batch-details-invite-monitor')),
      findsOneWidget,
    );
  });

  testWidgets('batch details hides the entry for a monitor-shared batch', (
    tester,
  ) async {
    final api = _FakeAccessApi();
    final service = _FakeService(
      const <Map<String, dynamic>>[],
      sessionRow: <String, dynamic>{'id': 24, '_access_role': 'monitor'},
    );

    await _pumpDetails(tester, service: service, api: api);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('batch-details-invite-monitor')), findsNothing);
    expect(find.text('Invite a monitor'), findsNothing);
  });

  testWidgets('both entry points render at 320 px and 2x text', (
    tester,
  ) async {
    final api = _FakeAccessApi();
    final profileService = _FakeService([_session(11), _session(12)]);
    await _pumpProfile(
      tester,
      service: profileService,
      api: _FakeAccessApi(),
      width: 320,
      scale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('profile-invite-monitor')), findsOneWidget);

    final detailsService = _FakeService(
      const <Map<String, dynamic>>[],
      sessionRow: <String, dynamic>{'id': 24, '_access_role': 'owner'},
    );
    await _pumpDetails(
      tester,
      service: detailsService,
      api: api,
      width: 320,
      scale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('batch-details-invite-monitor')),
      findsOneWidget,
    );
  });
}
