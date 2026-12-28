import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/models/shared_workspace.dart';
import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/models/access_history.dart';
import 'package:egg_incubator_app/models/batch_data.dart';
import 'package:egg_incubator_app/screens/history/history_screen.dart';
import 'package:egg_incubator_app/screens/home/home_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_session_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/access_history_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/notifications_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/shared_workspace_request_guard.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/screens/shared_access/workspace_invitations_controller.dart';
import 'package:egg_incubator_app/screens/shared_access/invitations_screen.dart';
import 'package:egg_incubator_app/navigation/incubation_routes.dart';

const account = '00000000-0000-0000-0000-000000000001';
const resultId = '00000000-0000-0000-0000-000000000002';
const bigId = '9007199254740993';
Map<String, dynamic> workspaceJson() =>
    jsonDecode(
          File('test/fixtures/shared_workspace_v1.json').readAsStringSync(),
        )
        as Map<String, dynamic>;
Map<String, dynamic> sessionJson() =>
    (workspaceJson()['sessions'] as List).single as Map<String, dynamic>;
SharedWorkspaceSession session({
  bool owner = true,
  bool pending = false,
  bool completed = false,
  bool returned = false,
}) => makeSession(
  owner: owner,
  pending: pending,
  completed: completed,
  returned: returned,
);
SharedWorkspaceSession makeSession({
  bool owner = true,
  bool pending = false,
  bool completed = false,
  bool returned = false,
  String actor = account,
  String reviewer = account,
}) {
  final data = sessionJson();
  data['role'] = owner ? 'owner' : 'monitor';
  data['status'] = completed ? 'Completed' : 'Active';
  data['eggs_hatched'] = completed ? 6 : null;
  data['capabilities'] = {
    'can_manage_access': owner,
    'can_edit_settings': owner && !completed,
    'can_submit_result': !pending && !completed,
    'can_review_result': owner && pending,
  };
  if (pending || completed || returned) {
    data['results'] = [
      {
        'id': resultId,
        'session_id': bigId,
        'eggs_hatched': 6,
        'submitted_by': actor,
        'submitted_at': '2026-12-05T00:00:00Z',
        'reviewed_by': completed || returned ? reviewer : null,
        'reviewed_at': completed || returned ? '2026-12-05T01:00:00Z' : null,
        'status': completed
            ? 'approved'
            : returned
            ? 'returned'
            : 'pending_owner_confirmation',
      },
    ];
  }
  return SharedWorkspaceSession.parse(data);
}

class Reader
    implements
        SharedWorkspaceReader,
        SharedSessionActions,
        SharedWorkspaceIdentity,
        AccessHistoryReader {
  Reader(this.current);
  @override
  String? accountId = account;
  @override
  Object sessionToken = 0;
  SharedWorkspaceSession current;
  bool failRead = false;
  bool failLoad = false;
  bool missingLoadRpc = false;
  bool includeSessions = true;
  List<SharedWorkspaceInvitation> invitations = [];
  bool verifyWrite = true;
  int writes = 0;
  int historyReads = 0;
  bool failHistory = false;
  bool wrongActor = false;
  bool wrongSubmitReviewer = false;
  Completer<void>? nextReadGate;
  final requested = <String>[];
  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) async {
    requested.add(id.value);
    final gate = nextReadGate;
    nextReadGate = null;
    if (gate != null) await gate.future;
    if (failRead) throw StateError('private provider payload');
    return current;
  }

  @override
  Future<SharedWorkspace> load() async {
    if (missingLoadRpc) throw const WorkspaceRpcMissing();
    if (failLoad) throw StateError('Workspace unavailable');
    return SharedWorkspace(
      accountId: account,
      canManageOwned: includeSessions && current.role == 'owner',
      sessions: includeSessions ? [current] : [],
      invitations: invitations,
    );
  }

  @override
  Future<String> submit(SharedSessionId id, int count) async {
    writes++;
    expect(id.value, bigId);
    if (verifyWrite) {
      current = makeSession(
        owner: current.role == 'owner',
        completed: current.role == 'owner',
        pending: current.role == 'monitor',
        actor: wrongActor ? '00000000-0000-0000-0000-000000000099' : account,
        reviewer: wrongSubmitReviewer
            ? '00000000-0000-0000-0000-000000000099'
            : account,
      );
    }
    return resultId;
  }

  @override
  Future<void> review(String id, {required bool approve, String? note}) async {
    writes++;
    expect(id, resultId);
    if (verifyWrite) {
      current = makeSession(
        completed: approve,
        returned: !approve,
        reviewer: wrongActor ? '00000000-0000-0000-0000-000000000099' : account,
      );
    }
  }

  @override
  Future<List<AccessHistoryEvent>> accessHistory(SharedSessionId id) async {
    historyReads++;
    if (failHistory) throw StateError('private audit data');
    return [
      AccessHistoryEvent(
        id: '-9223372036854775808',
        action: 'invite',
        createdAt: DateTime.utc(2026),
        actorId: account,
        targetId: null,
      ),
    ];
  }

  @override
  void dispose() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class NeverLegacyService extends SupabaseService {
  int reads = 0;
  @override
  Future<List<Map<String, dynamic>>> getSessions() async {
    reads++;
    throw StateError('Legacy fallback must not be called');
  }
}

