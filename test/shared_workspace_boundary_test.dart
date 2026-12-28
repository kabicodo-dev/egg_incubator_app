import 'dart:async';

import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/services/shared_workspace_request_guard.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth implements AccountAuthenticator, AccountSessionIdentity {
  final events = StreamController<AccountAuthStatus>.broadcast(sync: true);
  @override
  AccountAuthStatus status = AccountAuthStatus.signedIn;
  @override
  String? accountIdentity = 'owner';
  @override
  Stream<AccountAuthStatus> get statusChanges => events.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('canonical shared session identities', () {
    test('small IDs bridge exactly without changing wire identity', () {
      final id = SharedSessionId.parse('7');
      expect(id.value, '7');
      expect(id.exactLegacyInt, 7);
      expect(id, SharedSessionId.parse('7'));
      expect(id.hashCode, SharedSessionId.parse('7').hashCode);
    });

    test('large bigint IDs survive exactly but cannot enter legacy UI', () {
      for (final value in ['9007199254740992', '9223372036854775807']) {
        final id = SharedSessionId.parse(value);
        expect(id.value, value);
        expect(id.exactLegacyInt, isNull);
      }
      expect(
        SharedSessionId.parse('9007199254740991').exactLegacyInt,
        9007199254740991,
      );
    });

    test('rejects rounded, aliased, malformed and out-of-range IDs', () {
      for (final value in <Object?>[
        null,
        7,
        7.0,
        9007199254740992,
        '',
        '0',
        '-1',
        '+1',
        '01',
        ' 7',
        '7 ',
        '7\n',
        '1e3',
        '7.0',
        '9223372036854775808',
      ]) {
        expect(() => SharedSessionId.parse(value), throwsFormatException);
      }
    });
  });

  group('account/session response isolation', () {
    late _Auth auth;
    late SharedWorkspaceRequestGuard guard;
    setUp(() {
      auth = _Auth();
      guard = SharedWorkspaceRequestGuard(auth);
    });
    tearDown(() async {
      guard.dispose();
      await auth.events.close();
    });

    test('returns a response for the unchanged verified session', () async {
      expect(await guard.read(() async => 'scoped record'), 'scoped record');
    });

    test(
      'initial current-status snapshot does not invalidate first read',
      () async {
        final response = Completer<String>();
        final pending = guard.read(() => response.future);
        auth.events.add(AccountAuthStatus.signedIn);
        response.complete('scoped record');
        expect(await pending, 'scoped record');
      },
    );

    test('same-account refresh keeps a pending response', () async {
      auth.events.add(AccountAuthStatus.signedIn);
      final response = Completer<String>();
      final pending = guard.read(() => response.future);
      // A token refresh re-emits signedIn for the same account; it is not an
      // account change and must not reject the in-flight read.
      auth.events.add(AccountAuthStatus.signedIn);
      response.complete('current session record');
      expect(await pending, 'current session record');
    });

    test('signed-out or unverified callers never invoke a request', () async {
      for (final status in [
        AccountAuthStatus.signedOut,
        AccountAuthStatus.verificationRequired,
      ]) {
        auth.status = status;
        var called = false;
        await expectLater(
          guard.read(() async => called = true),
          throwsA(isA<SharedWorkspaceUnavailable>()),
        );
        expect(called, isFalse);
      }
    });

    test(
      'identity changes discard a pending response without an event',
      () async {
        final response = Completer<String>();
        final pending = guard.read(() => response.future);
        auth.accountIdentity = 'monitor';
        response.complete('private owner response');
        await expectLater(pending, throwsA(isA<SharedWorkspaceUnavailable>()));
      },
    );

    test('sign-out and same-account sign-in discard old responses', () async {
      final response = Completer<String>();
      final pending = guard.read(() => response.future);
      auth.events.add(AccountAuthStatus.signedOut);
      auth.events.add(AccountAuthStatus.signedIn);
      response.complete('old session record');
      await expectLater(pending, throwsA(isA<SharedWorkspaceUnavailable>()));
    });

    test('missing identity never invokes the request', () async {
      auth.accountIdentity = null;
      var called = false;
      await expectLater(
        guard.read(() async => called = true),
        throwsA(isA<SharedWorkspaceUnavailable>()),
      );
      expect(called, isFalse);
    });

    test('provider errors expose no raw payload', () async {
      try {
        await guard.read<String>(
          () async => throw StateError('private server payload'),
        );
        fail('Expected unavailable');
      } on SharedWorkspaceUnavailable catch (error) {
        expect(error.toString(), isNot(contains('private server payload')));
      }
    });

    test('disposing discards a pending response', () async {
      final response = Completer<String>();
      final pending = guard.read(() => response.future);
      guard.dispose();
      response.complete('disposed record');
      await expectLater(pending, throwsA(isA<SharedWorkspaceUnavailable>()));
    });

    test('stream errors close the boundary', () async {
      auth.events.addError(StateError('private auth payload'));
      await expectLater(
        guard.read(() async => 'record'),
        throwsA(isA<SharedWorkspaceUnavailable>()),
      );
    });
  });
}
