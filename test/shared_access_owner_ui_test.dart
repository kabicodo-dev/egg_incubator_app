import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/screens/shared_access/incubation_access_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/notifications_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/widgets/shared_access/monitor_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hand-written fake of the owner-facing port. No Supabase, credentials or
/// network are used; all authority stays with the real service and server.
class _FakeSharedAccessApi implements SharedAccessApi {
  _FakeSharedAccessApi({
    List<IncubationMember>? members,
    List<IncubationNotification>? notifications,
    this.activeMonitorCountOverride,
    this.ownerUserId = 'owner-user-id',
    this.ownerUserIdRedacted = false,
  }) : members = <IncubationMember>[...?members],
       notifications = <IncubationNotification>[...?notifications];

  final List<IncubationMember> members;
  final List<IncubationNotification> notifications;
  final int? activeMonitorCountOverride;
  final String? ownerUserId;
  final bool ownerUserIdRedacted;

  Object? inviteFailure;
  Object? revokeFailure;
  Object? notificationsFailure;
  Object? reviewFailure;

  final List<(int, String)> inviteCalls = <(int, String)>[];
  final List<String> revokeCalls = <String>[];
  final List<({String resultId, bool approve, String? note})> reviewCalls = [];
  final List<({String notificationId, NotificationState state})> markCalls = [];

  @override
  Future<AccessList> listAccess(int sessionId) async {
    final active =
        activeMonitorCountOverride ??
        members
            .where(
              (member) =>
                  member.role == AccessRole.monitor &&
                  member.status == MembershipStatus.active,
            )
            .length;
    return AccessList(
      ownerUserId: ownerUserId,
      ownerUserIdRedacted: ownerUserIdRedacted,
      members: List<IncubationMember>.of(members),
      activeMonitorCount: active,
      monitorLimit: 5,
    );
  }

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) async {
    inviteCalls.add((sessionId, email));
    if (inviteFailure != null) throw inviteFailure!;
    final normalized = email.trim().toLowerCase();
    final member = IncubationMember(
      membershipId: 'm${members.length + 1}',
      email: normalized,
      role: AccessRole.monitor,
      status: MembershipStatus.pending,
      invitedAt: DateTime(2026, 11, 7),
      expiresAt: DateTime(2026, 11, 14),
    );
    members.add(member);
    return member;
  }

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) async {
    throw UnimplementedError('Not used by the owner UI.');
  }

  @override
  Future<void> revokeMonitor(String membershipId) async {
    if (revokeFailure != null) throw revokeFailure!;
    revokeCalls.add(membershipId);
    members.removeWhere((member) => member.membershipId == membershipId);
  }

  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async {
    if (notificationsFailure != null) throw notificationsFailure!;
    return List<IncubationNotification>.of(notifications);
  }

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) async {
    reviewCalls.add((resultId: resultId, approve: approve, note: note));
    if (reviewFailure != null) throw reviewFailure!;
    return IncubationResultSummary(
      resultId: resultId,
      sessionId: 7,
      submittedBy: 'monitor-user-id',
      eggsHatched: 8,
      status: approve ? ResultStatus.approved : ResultStatus.returned,
      reviewNote: note,
    );
  }

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    markCalls.add((notificationId: id, state: state));
    for (var index = 0; index < notifications.length; index++) {
      if (notifications[index].id == id) {
        notifications[index] = IncubationNotification(
          id: notifications[index].id,
          type: notifications[index].type,
          sessionId: notifications[index].sessionId,
          actionState: state,
          createdAt: notifications[index].createdAt,
          payload: notifications[index].payload,
        );
      }
    }
  }
}

IncubationMember _member({
  required String membershipId,
  required String email,
  MembershipStatus status = MembershipStatus.active,
  DateTime? invitedAt,
  DateTime? expiresAt,
}) {
  return IncubationMember(
    membershipId: membershipId,
    email: email,
    role: AccessRole.monitor,
    status: status,
    invitedAt: invitedAt ?? DateTime(2026, 11, 1),
    expiresAt: expiresAt,
  );
}