class OwnedSessionsService extends SupabaseService {
  OwnedSessionsService(this.rows);

  final List<Map<String, dynamic>> rows;
  int reads = 0;

  @override
  Future<List<Map<String, dynamic>>> getSessions() async {
    reads++;
    return rows;
  }
}

Map<String, dynamic> ownedSessionRow({int id = 7, String role = 'owner'}) => {
  'id': id,
  'egg_type': 'Chicken',
  'start_date': '2026-12-01T00:00:00.000',
  'egg_quantity': 8,
  'eggs_hatched': null,
  'temperature': 37.5,
  'status': 'Active',
  '_access_role': role,
};

class NotificationApi implements SharedAccessApi {
  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async => [
    IncubationNotification.fromJson({
      'id': resultId,
      'session_id': bigId,
      'type': 'result_pending',
      'action_state': 'unread',
      'payload': {'result_id': resultId, 'session_id': 7},
    }),
  ];
  @override
  Future<void> markNotification(String id, NotificationState state) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> showSession(WidgetTester tester, Reader reader) async {
  await tester.pumpWidget(
    MaterialApp(
      home: SharedSessionScreen(
        id: SharedSessionId.parse(bigId),
        reader: reader,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'owner submit cannot confirm a result attributed to another reviewer',
    (tester) async {
      final reader = Reader(session())..wrongSubmitReviewer = true;
      await showSession(tester, reader);
      await tester.enterText(
        find.byKey(const Key('monitor-result-count')),
        '6',
      );
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const Key('monitor-result-submit')),
      );
      await tester.tap(find.byKey(const Key('monitor-result-submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save result'));
      await tester.pumpAndSettle();
      expect(reader.writes, 1);
      expect(find.text('Result not confirmed'), findsOneWidget);
      expect(find.text('Hatch results saved'), findsNothing);
    },
  );
  testWidgets(
    'wrong notification result never opens unrelated result controls',
    (tester) async {
      final reader = Reader(session(pending: true));
      await tester.pumpWidget(
        MaterialApp(
          home: SharedSessionScreen(
            id: SharedSessionId.parse(bigId),
            reader: reader,
            selectedResultId: '00000000-0000-0000-0000-000000000099',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Incubation unavailable'), findsOneWidget);
      expect(find.text('Review and approve'), findsNothing);
    },
  );
  testWidgets(
    'account change during review preflight prevents mutation dispatch',
    (tester) async {
      final reader = Reader(session(pending: true));
      await showSession(tester, reader);
      await tester.ensureVisible(find.text('Review and approve'));
      await tester.tap(find.text('Review and approve'));
      await tester.pumpAndSettle();
      final gate = Completer<void>();
      reader.nextReadGate = gate;
      await tester.tap(find.text('Approve'));
      await tester.pump();
      reader.accountId = 'another-account';
      reader.sessionToken = 1;
      gate.complete();
      await tester.pumpAndSettle();
      expect(reader.writes, 0);
      expect(find.text('Result approved'), findsNothing);
    },
  );
  testWidgets('disposed review preflight never dispatches a later mutation', (
    tester,
  ) async {
    final reader = Reader(session(pending: true));
    await showSession(tester, reader);
    await tester.ensureVisible(find.text('Review and approve'));
    await tester.tap(find.text('Review and approve'));
    await tester.pumpAndSettle();
    final gate = Completer<void>();
    reader.nextReadGate = gate;
    await tester.tap(find.text('Approve'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    gate.complete();
    await tester.pumpAndSettle();
    expect(reader.writes, 0);
  });
  testWidgets(
    'duplicate review callbacks reserve one confirmation and dispatch',
    (tester) async {
      final reader = Reader(session(pending: true));
      await showSession(tester, reader);
      final callback = tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Review and approve'),
          )
          .onPressed!;
      callback();
      callback();
      await tester.pumpAndSettle();
      expect(find.text('Approve this result?'), findsOneWidget);
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      expect(reader.writes, 1);
    },
  );
  testWidgets('matching status from another reviewer is not verified success', (
    tester,
  ) async {
    final reader = Reader(session(pending: true))..wrongActor = true;
    await showSession(tester, reader);
    await tester.ensureVisible(find.text('Review and approve'));
    await tester.tap(find.text('Review and approve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Review not confirmed'), findsOneWidget);
    expect(find.text('Result approved'), findsNothing);
  });
  testWidgets('submit reserves confirmation and rejects wrong saved actor', (
    tester,
  ) async {
    final reader = Reader(session(owner: false))..wrongActor = true;
    await showSession(tester, reader);
    await tester.enterText(find.byKey(const Key('monitor-result-count')), '6');
    await tester.pump();
    final callback = tester
        .widget<ElevatedButton>(find.byKey(const Key('monitor-result-submit')))
        .onPressed!;
    callback();
    callback();
    await tester.pumpAndSettle();
    expect(find.text('Save this hatch result?'), findsOneWidget);
    await tester.tap(find.text('Save result'));
    await tester.pumpAndSettle();
    expect(reader.writes, 1);
    expect(find.text('Result not confirmed'), findsOneWidget);
    expect(find.text('Waiting for owner confirmation'), findsNothing);
  });
  testWidgets(
    'ordinary incubation route opens exact shared identity through injected reader',
    (tester) async {
      final reader = Reader(session(owner: false));
      await tester.pumpWidget(
        MaterialApp(
          home: AccountIncubationRoute(
            sessionId: SharedSessionId.parse(bigId),
            workspaceReader: reader,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SharedSessionScreen), findsOneWidget);
      expect(reader.requested, [bigId]);
    },
  );
  for (final home in [true, false]) {
    testWidgets(
      '${home ? 'Home' : 'History'} tries the account-scoped fallback once, then still shows a genuine failure',
      (tester) async {
        final legacy = NeverLegacyService();
        final reader = Reader(session())..failLoad = true;
        await tester.pumpWidget(
          MaterialApp(
            home: home
                ? HomeScreen(workspaceReader: reader, service: legacy)
                : HistoryScreen(workspaceReader: reader, service: legacy),
          ),
        );
        await tester.pumpAndSettle();
        // One automatic recovery attempt, never a loop, and the real failure
        // is still visible when the fallback cannot read.
        expect(legacy.reads, 1);
        expect(find.textContaining('could not be loaded'), findsOneWidget);
        expect(find.text('Shared workspace unavailable'), findsNothing);
        expect(
          find.textContaining('Showing your batches and incubations shared'),
          findsNothing,
        );
      },
    );
    testWidgets(
      '${home ? 'Home' : 'History'} keeps owned and shared-with-you sessions for a missing workspace RPC (PGRST202/404)',
      (tester) async {
        final legacy = OwnedSessionsService([
          ownedSessionRow(),
          ownedSessionRow(id: 8, role: 'monitor'),
        ]);
        final reader = Reader(session())..missingLoadRpc = true;
        await tester.pumpWidget(
          MaterialApp(
            home: home
                ? HomeScreen(workspaceReader: reader, service: legacy)
                : HistoryScreen(workspaceReader: reader, service: legacy),
          ),
        );
        await tester.pumpAndSettle();
        expect(legacy.reads, 1);
        // The owned fallback still numbers the account's owned batch per
        // account (id 7 is #1); the shared/monitor row (id 8) stays visible
        // and keeps its exact session label instead of the owner numbering.
        expect(find.textContaining('Batch #1'), findsWidgets);
        expect(find.textContaining('Batch #8'), findsWidgets);
        // Neutral information, not an error or "unavailable" warning.
        expect(find.text('Shared workspace unavailable'), findsNothing);
        expect(find.text('Batches'), findsOneWidget);
        expect(
          find.textContaining(
            'Showing your batches and incubations shared with you',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Showing only your owned batches'),
          findsNothing,
        );
        expect(find.textContaining('could not be loaded'), findsNothing);
      },
    );
  }
  testWidgets('invitation acceptance/readback opens only exact shared ID', (
    tester,
  ) async {
    SharedWorkspaceInvitation invitation(bool active) =>
        SharedWorkspaceInvitation(
          id: resultId,
          sessionId: SharedSessionId.parse(bigId),
          email: 'monitor@example.invalid',
          status: active ? 'active' : 'pending',
          canAccept: !active,
          invitedAt: DateTime.utc(2026, 12),
          expiresAt: DateTime.utc(2026, 12, 8),
          acceptedAt: active ? DateTime.utc(2026, 12, 2) : null,
        );
    final reader = Reader(session(owner: false))
      ..includeSessions = false
      ..invitations = [invitation(false)];
    final api = WorkspaceInvitationsController(
      reader: reader,
      accept: (id) async {
        expect(id, resultId);
        reader.includeSessions = true;
        reader.invitations = [invitation(true)];
      },
      // Discovery now reads shared_list_my_invitations; keep the fixture local
      // instead of requiring a provider client.
      fetchInvitations: () async => <String, Object?>{
        'api_version': 1,
        'invitations': [
          for (final item in reader.invitations)
            <String, Object?>{
              'id': item.id,
              'session_id': item.sessionId.value,
              'invitee_email': item.email,
              'role': 'monitor',
              'status': item.status,
              'invited_at': item.invitedAt.toIso8601String(),
              'expires_at': item.expiresAt.toIso8601String(),
              'accepted_at': item.acceptedAt?.toIso8601String(),
              'can_accept': item.canAccept,
              'session': null,
            },
        ],
      },
    );
    SharedSessionId? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: InvitationsScreen(
          api: api,
          onOpenIncubation: (_) => fail('No numeric identity source'),
          onOpenExactIncubation: (id) => opened = id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open incubation'), findsNothing);
    await tester.tap(find.text('Accept invitation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open incubation'));
    expect(opened?.value, bigId);
  });
  testWidgets(
    'pending notification opens using exact top-level ID even after read-state copy',
    (tester) async {
      SharedSessionId? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            controller: NotificationApi(),
            onOpenIncubation: (_) =>
                fail('Numeric navigation must not be used'),
            onOpenExactSession: (notification) async {
              opened = notification.exactSessionId;
              return NotificationOpenResult.opened;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hatch result waiting for review'));
      await tester.pumpAndSettle();
      expect(opened?.value, bigId);
    },
  );
  testWidgets('shared details preserve readable layout at 320 px and 2x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final reader = Reader(session(pending: true));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: SharedSessionScreen(
          id: SharedSessionId.parse(bigId),
          reader: reader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Review and approve'));
    expect(tester.takeException(), isNull);
  });
  test('session fields preserve exact identity and untrusted legacy start', () {
    final record = session();
    final batch = BatchData.fromShared(record);
    expect(batch.id, SharedSessionId.parse(bigId));
    expect(batch.appStartDate, isNull);
    expect(record.storedStart, '2026-10-31T17:57:13.164');
  });
  test('reject cross-session result/settings and fabricated telemetry', () {
    final data = sessionJson();
    data['results'] = [
      {
        'id': resultId,
        'session_id': '7',
        'eggs_hatched': 6,
        'status': 'approved',
      },
    ];
    expect(() => SharedWorkspaceSession.parse(data), throwsFormatException);
    data['results'] = [];
    data['settings'] = {'session_id': '7'};
    expect(() => SharedWorkspaceSession.parse(data), throwsFormatException);
    data['settings'] = null;
    (data['telemetry'] as Map)['temperature'] = 37.5;
    expect(() => SharedWorkspaceSession.parse(data), throwsFormatException);
  });
  test(
    'notification top-level identity remains lossless, nested numeric ignored',
    () {
      final notification = IncubationNotification.fromJson({
        'id': resultId,
        'session_id': bigId,
        'type': 'result_pending',
        'action_state': 'unread',
        'payload': {'session_id': 7},
      });
      expect(notification.exactSessionId!.value, bigId);
      expect(notification.sessionId, isNull);
      expect(
        () => IncubationNotification.fromJson({
          'id': resultId,
          'session_id': 7,
          'type': 'result_pending',
        }),
        throwsFormatException,
      );
      final noIdentity = IncubationNotification.fromJson({
        'id': resultId,
        'session_id': null,
        'payload': {'session_id': 7},
      });
      expect(noIdentity.exactSessionId, isNull);
    },
  );
  testWidgets(
    'monitor sees exact batch with unavailable telemetry, no owner tools',
    (tester) async {
      final reader = Reader(session(owner: false, pending: true));
      await showSession(tester, reader);
      expect(reader.requested, [bigId]);
      expect(find.text('Readings unavailable'), findsOneWidget);
      expect(find.text('Waiting for owner confirmation'), findsOneWidget);
      expect(find.text('Review and approve'), findsNothing);
      expect(find.text('View access history'), findsNothing);
      // The only 37.5 value is the labelled species target, never a reading.
      expect(find.text('Species default'), findsOneWidget);
      expect(find.text('Saved targets, not current readings'), findsOneWidget);
      expect(find.text('37.5°C'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('actual-temperature')))
            .data,
        '—',
      );
    },
  );
  testWidgets(
    'owner reviews exact pending result and verifies cloud completion',
    (tester) async {
      final reader = Reader(session(pending: true));
      await showSession(tester, reader);
      await tester.ensureVisible(find.text('Review and approve'));
      await tester.tap(find.text('Review and approve'));
      await tester.pumpAndSettle();
      expect(find.textContaining('6 of 8 eggs'), findsOneWidget);
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      expect(reader.writes, 1);
      expect(find.text('Result approved'), findsOneWidget);
      expect(find.text('Saved hatch result: 6 / 8'), findsOneWidget);
      expect(find.text('Readings unavailable'), findsNothing);
    },
  );
  testWidgets(
    'review readback failure never claims success or keeps stale actions',
    (tester) async {
      final reader = Reader(session(pending: true))..verifyWrite = false;
      await showSession(tester, reader);
      await tester.ensureVisible(find.text('Review and approve'));
      await tester.tap(find.text('Review and approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      expect(find.text('Review not confirmed'), findsOneWidget);
      expect(find.text('Result approved'), findsNothing);
      expect(find.text('Review and approve'), findsNothing);
    },
  );
  testWidgets('owner disapproval verifies returned result and stays Active', (
    tester,
  ) async {
    final reader = Reader(session(pending: true));
    await showSession(tester, reader);
    await tester.ensureVisible(find.text('Review and disapprove'));
    await tester.tap(find.text('Review and disapprove'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disapprove'));
    await tester.pumpAndSettle();
    expect(find.text('Result disapproved'), findsOneWidget);
    expect(find.textContaining('Status: Active'), findsOneWidget);
  });
  testWidgets('History keeps exact IDs when opening shared details', (
    tester,
  ) async {
    final reader = Reader(session(pending: true));
    await tester.pumpWidget(
      MaterialApp(home: HistoryScreen(workspaceReader: reader)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Batch #$bigId'), findsWidgets);
    final view = find.text('View details');
    if (view.evaluate().isEmpty) {
      await tester.tap(find.textContaining('Batch #$bigId').first);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(view);
    await tester.tap(view);
    await tester.pumpAndSettle();
    expect(find.byType(SharedSessionScreen), findsOneWidget);
    expect(reader.requested, [bigId]);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Home opens exact shared details without global telemetry fallback',
    (tester) async {
      final reader = Reader(session());
      await tester.pumpWidget(
        MaterialApp(home: HomeScreen(workspaceReader: reader)),
      );
      await tester.pumpAndSettle();
      final batch = find.textContaining('Batch #$bigId').first;
      await tester.ensureVisible(batch);
      await tester.tap(batch);
      await tester.pumpAndSettle();
      expect(find.byType(SharedSessionScreen), findsOneWidget);
      expect(reader.requested, [bigId]);
      expect(find.text('Readings unavailable'), findsOneWidget);
    },
  );
  for (final owner in [true, false]) {
    testWidgets(
      '${owner ? 'owner' : 'monitor'} submits count with confirmation and exact readback',
      (tester) async {
        final reader = Reader(session(owner: owner));
        await showSession(tester, reader);
        final field = find.byKey(const Key('monitor-result-count'));
        await tester.ensureVisible(field);
        await tester.enterText(field, '6');
        await tester.pump();
        await tester.ensureVisible(
          find.byKey(const Key('monitor-result-submit')),
        );
        await tester.tap(find.byKey(const Key('monitor-result-submit')));
        await tester.pumpAndSettle();
        expect(reader.writes, 0);
        await tester.tap(find.text('Save result'));
        await tester.pumpAndSettle();
        expect(reader.writes, 1);
        expect(reader.requested, everyElement(bigId));
        expect(
          find.text(
            owner ? 'Hatch results saved' : 'Waiting for owner confirmation',
          ),
          findsOneWidget,
        );
        expect(reader.current.status, owner ? 'Completed' : 'Active');
      },
    );
  }
  testWidgets('unavailable session does not display stale cached batch', (
    tester,
  ) async {
    final reader = Reader(session())..failRead = true;
    await showSession(tester, reader);
    expect(find.text('Incubation unavailable'), findsOneWidget);
    expect(find.textContaining('Batch #$bigId'), findsNothing);
    expect(find.textContaining('private provider'), findsNothing);
  });
  testWidgets('history owner gate never requests monitor history', (
    tester,
  ) async {
    final reader = Reader(session(owner: false));
    await tester.pumpWidget(
      MaterialApp(
        home: AccessHistoryScreen(
          id: SharedSessionId.parse(bigId),
          workspace: reader,
          history: reader,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(reader.historyReads, 0);
    expect(find.text('Access history unavailable'), findsOneWidget);
  });
  testWidgets(
    'history refresh clears prior events on failure without touching results',
    (tester) async {
      final reader = Reader(session(completed: true));
      await tester.pumpWidget(
        MaterialApp(
          home: AccessHistoryScreen(
            id: SharedSessionId.parse(bigId),
            workspace: reader,
            history: reader,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Monitor invitation recorded'), findsOneWidget);
      expect(find.textContaining(account), findsNothing);
      reader.failHistory = true;
      await tester.tap(find.text('Refresh history'));
      await tester.pumpAndSettle();
      expect(find.text('Monitor invitation recorded'), findsNothing);
      expect(find.text('Access history unavailable'), findsOneWidget);
      expect(reader.current.hatched, 6);
      expect(reader.writes, 0);
    },
  );
}
