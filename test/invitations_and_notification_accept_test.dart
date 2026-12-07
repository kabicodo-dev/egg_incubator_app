import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/screens/shared_access/incubation_access_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/invitations_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/notifications_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/services/shared_incubation_access_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _membershipId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

class _FakeInvitations implements SharedInvitationsApi {
  _FakeInvitations({List<IncubationMember>? items})
    : items = <IncubationMember>[...?items];

  final List<IncubationMember> items;
  Object? failure;
  Object? acceptFailure;
  int listCalls = 0;
  final List<String> accepted = <String>[];

  @override
  Future<List<IncubationMember>> listMyInvitations() async {
    listCalls += 1;
    if (failure != null) throw failure!;
    return List<IncubationMember>.of(items);
  }

  @override
  Future<IncubationMember> acceptInvitation(String membershipId) async {
    if (acceptFailure != null) throw acceptFailure!;
    accepted.add(membershipId);
    final acceptedMember = IncubationMember(
      membershipId: membershipId,
      email: 'monitor@example.invalid',
      role: AccessRole.monitor,
      status: MembershipStatus.active,
      canAccept: false,
      sessionId: 7,
      invitedAt: DateTime(2026, 12, 7),
      expiresAt: DateTime(2026, 12, 14),
      acceptedAt: DateTime(2026, 12, 8),
    );
    for (var index = 0; index < items.length; index++) {
      if (items[index].membershipId == membershipId) {
        items[index] = acceptedMember;
      }
    }
    return acceptedMember;
  }
}

class _FakeNotifications implements SharedAccessApi, SharedInvitationsApi {
  _FakeNotifications({
    List<IncubationNotification>? notifications,
    List<IncubationMember>? invitations,
  }) : notifications = <IncubationNotification>[...?notifications],
       invitations = <IncubationMember>[...?invitations];

  final List<IncubationNotification> notifications;
  final List<IncubationMember> invitations;
  Object? acceptFailure;
  int listNotificationCalls = 0;
  final List<String> acceptCalls = <String>[];
  final List<({String id, NotificationState state})> markCalls = [];

  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async {
    listNotificationCalls += 1;
    return List<IncubationNotification>.of(notifications);
  }

  @override
  Future<List<IncubationMember>> listMyInvitations() async =>
      List<IncubationMember>.of(invitations);

  @override
  Future<IncubationMember> acceptInvitation(String membershipId) async {
    acceptCalls.add(membershipId);
    if (acceptFailure != null) throw acceptFailure!;
    return IncubationMember(
      membershipId: membershipId,
      email: 'monitor@example.invalid',
      role: AccessRole.monitor,
      status: MembershipStatus.active,
      sessionId: 7,
      acceptedAt: DateTime(2026, 12, 8),
    );
  }

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    markCalls.add((id: id, state: state));
  }

  @override
  Future<AccessList> listAccess(int sessionId) async => AccessList(
    ownerUserId: 'owner-user-id',
    members: const <IncubationMember>[],
    activeMonitorCount: 0,
    monitorLimit: 5,
  );

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<void> revokeMonitor(String membershipId) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) async {
    throw UnimplementedError('Not used by this test.');
  }
}

IncubationMember _pendingInvitation({
  String membershipId = _membershipId,
  AccessRole? inviterRole,
  String? species,
  int? quantity,
  bool? canAccept = true,
  DateTime? expiresAt,
}) {
  return IncubationMember(
    membershipId: membershipId,
    email: 'monitor@example.invalid',
    role: AccessRole.monitor,
    status: MembershipStatus.pending,
    sessionId: 7,
    canAccept: canAccept,
    inviterRole: inviterRole,
    batchSpecies: species,
    batchEggQuantity: quantity,
    invitedAt: DateTime(2026, 12, 7),
    expiresAt: expiresAt ?? DateTime(2027, 1, 7),
  );
}

