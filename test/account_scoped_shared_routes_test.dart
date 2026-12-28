import 'dart:convert';
import 'package:egg_incubator_app/navigation/incubation_routes.dart';
import 'package:egg_incubator_app/screens/shared_access/invitations_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/monitor_incubation_view.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/screens/home/home_screen.dart';
import 'package:egg_incubator_app/screens/history/history_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/incubation_access_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/notifications_screen.dart';
import 'package:egg_incubator_app/widgets/hardware/live_incubator_status_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _AccountService extends SupabaseService {
  _AccountService(SupabaseClient client) : super(client: client);
  String? account = 'account-a';
  @override
  String? get currentAccountId => account;
}

class _RouteService extends SupabaseService {
  _RouteService(this.role);
  final String? role;
  @override
  Future<List<Map<String, dynamic>>> getSessions() async => [
    {
      'id': 7,
      'egg_type': 'Chicken',
      'egg_quantity': 12,
      'start_date': '2026-11-07',
      'status': 'Active',
      '_access_role': role,
      '_result_status': 'pending_owner_confirmation',
    },
  ];
  @override
  Future<Map<String, dynamic>?> getSessionById(int id) async => role == null
      ? null
      : {
          'id': id,
          'egg_quantity': 12,
          'status': 'Active',
          '_access_role': role,
        };
}

class _Api implements SharedAccessApi, SharedInvitationsApi {
  bool accepted = false;
  bool failAccept = false;
  @override
  Future<AccessList> listAccess(int id) async => const AccessList(
    ownerUserId: 'owner',
    members: [],
    activeMonitorCount: 1,
  );
  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async => [
    IncubationNotification(
      id: 'notice',
      type: NotificationType.resultPending,
      sessionId: 7,
      actionState: NotificationState.unread,
      createdAt: DateTime(2026),
      payload: const {'result_id': 'result'},
    ),
  ];
  @override
  Future<List<IncubationMember>> listMyInvitations() async => [
    IncubationMember(
      membershipId: 'invitation',
      email: 'recipient@example.invalid',
      role: AccessRole.monitor,
      status: accepted ? MembershipStatus.active : MembershipStatus.pending,
      sessionId: 7,
    ),
  ];
  @override
  Future<IncubationMember> acceptInvitation(String id) async {
    if (failAccept) {
      throw const SharedAccessException(SharedAccessFailure.invitationExpired);
    }
    accepted = true;
    return (await listMyInvitations()).single;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'monitor Home has only scoped records, no new Start or local hardware card',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: HomeScreen(service: _RouteService('monitor'))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start a new incubation'), findsNothing);
      expect(find.byType(LiveIncubatorStatusCard), findsNothing);
      expect(find.text('CURRENT INCUBATION'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('History preserves waiting-for-owner status without Completed', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: HistoryScreen(service: _RouteService('monitor'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Waiting for owner confirmation'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('monitor cannot use owner management or review controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: IncubationAccessScreen(
          controller: _Api(),
          sessionId: 7,
          batchLabel: 'Batch #7',
          currentUserId: 'monitor',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          controller: _Api(),
          onOpenIncubation: (_) {},
          canReviewSession: (_) async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Disapprove'), findsNothing);
  });
  test(
    'session reads explicitly scope owned and active monitor records',
    () async {
      final requests = <Uri>[];
      final client = SupabaseClient(
        'https://example.invalid',
        'fake-key',
        httpClient: MockClient((request) async {
          requests.add(request.url);
          final table = request.url.pathSegments.last;
          final data = switch (table) {
            'incubation_ownership' => [
              {'session_id': 1},
            ],
            'incubation_memberships' => [
              {'session_id': 7},
            ],
            'incubation_results' => [
              {'session_id': 7, 'status': 'pending_owner_confirmation'},
            ],
            'incubator_sessions' => [
              {'id': 7, 'status': 'Active'}, {'id': 1, 'status': 'Completed'},
              {
                'id': 999,
                'status': 'Active',
              }, // even a bad response is not promoted
            ],
            _ => [],
          };
          return http.Response(
            jsonEncode(data),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final service = _AccountService(client);
      final rows = await service.getSessions();
      expect(rows.map((r) => r['id']), [7, 1]);
      expect(rows.first['_access_role'], 'monitor');
      expect(rows.first['_result_status'], 'pending_owner_confirmation');
      expect(requests.first.queryParameters['owner_user_id'], 'eq.account-a');
      expect(requests[1].queryParameters['user_id'], 'eq.account-a');
      expect(requests[1].queryParameters['status'], 'eq.active');
      expect(requests[2].queryParameters['id'], 'in.(7,1)');
      expect(requests.any((r) => r.path.contains('sensor_readings')), isFalse);
      expect(await service.getLatestReading(), isNull);
      expect(requests.any((r) => r.path.contains('sensor_readings')), isFalse);
      service.account = null;
      final count = requests.length;
      await expectLater(service.getSessions(), throwsStateError);
      expect(requests.length, count);
    },
  );

  testWidgets(
    'monitor route never exposes owner Finish Batch or global readings',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AccountIncubationRoute(
            sessionId: 7,
            service: _RouteService('monitor'),
            api: _Api(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MonitorIncubationView), findsOneWidget);
      expect(find.text('Finish Batch'), findsNothing);
      expect(
        find.textContaining('Session-linked readings are unavailable'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unknown role fails closed', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AccountIncubationRoute(
          sessionId: 7,
          service: _RouteService('unexpected'),
          api: _Api(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MonitorIncubationView), findsNothing);
    expect(find.text('Finish Batch'), findsNothing);
    expect(find.textContaining('unavailable for this account'), findsOneWidget);
  });

  testWidgets('recipient can accept then explicitly open invitation', (
    tester,
  ) async {
    final api = _Api();
    int? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: InvitationsScreen(
          api: api,
          onOpenIncubation: (id) => opened = id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open incubation'), findsNothing);
    await tester.tap(find.text('Accept invitation'));
    await tester.pumpAndSettle();
    expect(find.text('Invitation accepted'), findsOneWidget);
    expect(opened, isNull);
    await tester.tap(find.text('Open incubation'));
    expect(opened, 7);
  });

  testWidgets('expired invitation never grants local access', (tester) async {
    final api = _Api()..failAccept = true;
    await tester.pumpWidget(
      MaterialApp(
        home: InvitationsScreen(api: api, onOpenIncubation: (_) {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept invitation'));
    await tester.pumpAndSettle();
    expect(find.text('Invitation not accepted'), findsOneWidget);
    expect(find.text('Open incubation'), findsNothing);
  });
}
