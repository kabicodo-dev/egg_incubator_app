import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/services/shared_incubation_access_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _sensitiveServerText = 'sensitive-provider-debug-text';

Map<String, dynamic> _memberJson({
  String? membershipId = 'membership-1',
  String email = 'monitor@example.invalid',
  String? userId = 'user-2',
  String role = 'monitor',
  String status = 'active',
  Object? invitedAt = '2026-11-07T10:00:00Z',
  Object? acceptedAt = '2026-11-07T11:00:00Z',
  Object? expiresAt = '2026-11-14T10:00:00Z',
}) {
  return {
    'membership_id': membershipId,
    'email': email,
    'user_id': userId,
    'role': role,
    'status': status,
    'invited_at': invitedAt,
    'accepted_at': acceptedAt,
    'expires_at': expiresAt,
  };
}

Map<String, dynamic> _resultJson({
  String? resultId = 'result-1',
  Object? sessionId = 42,
  String submittedBy = 'user-2',
  Object? submittedAt = '2026-11-07T12:00:00Z',
  Object? eggsHatched = 8,
  String status = 'approved',
  String? reviewedBy = 'owner-1',
  Object? reviewedAt = '2026-11-07T13:00:00Z',
  String? reviewNote = 'Looks correct.',
}) {
  return {
    'result_id': resultId,
    'session_id': sessionId,
    'submitted_by': submittedBy,
    'submitted_at': submittedAt,
    'eggs_hatched': eggsHatched,
    'status': status,
    'reviewed_by': reviewedBy,
    'reviewed_at': reviewedAt,
    'review_note': reviewNote,
  };
}

Map<String, dynamic> _notificationJson({
  String? notificationId = 'notification-1',
  String type = 'result_pending',
  Object? sessionId = '42',
  String state = 'unread',
  Object? createdAt = '2026-11-07T12:30:00Z',
  Object? payload = const {'result_id': 'result-1'},
}) {
  return {
    'notification_id': notificationId,
    'type': type,
    'session_id': sessionId,
    'action_state': state,
    'created_at': createdAt,
    'payload': payload,
  };
}