IncubationNotification _notification({
  required String id,
  required NotificationType type,
  int? sessionId,
  NotificationState state = NotificationState.unread,
  DateTime? createdAt,
  Map<String, Object?> payload = const <String, Object?>{},
}) {
  return IncubationNotification(
    id: id,
    type: type,
    sessionId: sessionId,
    actionState: state,
    createdAt: createdAt ?? DateTime(2026, 11, 7, 10),
    payload: payload,
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

Future<void> _pumpAccess(
  WidgetTester tester,
  _FakeSharedAccessApi fake, {
  double width = 390,
  double scale = 1,
}) {
  return _pump(
    tester,
    IncubationAccessScreen(
      currentUserId: 'owner-user-id',
      controller: fake,
      sessionId: 7,
      batchLabel: 'Batch 12',
    ),
    width: width,
    scale: scale,
  );
}

Future<void> _pumpNotifications(
  WidgetTester tester,
  _FakeSharedAccessApi fake, {
  required ValueChanged<int> onOpenIncubation,
  double width = 390,
  double scale = 1,
}) {
  return _pump(
    tester,
    NotificationsScreen(
      controller: fake,
      onOpenIncubation: onOpenIncubation,
      canReviewSession: (_) async => true,
    ),
    width: width,
    scale: scale,
  );
}

void main() {
  testWidgets('a redacted owner id never unlocks the owner panel', (
    tester,
  ) async {
    final fake = _FakeSharedAccessApi(
      ownerUserId: null,
      ownerUserIdRedacted: true,
    );
    await _pumpAccess(tester, fake);

    expect(tester.takeException(), isNull);
    expect(find.text('Access list not loaded'), findsOneWidget);
    expect(find.text('You do not have permission to do that.'), findsOneWidget);
    expect(find.byKey(const Key('shared-access-invite')), findsNothing);
    expect(find.byKey(const Key('shared-access-invite-email')), findsNothing);
    expect(fake.inviteCalls, isEmpty);
  });

  testWidgets('invalid invite email makes no call and shows validation', (
    tester,
  ) async {
    final fake = _FakeSharedAccessApi();
    await _pumpAccess(tester, fake);

    await tester.enterText(
      find.byKey(const Key('shared-access-invite-email')),
      'not-an-email',
    );
    await tester.tap(find.byKey(const Key('shared-access-invite')));
    await tester.pumpAndSettle();

    expect(fake.inviteCalls, isEmpty);
    expect(find.text('Check the email address'), findsOneWidget);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
  });

  testWidgets('invite success adds a pending row and shows a notice', (
    tester,
  ) async {
    final fake = _FakeSharedAccessApi();
    await _pumpAccess(tester, fake);

    await tester.enterText(
      find.byKey(const Key('shared-access-invite-email')),
      '  New.Monitor@example.com  ',
    );
    await tester.tap(find.byKey(const Key('shared-access-invite')));
    await tester.pumpAndSettle();

    expect(fake.inviteCalls.single, (7, 'New.Monitor@example.com'));
    // The success notice and slot counter sit above the member list, so bring
    // the new pending row into the lazily built viewport before asserting.
    await tester.scrollUntilVisible(
      find.byKey(const Key('shared-access-member-m1')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shared-access-member-m1')), findsOneWidget);
    expect(find.text('new.monitor@example.com'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Invitation created'), findsOneWidget);
    expect(
      find.text(
        'Invitation created. It expires in 7 days. The recipient can accept '
        'it after signing in with this exact verified email.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('in-app notifications'), findsNothing);
  });

  testWidgets('invite is disabled when 5 monitors are active', (tester) async {
    final fake = _FakeSharedAccessApi(
      members: [
        for (var index = 1; index <= 5; index++)
          _member(membershipId: 'm$index', email: 'monitor$index@example.com'),
      ],
      activeMonitorCountOverride: 5,
    );
    await _pumpAccess(tester, fake);

    expect(find.text('Monitor slots used (active + pending)'), findsOneWidget);
    expect(find.text('5 of 5'), findsOneWidget);
    final button = tester.widget<ElevatedButton>(
      find.byKey(const Key('shared-access-invite')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('revoke requires confirmation and removes the row on confirm', (
    tester,
  ) async {
    final fake = _FakeSharedAccessApi(
      members: [_member(membershipId: 'm1', email: 'monitor@example.com')],
    );
    await _pumpAccess(tester, fake);

    await tester.tap(find.byKey(const Key('shared-access-remove-m1')));
    await tester.pumpAndSettle();

    expect(find.text('Remove monitor@example.com?'), findsOneWidget);
    expect(fake.revokeCalls, isEmpty);

    await tester.tap(find.byKey(const Key('shared-access-cancel-remove')));
    await tester.pumpAndSettle();

    expect(fake.revokeCalls, isEmpty);
    expect(find.byKey(const Key('shared-access-member-m1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('shared-access-remove-m1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shared-access-confirm-remove')));
    await tester.pumpAndSettle();

    expect(fake.revokeCalls, ['m1']);
    expect(find.byKey(const Key('shared-access-member-m1')), findsNothing);
    expect(find.text('Access removed.'), findsOneWidget);
  });

  testWidgets('revoke failure keeps the row and shows the safe message', (
    tester,
  ) async {
    final fake = _FakeSharedAccessApi(
      members: [_member(membershipId: 'm1', email: 'monitor@example.com')],
    );
    fake.revokeFailure = const SharedAccessException(
      SharedAccessFailure.rejected,
    );
    await _pumpAccess(tester, fake);

    await tester.tap(find.byKey(const Key('shared-access-remove-m1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shared-access-confirm-remove')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('shared-access-member-m1')), findsOneWidget);
    expect(find.text('Access was not removed'), findsOneWidget);
    expect(
      find.text('We could not complete that request. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('approve confirms first, reviews, and marks the notification', (
    tester,
  ) async {
    final fake = _FakeSharedAccessApi(
      notifications: [
        _notification(
          id: 'n1',
          type: NotificationType.resultPending,
          sessionId: 7,
          payload: const <String, Object?>{'result_id': 'result-1'},
        ),
      ],
    );
    final opened = <int>[];
    await _pumpNotifications(tester, fake, onOpenIncubation: opened.add);

    await tester.tap(find.byKey(const Key('shared-access-approve-n1')));
    await tester.pumpAndSettle();

    expect(find.textContaining('as Completed'), findsOneWidget);
    expect(fake.reviewCalls, isEmpty);

    await tester.tap(find.byKey(const Key('shared-access-confirm-approve')));
    await tester.pumpAndSettle();

    expect(fake.reviewCalls, hasLength(1));
    expect(fake.reviewCalls.single.resultId, 'result-1');
    expect(fake.reviewCalls.single.approve, isTrue);
    expect(fake.reviewCalls.single.note, isNull);
    expect(
      fake.markCalls.any(
        (call) =>
            call.notificationId == 'n1' &&
            call.state == NotificationState.actioned,
      ),
      isTrue,
    );
    expect(find.text('Result approved'), findsOneWidget);
    expect(find.text('Reviewed'), findsOneWidget);
    expect(opened, isEmpty);
  });

  testWidgets('disapprove captures the optional reason', (tester) async {
    final fake = _FakeSharedAccessApi(
      notifications: [
        _notification(
          id: 'n1',
          type: NotificationType.resultPending,
          sessionId: 7,
          payload: const <String, Object?>{'result_id': 'result-1'},
        ),
      ],
    );
    await _pumpNotifications(tester, fake, onOpenIncubation: (_) {});

    await tester.tap(find.byKey(const Key('shared-access-disapprove-n1')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('shared-access-disapprove-reason')),
      'Count looks too high',
    );
    await tester.tap(find.byKey(const Key('shared-access-confirm-disapprove')));
    await tester.pumpAndSettle();

    expect(fake.reviewCalls, hasLength(1));
    expect(fake.reviewCalls.single.resultId, 'result-1');
    expect(fake.reviewCalls.single.approve, isFalse);
    expect(fake.reviewCalls.single.note, 'Count looks too high');
    expect(find.text('Result returned'), findsOneWidget);
  });

  testWidgets('tapping a non-actionable notification opens the incubation', (
    tester,
  ) async {
    final fake = _FakeSharedAccessApi(
      notifications: [
        _notification(
          id: 'n2',
          type: NotificationType.invitationAccepted,
          sessionId: 42,
        ),
      ],
    );
    final opened = <int>[];
    await _pumpNotifications(tester, fake, onOpenIncubation: opened.add);

    await tester.tap(find.byKey(const Key('shared-access-notification-n2')));
    await tester.pumpAndSettle();

    expect(opened, [42]);
    expect(
      fake.markCalls.any(
        (call) =>
            call.notificationId == 'n2' && call.state == NotificationState.read,
      ),
      isTrue,
    );
  });

  testWidgets('monitor banner shows the owner and read-only wording', (
    tester,
  ) async {
    await _pump(
      tester,
      const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(16),
          child: MonitorBanner(ownerLabel: 'Kath'),
        ),
      ),
    );
    final semantics = tester.ensureSemantics();

    expect(find.textContaining("Kath's incubator"), findsOneWidget);
    expect(find.textContaining('View only'), findsOneWidget);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('View only')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('both owner screens render at 320 px and 2x text without error', (
    tester,
  ) async {
    final fake = _FakeSharedAccessApi(
      members: [
        for (var index = 1; index <= 5; index++)
          _member(membershipId: 'm$index', email: 'monitor$index@example.com'),
        _member(
          membershipId: 'm6',
          email: 'pending@example.com',
          status: MembershipStatus.pending,
          expiresAt: DateTime(2026, 11, 14),
        ),
      ],
      activeMonitorCountOverride: 5,
      notifications: [
        _notification(
          id: 'n1',
          type: NotificationType.resultPending,
          sessionId: 7,
          payload: const <String, Object?>{'result_id': 'result-1'},
        ),
        _notification(
          id: 'n2',
          type: NotificationType.invitationAccepted,
          sessionId: 42,
          state: NotificationState.read,
          createdAt: DateTime(2026, 11, 6, 9),
        ),
      ],
    );

    await _pumpAccess(tester, fake, width: 320, scale: 2);
    expect(tester.takeException(), isNull);

    await _pumpNotifications(
      tester,
      fake,
      onOpenIncubation: (_) {},
      width: 320,
      scale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
