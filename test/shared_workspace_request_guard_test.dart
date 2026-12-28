import 'dart:async';

import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/services/shared_workspace_request_guard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _SignedInAuth implements AccountAuthenticator, AccountSessionIdentity {
  _SignedInAuth(this._statusChanges);

  final StreamController<AccountAuthStatus> _statusChanges;

  @override
  AccountAuthStatus get status => AccountAuthStatus.signedIn;

  @override
  String? get accountIdentity => 'account-1';

  @override
  Stream<AccountAuthStatus> get statusChanges => _statusChanges.stream;

  @override
  Future<AccountAuthStatus> signUp({
    required String email,
    required String password,
  }) async => status;

  @override
  Future<AccountAuthStatus> signIn({
    required String email,
    required String password,
  }) async => status;

  @override
  Future<void> signOut() async {}
}

void main() {
  late StreamController<AccountAuthStatus> statusChanges;
  late SharedWorkspaceRequestGuard guard;

  setUp(() {
    statusChanges = StreamController<AccountAuthStatus>.broadcast();
    guard = SharedWorkspaceRequestGuard(_SignedInAuth(statusChanges));
  });

  tearDown(() async {
    guard.dispose();
    await statusChanges.close();
  });

  Future<Object> guardedFailure(Future<Object?> Function() request) async {
    try {
      await guard.read(request);
    } catch (error) {
      return error;
    }
    fail('Expected the guard to reject this request');
  }

  test('PGRST202 means the workspace RPC is missing', () async {
    final error = await guardedFailure(
      () async => throw PostgrestException(
        message: 'Could not find the function public.shared_get_workspace',
        code: 'PGRST202',
      ),
    );
    expect(error, isA<WorkspaceRpcMissing>());
    expect((error as WorkspaceRpcMissing).code, 'PGRST202');
  });

  test('HTTP 404 means the workspace RPC is missing', () async {
    final error = await guardedFailure(
      () async => throw PostgrestException(
        message: 'Could not find the function public.shared_get_workspace',
        code: '404',
      ),
    );
    expect(error, isA<WorkspaceRpcMissing>());
    expect((error as WorkspaceRpcMissing).code, '404');
  });

  test(
    'message-only missing function means the workspace RPC is missing',
    () async {
      final error = await guardedFailure(
        () async => throw PostgrestException(
          message: 'Could not find the function public.shared_get_workspace',
        ),
      );
      expect(error, isA<WorkspaceRpcMissing>());
    },
  );

  test('other PostgREST errors stay unavailable, not missing', () async {
    final error = await guardedFailure(
      () async => throw PostgrestException(
        message: 'permission denied for function shared_get_workspace',
        code: '42501',
      ),
    );
    expect(error, isA<SharedWorkspaceUnavailable>());
    expect(error, isNot(isA<WorkspaceRpcMissing>()));
  });

  test('non-PostgREST failures stay unavailable, not missing', () async {
    final error = await guardedFailure(
      () async => throw StateError('network or parse failure'),
    );
    expect(error, isA<SharedWorkspaceUnavailable>());
    expect(error, isNot(isA<WorkspaceRpcMissing>()));
    expect((error as SharedWorkspaceUnavailable).transient, isFalse);
  });

  test(
    'a same-account token refresh does not discard an in-flight read',
    () async {
      final response = Completer<String>();
      final pending = guard.read(() => response.future);
      // TOKEN_REFRESHED / duplicate current snapshot: same user id, not a new
      // account session.
      statusChanges.add(AccountAuthStatus.signedIn);
      response.complete('scoped record');
      expect(await pending, 'scoped record');
    },
  );

  test('a transient transport failure is marked for one retry', () async {
    final error = await guardedFailure(
      () async => throw TimeoutException('connection timed out'),
    );
    expect(error, isA<SharedWorkspaceUnavailable>());
    expect((error as SharedWorkspaceUnavailable).transient, isTrue);
  });
}