void main() {
  group('enum wire mapping', () {
    test('known values map to their typed values', () {
      expect(AccessRole.fromWire('owner'), AccessRole.owner);
      expect(AccessRole.fromWire(' MONITOR '), AccessRole.monitor);
      expect(MembershipStatus.fromWire('pending'), MembershipStatus.pending);
      expect(MembershipStatus.fromWire('active'), MembershipStatus.active);
      expect(ResultStatus.fromWire('approved'), ResultStatus.approved);
      expect(ResultStatus.fromWire('returned'), ResultStatus.returned);
      expect(
        NotificationState.fromWire('dismissed'),
        NotificationState.dismissed,
      );
      expect(
        NotificationType.fromWire('invitation_accepted'),
        NotificationType.invitationAccepted,
      );
    });

    test('unknown or missing values use safe fallbacks only', () {
      expect(AccessRole.fromWire('auditor'), AccessRole.monitor);
      expect(AccessRole.fromWire(null), AccessRole.monitor);
      expect(MembershipStatus.fromWire('mystery'), MembershipStatus.expired);
      expect(MembershipStatus.fromWire(null), MembershipStatus.expired);
      expect(
        ResultStatus.fromWire('mystery'),
        ResultStatus.pendingOwnerConfirmation,
      );
      expect(
        ResultStatus.fromWire(null),
        ResultStatus.pendingOwnerConfirmation,
      );
      expect(NotificationState.fromWire('mystery'), NotificationState.unread);
      expect(NotificationState.fromWire(null), NotificationState.unread);
      expect(NotificationType.fromWire('mystery'), NotificationType.unknown);
      expect(NotificationType.fromWire(null), NotificationType.unknown);
    });
  });

  group('IncubationMember', () {
    test('parses a complete member row', () {
      final member = IncubationMember.fromJson(_memberJson());

      expect(member.membershipId, 'membership-1');
      expect(member.email, 'monitor@example.invalid');
      expect(member.userId, 'user-2');
      expect(member.role, AccessRole.monitor);
      expect(member.status, MembershipStatus.active);
      expect(member.invitedAt, DateTime.utc(2026, 11, 7, 10));
      expect(member.acceptedAt, DateTime.utc(2026, 11, 7, 11));
      expect(member.expiresAt, DateTime.utc(2026, 11, 14, 10));
    });

    test('unknown role and status never grant access', () {
      final member = IncubationMember.fromJson(
        _memberJson(role: 'auditor', status: 'mystery'),
      );

      expect(member.role, AccessRole.monitor);
      expect(member.status, MembershipStatus.expired);
    });

    test('missing membership id throws FormatException', () {
      expect(
        () => IncubationMember.fromJson(_memberJson(membershipId: null)),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => SharedAccessResponseParser.parseMember({
          'member': _memberJson(membershipId: null),
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('bad dates are ignored instead of crashing', () {
      final member = IncubationMember.fromJson(
        _memberJson(invitedAt: 'not-a-date', acceptedAt: null, expiresAt: 99),
      );

      expect(member.invitedAt, isNull);
      expect(member.acceptedAt, isNull);
      expect(member.expiresAt, isNull);
    });

    test('parseMember unwraps member/membership/data envelopes', () {
      expect(
        SharedAccessResponseParser.parseMember({
          'ok': true,
          'member': _memberJson(membershipId: 'from-member'),
        }).membershipId,
        'from-member',
      );
      expect(
        SharedAccessResponseParser.parseMember({
          'ok': true,
          'data': _memberJson(membershipId: 'from-data'),
        }).membershipId,
        'from-data',
      );
      expect(
        SharedAccessResponseParser.parseMember(
          _memberJson(membershipId: 'direct'),
        ).membershipId,
        'direct',
      );
      expect(SharedAccessResponseParser.tryParseMember({'ok': true}), isNull);
    });
  });

  group('AccessList', () {
    test('parses owner, members, declared count and limit', () {
      final access = AccessList.fromJson({
        'owner_user_id': 'owner-1',
        'members': [
          _memberJson(membershipId: 'active-1'),
          _memberJson(
            membershipId: 'pending-1',
            email: 'pending@example.invalid',
            status: 'pending',
            userId: null,
          ),
        ],
        'active_monitor_count': 1,
        'monitor_limit': 5,
      });

      expect(access.ownerUserId, 'owner-1');
      expect(access.members, hasLength(2));
      expect(access.members.first.membershipId, 'active-1');
      expect(access.activeMonitorCount, 1);
      expect(access.monitorLimit, 5);
    });

    test('computes active monitors and defaults the limit to 5', () {
      final access = AccessList.fromJson({
        'owner_user_id': 'owner-1',
        'members': [
          _memberJson(membershipId: 'active-1'),
          _memberJson(
            membershipId: 'revoked-1',
            status: 'revoked',
            userId: null,
          ),
        ],
      });

      expect(access.activeMonitorCount, 1);
      expect(access.monitorLimit, 5);
    });

    test('parseAccessList unwraps access and data envelopes', () {
      final payload = {
        'owner_user_id': 'owner-1',
        'members': [_memberJson()],
        'active_monitor_count': 1,
      };

      expect(
        SharedAccessResponseParser.parseAccessList({
          'ok': true,
          'access': payload,
        }).ownerUserId,
        'owner-1',
      );
      expect(
        SharedAccessResponseParser.parseAccessList({
          'ok': true,
          'data': payload,
        }).ownerUserId,
        'owner-1',
      );
    });

    test('raw member list derives the owner from the owner row', () {
      final access = SharedAccessResponseParser.parseAccessList([
        _memberJson(
          membershipId: 'owner-membership',
          email: 'owner@example.invalid',
          userId: 'owner-1',
          role: 'owner',
        ),
        _memberJson(membershipId: 'monitor-membership'),
      ]);

      expect(access.ownerUserId, 'owner-1');
      expect(access.members, hasLength(2));
      expect(access.activeMonitorCount, 1);
    });

    test('missing owner id throws FormatException', () {
      expect(
        () => AccessList.fromJson({
          'members': [_memberJson()],
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => SharedAccessResponseParser.parseAccessList({
          'members': [_memberJson()],
        }),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => SharedAccessResponseParser.parseAccessList({
          'ok': true,
          'access': {
            'members': [_memberJson()],
          },
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('owner payload keeps the id and matches only that account', () {
      final access = AccessList.fromJson({
        'owner_user_id': 'owner-1',
        'members': [_memberJson()],
      });

      expect(access.ownerUserId, 'owner-1');
      expect(access.ownerUserIdRedacted, isFalse);
      expect(access.isOwnedBy('owner-1'), isTrue);
      expect(access.isOwnedBy('user-2'), isFalse);
      expect(access.isOwnedBy(null), isFalse);
    });

    test('redacted owner payload is valid and never a match', () {
      final access = AccessList.fromJson({
        'owner_user_id': null,
        'owner_user_id_redacted': true,
        'members': [_memberJson()],
      });

      expect(access.ownerUserId, isNull);
      expect(access.ownerUserIdRedacted, isTrue);
      expect(access.members, hasLength(1));
      expect(access.isOwnedBy('owner-1'), isFalse);
      expect(access.isOwnedBy(''), isFalse);
      expect(access.isOwnedBy(null), isFalse);
    });

    test('redacted access/data envelopes parse without an owner id', () {
      final payload = {
        'owner_user_id': '',
        'owner_user_id_redacted': 'true',
        'members': [_memberJson()],
        'monitor_count': 1,
      };

      final nested = SharedAccessResponseParser.parseAccessList({
        'ok': true,
        'access': payload,
      });
      final data = SharedAccessResponseParser.parseAccessList({
        'ok': true,
        'data': payload,
      });

      for (final access in [nested, data]) {
        expect(access.ownerUserId, isNull);
        expect(access.ownerUserIdRedacted, isTrue);
        expect(access.slotsUsed, 1);
      }
    });

    test('explicit redaction wins over a leaked owner id', () {
      final access = AccessList.fromJson({
        'owner_user_id': 'owner-1',
        'owner_user_id_redacted': true,
        'members': [_memberJson()],
      });

      expect(access.ownerUserId, isNull);
      expect(access.ownerUserIdRedacted, isTrue);
      expect(access.isOwnedBy('owner-1'), isFalse);
    });

    test('owner display label is neutral, never blank or an id', () {
      const accountId = '0b9f0c4e-6f8a-4d3e-9a11-2c7d6e5f4a3b';

      expect(sharedOwnerDisplayLabel(null), 'Owner');
      expect(sharedOwnerDisplayLabel('   '), 'Owner');
      expect(sharedOwnerDisplayLabel(accountId), 'Owner');
      expect(sharedOwnerDisplayLabel('Kath'), 'Kath');
    });

    test('non-list members are refused defensively', () {
      expect(
        () => AccessList.fromJson({
          'owner_user_id': 'owner-1',
          'members': 'not-a-list',
        }),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('IncubationResultSummary', () {
    test('parses a reviewed result', () {
      final result = IncubationResultSummary.fromJson(_resultJson());

      expect(result.resultId, 'result-1');
      expect(result.sessionId, 42);
      expect(result.submittedBy, 'user-2');
      expect(result.submittedAt, DateTime.utc(2026, 11, 7, 12));
      expect(result.eggsHatched, 8);
      expect(result.status, ResultStatus.approved);
      expect(result.reviewedBy, 'owner-1');
      expect(result.reviewedAt, DateTime.utc(2026, 11, 7, 13));
      expect(result.reviewNote, 'Looks correct.');
    });

    test('numeric strings are accepted for ids and counts', () {
      final result = SharedAccessResponseParser.parseResult({
        'ok': true,
        'result': _resultJson(sessionId: '77', eggsHatched: '9'),
      });

      expect(result.sessionId, 77);
      expect(result.eggsHatched, 9);
    });

    test('unknown status is never treated as approved', () {
      final result = IncubationResultSummary.fromJson(
        _resultJson(status: 'mystery'),
      );

      expect(result.status, ResultStatus.pendingOwnerConfirmation);
    });

    test('missing required ids throw FormatException', () {
      expect(
        () => IncubationResultSummary.fromJson(_resultJson(resultId: null)),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => IncubationResultSummary.fromJson(_resultJson(sessionId: null)),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => IncubationResultSummary.fromJson(_resultJson(eggsHatched: null)),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => SharedAccessResponseParser.parseResult({
          'result': _resultJson(resultId: null),
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('parseResults accepts wrappers and raw lists', () {
      expect(
        SharedAccessResponseParser.parseResults({
          'results': [_resultJson(), _resultJson(resultId: 'result-2')],
        }),
        hasLength(2),
      );
      expect(
        SharedAccessResponseParser.parseResults([_resultJson()]),
        hasLength(1),
      );
    });
  });

  group('IncubationNotification', () {
    test('parses a notification with payload ids only', () {
      final notification = IncubationNotification.fromJson(_notificationJson());

      expect(notification.id, 'notification-1');
      expect(notification.type, NotificationType.resultPending);
      expect(notification.sessionId, 42);
      expect(notification.actionState, NotificationState.unread);
      expect(notification.createdAt, DateTime.utc(2026, 11, 7, 12, 30));
      expect(notification.payload['result_id'], 'result-1');
    });

    test('unknown type and state use safe fallbacks', () {
      final notification = IncubationNotification.fromJson(
        _notificationJson(type: 'mystery', state: 'mystery'),
      );

      expect(notification.type, NotificationType.unknown);
      expect(notification.actionState, NotificationState.unread);
    });

    test('missing notification id throws FormatException', () {
      expect(
        () => IncubationNotification.fromJson(
          _notificationJson(notificationId: null),
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => SharedAccessResponseParser.parseNotification({
          'notification': _notificationJson(notificationId: null),
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('parseNotifications accepts object and list wrappers', () {
      final wrapped = SharedAccessResponseParser.parseNotifications({
        'ok': true,
        'notifications': [
          _notificationJson(),
          _notificationJson(notificationId: 'notification-2'),
        ],
      });
      final raw = SharedAccessResponseParser.parseNotifications([
        _notificationJson(),
      ]);

      expect(wrapped, hasLength(2));
      expect(raw, hasLength(1));
      expect(
        SharedAccessResponseParser.tryParseNotification({'ok': true}),
        isNull,
      );
    });
  });

  group('validation helpers', () {
    test('valid email addresses are accepted', () {
      expect(isValidEmail('farmer@example.invalid'), isTrue);
      expect(isValidEmail('  farmer@example.invalid  '), isTrue);
      expect(isValidEmail('owner+monitor@farm.co'), isTrue);
    });

    test('invalid email addresses are refused', () {
      for (final email in [
        '',
        'missing-at',
        'person@',
        '@example.invalid',
        'a b@example.invalid',
        'person@example',
      ]) {
        expect(isValidEmail(email), isFalse, reason: email);
      }
    });

    test('egg counts are bounded by zero and the batch quantity', () {
      expect(isValidEggCount(0, 0), isTrue);
      expect(isValidEggCount(0, 6), isTrue);
      expect(isValidEggCount(6, 6), isTrue);
      expect(isValidEggCount(7, 6), isFalse);
      expect(isValidEggCount(-1, 6), isFalse);
      expect(isValidEggCount(0, -1), isFalse);
    });
  });

  group('safe failure handling', () {
    test('every failure message is safe and non-empty', () {
      for (final failure in SharedAccessFailure.values) {
        final exception = SharedAccessException(failure);
        expect(exception.message, isNotEmpty, reason: failure.name);
        expect(exception.toString(), exception.message);
        expect(
          exception.toString(),
          isNot(contains(_sensitiveServerText)),
          reason: failure.name,
        );
        expect(
          exception.toString(),
          isNot(contains('postgres')),
          reason: failure.name,
        );
      }
    });

    test('server codes map to typed failures', () {
      const cases = {
        'not_authenticated': SharedAccessFailure.notAuthenticated,
        'not_authorized': SharedAccessFailure.notAuthorized,
        'monitor_limit_reached': SharedAccessFailure.monitorLimitReached,
        'invitation_expired': SharedAccessFailure.invitationExpired,
        'email_not_verified': SharedAccessFailure.emailNotVerified,
        'open_result_exists': SharedAccessFailure.openResultExists,
        'invalid_quantity': SharedAccessFailure.invalidQuantity,
        'invalid_email': SharedAccessFailure.invalidEmail,
        'PGRST301': SharedAccessFailure.notAuthenticated,
        '42501': SharedAccessFailure.notAuthorized,
      };

      cases.forEach((code, failure) {
        expect(
          SharedAccessResponseParser.exceptionForCode(code).failure,
          failure,
          reason: code,
        );
      });
      expect(
        SharedAccessResponseParser.exceptionForCode('unknown-code').failure,
        SharedAccessFailure.rejected,
      );
    });

    test('failure envelopes throw without leaking server text', () {
      expect(
        () => SharedAccessResponseParser.throwIfFailure({
          'ok': false,
          'code': 'monitor_limit_reached',
          'message': _sensitiveServerText,
        }),
        throwsA(
          isA<SharedAccessException>()
              .having(
                (error) => error.failure,
                'failure',
                SharedAccessFailure.monitorLimitReached,
              )
              .having(
                (error) => error.toString(),
                'message',
                isNot(contains(_sensitiveServerText)),
              ),
        ),
      );

      expect(
        () => SharedAccessResponseParser.throwIfFailure({
          'ok': false,
          'error': {'code': 'invitation_expired'},
        }),
        throwsA(
          isA<SharedAccessException>().having(
            (error) => error.failure,
            'failure',
            SharedAccessFailure.invitationExpired,
          ),
        ),
      );

      expect(
        () => SharedAccessResponseParser.throwIfFailure({
          'ok': true,
          'member': _memberJson(),
        }),
        returnsNormally,
      );
    });

    test('Postgrest errors map to safe failures without raw text', () {
      expect(
        SharedAccessResponseParser.exceptionForError(
          const PostgrestException(
            message: '$_sensitiveServerText not_authorized',
            code: '42501',
          ),
        ).failure,
        SharedAccessFailure.notAuthorized,
      );
      expect(
        SharedAccessResponseParser.exceptionForError(
          const PostgrestException(
            message: _sensitiveServerText,
            code: 'XX000',
          ),
        ).failure,
        SharedAccessFailure.rejected,
      );
      expect(
        SharedAccessResponseParser.exceptionForError(
          const PostgrestException(
            message: _sensitiveServerText,
            code: 'XX000',
          ),
        ).toString(),
        isNot(contains(_sensitiveServerText)),
      );
    });

    test('auth and network errors map safely', () {
      expect(
        SharedAccessResponseParser.exceptionForError(
          const AuthException(
            '$_sensitiveServerText email_not_confirmed',
            code: 'email_not_confirmed',
          ),
        ).failure,
        SharedAccessFailure.emailNotVerified,
      );
      expect(
        SharedAccessResponseParser.exceptionForError(
          const AuthException(_sensitiveServerText, statusCode: '401'),
        ).failure,
        SharedAccessFailure.notAuthenticated,
      );
      expect(
        SharedAccessResponseParser.exceptionForError(
          AuthRetryableFetchException(message: _sensitiveServerText),
        ).failure,
        SharedAccessFailure.unavailable,
      );
      expect(
        SharedAccessResponseParser.exceptionForError(
          Exception(_sensitiveServerText),
        ).failure,
        SharedAccessFailure.unavailable,
      );
    });
  });
}