IncubationNotification _invitationNotification({
  Map<String, Object?>? payload,
  NotificationState actionState = NotificationState.unread,
}) {
  return IncubationNotification(
    id: 'notice-invite',
    type: NotificationType.invitation,
    sessionId: 7,
    actionState: actionState,
    createdAt: DateTime(2026, 12, 7),
    payload: payload ?? const <String, Object?>{'membership_id': _membershipId},
  );
}

class _OfflineError implements Exception {
  @override
  String toString() => 'SocketException: Failed host lookup';
}

Future<void> _pumpInvitations(
  WidgetTester tester,
  SharedInvitationsApi api, {
  ValueChanged<int>? onOpenIncubation,
  ValueChanged<SharedSessionId>? onOpenExactIncubation,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: InvitationsScreen(
        api: api,
        onOpenIncubation: onOpenIncubation ?? (_) {},
        onOpenExactIncubation: onOpenExactIncubation,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpNotifications(
  WidgetTester tester,
  _FakeNotifications controller,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: NotificationsScreen(
        controller: controller,
        onOpenIncubation: (_) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('pending invitations', () {
    testWidgets('lists the batch summary, inviter role, expiry and Accept', (
      tester,
    ) async {
      await _pumpInvitations(
        tester,
        _FakeInvitations(
          items: [
            _pendingInvitation(
              inviterRole: AccessRole.owner,
              species: 'Chicken',
              quantity: 12,
              expiresAt: DateTime(2026, 12, 14),
            ),
          ],
        ),
      );

      expect(find.text('Pending invitations'), findsOneWidget);
      expect(find.text('Batch #7 · Chicken · 12 eggs'), findsOneWidget);
      expect(find.text('Invited by the batch owner'), findsOneWidget);
      expect(find.text('Invited as monitor · view only'), findsOneWidget);
      expect(find.text('Expires 14 Dec 2026'), findsOneWidget);
      expect(find.text('Accept invitation'), findsOneWidget);
      // No state is claimed before the server accepts.
      expect(find.text('Monitor access accepted'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an undeclared inviter role is not named', (tester) async {
      await _pumpInvitations(
        tester,
        _FakeInvitations(items: [_pendingInvitation()]),
      );

      expect(find.text('Invited by the owner'), findsOneWidget);
      expect(find.text('Invited by the batch owner'), findsNothing);
      expect(find.text('Invited by a monitor'), findsNothing);
    });

    testWidgets('a missing batch summary is not invented', (tester) async {
      await _pumpInvitations(
        tester,
        _FakeInvitations(items: [_pendingInvitation()]),
      );

      expect(find.text('Batch #7'), findsOneWidget);
      expect(find.text('Chicken'), findsNothing);
      expect(find.textContaining('eggs'), findsNothing);
      expect(
        find.text('Batch details appear after you accept.'),
        findsOneWidget,
      );
      expect(find.text('Expiry date unavailable'), findsNothing);
      expect(find.text('Accept invitation'), findsOneWidget);
    });

    testWidgets('accept success moves the invitation to accepted state', (
      tester,
    ) async {
      final api = _FakeInvitations(items: [_pendingInvitation()]);
      await _pumpInvitations(tester, api);

      await tester.tap(
        find.byKey(const Key('shared-invitation-accept-$_membershipId')),
      );
      await tester.pumpAndSettle();

      expect(api.accepted, [_membershipId]);
      expect(find.text('Invitation accepted'), findsOneWidget);
      expect(find.text('Monitor access accepted'), findsOneWidget);
      expect(find.text('Accept invitation'), findsNothing);
      expect(find.text('Open incubation'), findsOneWidget);
      expect(find.text('Pending invitations'), findsNothing);
    });

    testWidgets('accept failure is honest and keeps the pending invitation', (
      tester,
    ) async {
      final api = _FakeInvitations(items: [_pendingInvitation()])
        ..acceptFailure = const SharedAccessException(
          SharedAccessFailure.invitationExpired,
        );
      await _pumpInvitations(tester, api);

      await tester.tap(
        find.byKey(const Key('shared-invitation-accept-$_membershipId')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Invitation not accepted'), findsOneWidget);
      expect(
        find.text(
          'That invitation has expired. Ask the owner to send a new one.',
        ),
        findsOneWidget,
      );
      expect(find.text('Accept invitation'), findsOneWidget);
      expect(find.text('Monitor access accepted'), findsNothing);
      expect(find.text('Open incubation'), findsNothing);
    });

    testWidgets('an undeployed endpoint shows the unavailable state', (
      tester,
    ) async {
      await _pumpInvitations(
        tester,
        _FakeInvitations()
          ..failure = const SharedAccessException(
            SharedAccessFailure.unavailable,
          ),
      );

      expect(find.text('Invitations are not available yet'), findsOneWidget);
      expect(find.byKey(const Key('invitations-unavailable')), findsOneWidget);
      expect(find.text('Accept invitation'), findsNothing);
      expect(find.textContaining('Batch #'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'an offline read offers retry without claiming unavailability',
      (tester) async {
        await _pumpInvitations(
          tester,
          _FakeInvitations()..failure = _OfflineError(),
        );

        expect(find.text('Invitations not loaded'), findsOneWidget);
        expect(
          find.textContaining('could not reach the network'),
          findsOneWidget,
        );
        expect(find.text('Invitations are not available yet'), findsNothing);
        expect(find.byKey(const Key('invitations-unavailable')), findsNothing);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.textContaining('Batch #'), findsNothing);
      },
    );

    testWidgets('a malformed response is reported as unreadable, not missing', (
      tester,
    ) async {
      await _pumpInvitations(
        tester,
        _FakeInvitations()
          ..failure = const FormatException('Membership is missing an id.'),
      );

      expect(find.text('Invitations not loaded'), findsOneWidget);
      expect(find.textContaining('response could not be read'), findsOneWidget);
      expect(find.text('Invitations are not available yet'), findsNothing);
      expect(find.textContaining('Membership is missing an id.'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('an empty account shows no fabricated invitation', (
      tester,
    ) async {
      await _pumpInvitations(tester, _FakeInvitations());

      expect(find.text('No pending invitations'), findsOneWidget);
      expect(find.textContaining('Batch #'), findsNothing);
      expect(find.text('Accept invitation'), findsNothing);
      expect(find.text('Shared with you'), findsNothing);
    });

    testWidgets('an expired pending row cannot be accepted', (tester) async {
      await _pumpInvitations(
        tester,
        _FakeInvitations(items: [_pendingInvitation(canAccept: false)]),
      );

      expect(find.text('Accept invitation'), findsNothing);
      expect(find.textContaining('can no longer be accepted'), findsOneWidget);
    });
  });

  group('invitation notifications', () {
    testWidgets('render an Accept action that accepts through the service', (
      tester,
    ) async {
      final controller = _FakeNotifications(
        notifications: [_invitationNotification()],
        invitations: [_pendingInvitation()],
      );
      await _pumpNotifications(tester, controller);

      expect(find.text('Monitor invitation'), findsOneWidget);
      final button = find.byKey(
        const Key('shared-access-accept-invitation-notice-invite'),
      );
      expect(button, findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(controller.acceptCalls, [_membershipId]);
      expect(find.text('Invitation accepted'), findsOneWidget);
      expect(find.text('Accepted'), findsOneWidget);
      expect(
        controller.markCalls.any(
          (call) =>
              call.id == 'notice-invite' &&
              call.state == NotificationState.actioned,
        ),
        isTrue,
      );
      expect(
        find.byKey(const Key('shared-access-accept-invitation-notice-invite')),
        findsNothing,
      );
    });

    testWidgets(
      'an invitation actioned elsewhere shows Handled, not Accepted',
      (tester) async {
        final controller = _FakeNotifications(
          notifications: [
            _invitationNotification(actionState: NotificationState.actioned),
          ],
          invitations: [_pendingInvitation()],
        );
        await _pumpNotifications(tester, controller);

        expect(find.text('Handled'), findsOneWidget);
        expect(find.text('Accepted'), findsNothing);
        expect(find.byIcon(Icons.check_circle_outline), findsNothing);
        expect(find.text('Accept invitation'), findsNothing);
      },
    );

    testWidgets('a failed acceptance shows the safe message and no retry', (
      tester,
    ) async {
      final controller =
          _FakeNotifications(
              notifications: [_invitationNotification()],
              invitations: [_pendingInvitation()],
            )
            ..acceptFailure = const SharedAccessException(
              SharedAccessFailure.emailNotVerified,
            );
      await _pumpNotifications(tester, controller);

      await tester.tap(
        find.byKey(const Key('shared-access-accept-invitation-notice-invite')),
      );
      await tester.pumpAndSettle();

      expect(controller.acceptCalls, [_membershipId]);
      expect(find.text('Invitation not accepted'), findsOneWidget);
      expect(
        find.text(
          'Verify your email address before using shared incubator access.',
        ),
        findsOneWidget,
      );
      expect(find.text('Invitation accepted'), findsNothing);
      expect(find.text('Accepted'), findsNothing);
      expect(
        find.byKey(const Key('shared-access-accept-invitation-notice-invite')),
        findsOneWidget,
      );
    });

    testWidgets('a notification without a membership reference stays honest', (
      tester,
    ) async {
      final controller = _FakeNotifications(
        notifications: [
          _invitationNotification(payload: const <String, Object?>{}),
        ],
        invitations: [_pendingInvitation()],
      );
      await _pumpNotifications(tester, controller);

      await tester.tap(
        find.byKey(const Key('shared-access-accept-invitation-notice-invite')),
      );
      await tester.pumpAndSettle();

      expect(controller.acceptCalls, isEmpty);
      expect(find.text('Invitation not available'), findsOneWidget);
    });

    testWidgets('no Accept action is offered without an invitation port', (
      tester,
    ) async {
      final controller = _NotificationsOnlyApi(
        notifications: [_invitationNotification()],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            controller: controller,
            onOpenIncubation: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Monitor invitation'), findsOneWidget);
      expect(find.text('Accept invitation'), findsNothing);
    });
  });

  group('monitor slot counter', () {
    testWidgets('labels slots and uses the server active-plus-pending count', (
      tester,
    ) async {
      final api = _SlotApi(
        const AccessList(
          ownerUserId: 'owner-user-id',
          members: [
            IncubationMember(
              membershipId: 'm1',
              email: 'monitor@example.invalid',
              role: AccessRole.monitor,
              status: MembershipStatus.active,
            ),
            IncubationMember(
              membershipId: 'm2',
              email: 'pending@example.invalid',
              role: AccessRole.monitor,
              status: MembershipStatus.pending,
            ),
          ],
          activeMonitorCount: 1,
          monitorCount: 3,
          monitorLimit: 5,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: IncubationAccessScreen(
            controller: api,
            sessionId: 7,
            batchLabel: 'Batch #7',
            currentUserId: 'owner-user-id',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Monitor slots used (active + pending)'),
        findsOneWidget,
      );
      expect(find.text('3 of 5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('monitor_count wins over active_monitor_count', () {
      final access = AccessList.fromJson({
        'owner_user_id': 'owner-1',
        'members': [
          {
            'id': 'm1',
            'email': 'monitor@example.invalid',
            'role': 'monitor',
            'status': 'active',
          },
          {
            'id': 'm2',
            'email': 'pending@example.invalid',
            'role': 'monitor',
            'status': 'pending',
          },
        ],
        'active_monitor_count': 1,
        'monitor_count': 2,
      });

      expect(access.monitorCount, 2);
      expect(access.slotsUsed, 2);
      expect(access.activeMonitorCount, 1);
    });

    test('pending rows are counted when only active_monitor_count is sent', () {
      final access = AccessList.fromJson({
        'owner_user_id': 'owner-1',
        'members': [
          {
            'id': 'm1',
            'email': 'monitor@example.invalid',
            'role': 'monitor',
            'status': 'active',
          },
          {
            'id': 'm2',
            'email': 'pending@example.invalid',
            'role': 'monitor',
            'status': 'pending',
          },
        ],
        'active_monitor_count': 1,
      });

      expect(access.slotsUsed, 2);
    });
  });

  group('backend availability mapping', () {
    test('a missing RPC is reported as unavailable, not rejected', () {
      final failure = SharedAccessResponseParser.exceptionForError(
        PostgrestException(
          message:
              'Could not find the function public.shared_accept_invitation'
              '(p_membership_id) in the schema cache',
          code: 'PGRST202',
        ),
      );

      expect(failure.failure, SharedAccessFailure.unavailable);
      expect(sharedAccessIsUnavailable(failure), isTrue);
      expect(sharedAccessDisplayMessage(failure), contains('unavailable'));
    });

    test('offline and malformed reads are not reported as unavailable', () {
      expect(sharedAccessIsUnavailable(_OfflineError()), isFalse);
      expect(
        sharedAccessIsUnavailable(
          const FormatException('Access list member must be an object.'),
        ),
        isFalse,
      );
      expect(
        sharedAccessReadFailureOf(_OfflineError()),
        SharedAccessReadFailure.offline,
      );
      expect(
        sharedAccessReadFailureOf(
          const FormatException('Access list member must be an object.'),
        ),
        SharedAccessReadFailure.malformedPayload,
      );
      expect(
        sharedAccessReadFailureOf(
          const SharedAccessException(SharedAccessFailure.unavailable),
        ),
        SharedAccessReadFailure.unavailable,
      );
      expect(
        sharedAccessReadFailureOf(
          const SharedAccessException(SharedAccessFailure.notAuthorized),
        ),
        SharedAccessReadFailure.other,
      );
    });

    test('an invitation parser keeps declared inviter and batch summary', () {
      final member = IncubationMember.fromJson({
        'id': _membershipId,
        'invitee_email': 'monitor@example.invalid',
        'role': 'monitor',
        'status': 'pending',
        'session_id': '7',
        'can_accept': true,
        'inviter_role': 'owner',
        'egg_type': 'Chicken',
        'egg_quantity': 12,
        'expires_at': '2027-01-07T00:00:00Z',
      });

      expect(member.inviterRole, AccessRole.owner);
      expect(member.batchSpecies, 'Chicken');
      expect(member.batchEggQuantity, 12);
      expect(member.isOpenInvitation, isTrue);
    });

    test('an unknown inviter role is not guessed into owner', () {
      final member = IncubationMember.fromJson({
        'id': _membershipId,
        'role': 'monitor',
        'status': 'pending',
        'inviter_role': 'superuser',
      });

      expect(member.inviterRole, isNull);
    });
  });
}

class _SlotApi implements SharedAccessApi {
  _SlotApi(this.access);
  final AccessList access;

  @override
  Future<AccessList> listAccess(int sessionId) async => access;

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<void> revokeMonitor(String membershipId) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    throw UnimplementedError('Not used by this test.');
  }
}

class _NotificationsOnlyApi implements SharedAccessApi {
  _NotificationsOnlyApi({required List<IncubationNotification> notifications})
    : _notifications = notifications;

  final List<IncubationNotification> _notifications;

  @override
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async => _notifications;

  @override
  Future<AccessList> listAccess(int sessionId) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<void> revokeMonitor(String membershipId) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) async {
    throw UnimplementedError('Not used by this test.');
  }

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    throw UnimplementedError('Not used by this test.');
  }
}
