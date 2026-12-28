import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:egg_incubator_app/models/access_history.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/shared_workspace_request_guard.dart';

class Auth implements AccountAuthenticator, AccountSessionIdentity {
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

const big = '9007199254740993';
Map<String, dynamic> history() => {
  'api_version': 1,
  'session_id': big,
  'events': [
    <String, dynamic>{
      'id': '-9223372036854775808',
      'session_id': big,
      'actor_user_id': null,
      'target_user_id': null,
      'action': 'invite',
      'created_at': '2026-12-01T08:00:00+08:00',
    },
  ],
};

void main() {
  test('history preserves signed audit bigint and database audit offset', () {
    final events = parseAccessHistory(history(), SharedSessionId.parse(big));
    expect(events.single.id, '-9223372036854775808');
    expect(events.single.createdAt, DateTime.utc(2026, 12));
    expect(events.single.actorId, isNull);
    expect(events.single.targetId, isNull);
  });
  test('empty history stays empty, not fabricated current-state event', () {
    final raw = history()..['events'] = [];
    expect(parseAccessHistory(raw, SharedSessionId.parse(big)), isEmpty);
  });
  for (final invalid in [
    7,
    '00',
    '-0',
    '+1',
    '01',
    '9223372036854775808',
    '-9223372036854775809',
    '1\n',
  ]) {
    test('reject invalid audit ID $invalid', () {
      final raw = history();
      ((raw['events'] as List).single as Map)['id'] = invalid;
      expect(
        () => parseAccessHistory(raw, SharedSessionId.parse(big)),
        throwsFormatException,
      );
    });
  }
  test(
    'reject wrong scope, unknown action, extra private fields, missing offset and non UUID attribution',
    () {
      for (final entry in <String, Object?>{
        'session_id': '7',
        'action': 'private unknown text',
        'detail': 'private audit text',
        'created_at': '2026-12-01T00:00:00',
        'actor_user_id': 'owner@example.invalid',
      }.entries) {
        final raw = history();
        ((raw['events'] as List).single as Map)[entry.key] = entry.value;
        expect(
          () => parseAccessHistory(raw, SharedSessionId.parse(big)),
          throwsFormatException,
          reason: entry.key,
        );
      }
    },
  );
  test(
    'reject wrong version, numeric scope and unordered duplicate events',
    () {
      final id = SharedSessionId.parse(big);
      expect(
        () => parseAccessHistory(history()..['api_version'] = 2, id),
        throwsFormatException,
      );
      expect(
        () => parseAccessHistory(
          history()..['session_id'] = 9007199254740993,
          id,
        ),
        throwsFormatException,
      );
      final raw = history();
      (raw['events'] as List).add((raw['events'] as List).single);
      expect(() => parseAccessHistory(raw, id), throwsFormatException);
    },
  );
  test(
    'same client calls only narrow RPC with string ID; no raw audit select',
    () async {
      final auth = Auth();
      final client = SupabaseClient(
        'https://fixture.example.invalid',
        'fixture',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/rest/v1/rpc/shared_list_access_history');
          expect(jsonDecode(request.body), {'p_session_id': big});
          return http.Response(
            jsonEncode(history()),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final service = SharedWorkspaceService(client, auth);
      expect(identical(service.client, client), isTrue);
      expect(
        (await service.accessHistory(SharedSessionId.parse(big))).length,
        1,
      );
      service.dispose();
      await client.dispose();
      await auth.events.close();
    },
  );
  for (final sameAccount in [false, true]) {
    test(
      'late history rejected on ${sameAccount ? 'same-account reauthentication' : 'account switch'}',
      () async {
        final auth = Auth();
        final seen = Completer<void>();
        final response = Completer<http.Response>();
        final client = SupabaseClient(
          'https://fixture.example.invalid',
          'fixture',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((_) {
            seen.complete();
            return response.future;
          }),
        );
        final service = SharedWorkspaceService(client, auth);
        final pending = service.accessHistory(SharedSessionId.parse(big));
        final assertion = expectLater(
          pending,
          throwsA(isA<SharedWorkspaceUnavailable>()),
        );
        await seen.future;
        if (sameAccount) {
          auth.status = AccountAuthStatus.signedOut;
          auth.events.add(auth.status);
          auth.status = AccountAuthStatus.signedIn;
        } else {
          auth.accountIdentity = 'monitor';
        }
        auth.events.add(auth.status);
        response.complete(
          http.Response(
            jsonEncode(history()),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );
        await assertion;
        service.dispose();
        await client.dispose();
        await auth.events.close();
      },
    );
  }
}
