import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:egg_incubator_app/config/shared_account_target.dart';
import 'package:egg_incubator_app/models/shared_workspace.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/services/shared_workspace_request_guard.dart';
import 'package:egg_incubator_app/screens/shared_access/owned_administration_screen.dart';
import 'package:egg_incubator_app/screens/startup/auth_gate.dart';
import 'package:egg_incubator_app/screens/auth/account_access_screen.dart';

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

class _WorkspaceReader implements SharedWorkspaceReader {
  _WorkspaceReader(this.value);
  final SharedWorkspace value;
  @override
  Future<SharedWorkspace> load() async => value;
  @override
  void dispose() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, Object?> fixture({bool owner = true, String id = '7'}) => {
  'api_version': 1,
  'account': {'user_id': 'owner', 'email_verified': true},
  'capabilities': {
    'application_admin': false,
    'can_manage_all_farmers': false,
    'can_manage_owned_incubations': owner,
    'administration_available': owner,
  },
  'sessions': [
    {
      'id': id,
      'egg_type': 'Chicken',
      'status': 'Active',
      'egg_quantity': 12,
      'eggs_hatched': null,
      'start': {
        'value': '2026-10-26T08:00:00',
        'storage_type': 'timestamp_without_time_zone',
        'timezone': null,
        'provenance': 'legacy_session_start_date',
        'confirmed_instant': null,
      },
      'settings': null,
      'results': [],
      'telemetry': {
        'available': false,
        'reason': 'trusted_source_contract_unavailable',
        'temperature': null,
        'humidity': null,
        'acquired_at': null,
        'turning': null,
      },
      'role': owner ? 'owner' : 'monitor',
      'capabilities': {
        'can_manage_access': owner,
        'can_submit_result': true,
        'can_review_result': false,
      },
    },
  ],
  'invitations': [],
};

void main() {
  for (final matches in [true, false]) {
    test('exact session RPC ${matches ? 'preserves bigint' : 'rejects wrong-session response'}', () async {
      const id = '9007199254740993';
      final auth = _Auth();
      final client = SupabaseClient('https://fixture.example.invalid', 'fixture',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/rest/v1/rpc/shared_get_session');
          expect(jsonDecode(request.body), {'p_session_id': id});
          return http.Response(jsonEncode({
            'api_version': 1,
            'session': (fixture(id: matches ? id : '7')['sessions'] as List).single,
          }), 200, request: request, headers: {'content-type': 'application/json'});
        }),
      );
      final service = SharedWorkspaceService(client, auth);
      if (matches) {
        expect((await service.session(SharedSessionId.parse(id))).id.value, id);
      } else {
        await expectLater(service.session(SharedSessionId.parse(id)),
          throwsA(isA<SharedWorkspaceUnavailable>()));
      }
      service.dispose();
      await client.dispose();
      await auth.events.close();
    });
  }
  test(
    'Android and website decode the same shared JSON fixture losslessly',
    () {
      final value =
          jsonDecode(
                File(
                  'test/fixtures/shared_workspace_v1.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final workspace = SharedWorkspace.parse(
        value,
        accountId: (value['account'] as Map)['user_id'] as String,
      );
      expect(workspace.sessions.single.id.value, '9007199254740993');
      expect(workspace.sessions.single.id.exactLegacyInt, isNull);
      expect(workspace.canManageOwned, isTrue);
    },
  );
  test('both entry paths target main, not test or caller-selected project', () {
    expect(
      isMainAccountProject('https://suopuhgtwyqkpupzvdng.supabase.co'),
      isTrue,
    );
    for (final url in [
      'https://zbwntspdecngnicllwlw.supabase.co',
      'https://other.supabase.co',
      'http://suopuhgtwyqkpupzvdng.supabase.co',
      'https://suopuhgtwyqkpupzvdng.supabase.co?x=1',
      'https://suopuhgtwyqkpupzvdng.supabase.co:444',
    ]) {
      expect(isMainAccountProject(url), isFalse, reason: url);
    }
  });
  test('exact contract derives own administration, never global scope', () {
    final workspace = SharedWorkspace.parse(fixture(), accountId: 'owner');
    expect(workspace.canManageOwned, isTrue);
    expect(
      SharedWorkspace.parse(
        fixture(owner: false),
        accountId: 'owner',
      ).canManageOwned,
      isFalse,
    );
    expect(
      () => SharedWorkspace.parse(fixture(), accountId: 'other'),
      throwsFormatException,
    );
    final forged = fixture();
    (forged['capabilities'] as Map)['can_manage_all_farmers'] = true;
    expect(
      () => SharedWorkspace.parse(forged, accountId: 'owner'),
      throwsFormatException,
    );
  });
  test('shared bigint stays exact and cannot enter lossy legacy route', () {
    final record = SharedWorkspace.parse(
      fixture(id: '9223372036854775807'),
      accountId: 'owner',
    ).sessions.single;
    expect(record.id.value, '9223372036854775807');
    expect(record.id.exactLegacyInt, isNull);
  });
  test('same injected client decodes a successful workspace RPC', () async {
    final auth = _Auth();
    final client = SupabaseClient(
      'https://fixture.example.invalid',
      'fixture-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        expect(request.url.path, '/rest/v1/rpc/shared_get_workspace');
        return http.Response(
          jsonEncode(fixture()),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final service = SharedWorkspaceService(client, auth);
    expect((await service.load()).sessions.single.id.value, '7');
    service.dispose();
    await client.dispose();
    await auth.events.close();
  });
  test(
    'same injected client performs RPC; late other-account data rejected',
    () async {
      final auth = _Auth();
      final response = Completer<http.Response>();
      final requestSeen = Completer<http.Request>();
      final client = SupabaseClient(
        'https://fixture.example.invalid',
        'fixture-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) {
          requestSeen.complete(request);
          expect(request.url.path, '/rest/v1/rpc/shared_get_workspace');
          return response.future;
        }),
      );
      final service = SharedWorkspaceService(client, auth);
      final pending = service.load();
      final assertion = expectLater(
        pending,
        throwsA(isA<SharedWorkspaceUnavailable>()),
      );
      final requestUnderTest = await requestSeen.future;
      auth.accountIdentity = 'other';
      auth.events.add(AccountAuthStatus.signedIn);
      response.complete(
        http.Response(
          jsonEncode(fixture()),
          200,
          request: requestUnderTest,
          headers: {'content-type': 'application/json'},
        ),
      );
      await assertion;
      service.dispose();
      await client.dispose();
      await auth.events.close();
    },
  );
  testWidgets('Admin entry uses same auth form, not public role signup', (
    tester,
  ) async {
    final auth = _Auth()..status = AccountAuthStatus.signedOut;
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          authenticator: auth,
          adminEntry: true,
          child: const Text('Private owner tools'),
        ),
      ),
    );
    expect(find.byType(AccountAccessScreen), findsOneWidget);
    expect(find.text('Admin sign in'), findsNothing);
    expect(
      find.textContaining(
        'Administration is limited to incubations assigned to you as owner',
      ),
      findsOneWidget,
    );
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.byKey(const Key('account-switch-mode')), findsNothing);
    expect(find.text('Private owner tools'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await auth.events.close();
  });
  testWidgets('monitor Admin entry cannot display owner management', (
    tester,
  ) async {
    final service = _WorkspaceReader(
      SharedWorkspace.parse(fixture(owner: false), accountId: 'owner'),
    );
    await tester.pumpWidget(
      MaterialApp(home: OwnedAdministrationScreen(service: service)),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No owned-incubation administration'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .join(' | '),
    );
    expect(find.byIcon(Icons.manage_accounts_outlined), findsNothing);
    expect(find.text('Open farmer screens'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
  });
}
