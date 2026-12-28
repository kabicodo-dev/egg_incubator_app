import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:egg_incubator_app/dialogs/finish_batch_dialog.dart';
import 'package:egg_incubator_app/models/batch_data.dart';
import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/screens/auth/account_access_screen.dart';
import 'package:egg_incubator_app/screens/history/batch_details_screen.dart';
import 'package:egg_incubator_app/screens/incubation/active_incubation_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/monitor_incubation_view.dart';
import 'package:egg_incubator_app/screens/startup/auth_gate.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'support/scoped_owner_fixture.dart';

class _Storage implements GotrueAsyncStorage {
  @override
  Future<String?> getItem({required String key}) async => null;
  @override
  Future<void> setItem({required String key, required String value}) async {}
  @override
  Future<void> removeItem({required String key}) async {}
}

class _Auth implements AccountAuthenticator, AccountSessionIdentity {
  final changes = StreamController<AccountAuthStatus>.broadcast();
  @override
  AccountAuthStatus status = AccountAuthStatus.signedIn;
  @override
  String get accountIdentity => fixtureOwnerId;
  @override
  Stream<AccountAuthStatus> get statusChanges => changes.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _row = <String, dynamic>{
  'id': 7,
  'egg_type': 'Chicken',
  'egg_quantity': 8,
  'status': 'Active',
  'start_date': '2026-11-07T00:00:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var role = 'monitor';
  Completer<void>? ownershipReply;
  var expectOwnerSettingsRead = false;
  final requests = <http.Request>[];
  setUpAll(() async {
    await Supabase.initialize(
      url: 'https://direct-route.example.invalid',
      publishableKey: 'fixture-key',
      debug: false,
      authOptions: FlutterAuthClientOptions(
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUri: false,
        pkceAsyncStorage: _Storage(),
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.pathSegments.last == 'incubation_ownership') {
          await ownershipReply?.future;
        }
        final response = switch (request.url.pathSegments.last) {
          'incubation_ownership' =>
            role == 'owner'
                ? [
                    {'session_id': 7},
                  ]
                : [],
          'incubation_memberships' =>
            role == 'monitor'
                ? [
                    {'session_id': 7},
                  ]
                : [],
          'incubator_sessions' => [_row],
          'shared_list_access' => {
            'owner_user_id': 'other-owner',
            'members': [],
            'active_monitor_count': 1,
          },
          'shared_get_batch_settings' => null,
          _ => [],
        };
        return http.Response(
          jsonEncode(response),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await useVerifiedFixtureOwner(Supabase.instance.client);
  });
  setUp(() {
    role = 'monitor';
    ownershipReply = null;
    expectOwnerSettingsRead = false;
    requests.clear();
  });
  tearDown(() {
    expect(
      requests.where(
        (r) =>
            r.method != 'GET' &&
            !r.url.path.endsWith('shared_list_access') &&
            !(expectOwnerSettingsRead &&
                role == 'owner' &&
                r.method == 'POST' &&
                r.url.path == '/rest/v1/rpc/shared_get_batch_settings' &&
                r.body == jsonEncode({'p_session_id': '7'})) &&
            !(expectOwnerSettingsRead &&
                role == 'owner' &&
                r.method == 'POST' &&
                r.url.path == '/rest/v1/rpc/latest_reading' &&
                r.body == jsonEncode({'p_session_id': 7})),
      ),
      isEmpty,
    );
    expect(
      requests.any((r) => r.url.path.contains('sensor_readings')),
      isFalse,
    );
  });

  testWidgets('direct Active settings wait for scoped owner confirmation', (
    tester,
  ) async {
    role = 'owner';
    expectOwnerSettingsRead = true;
    final reply = Completer<void>();
    ownershipReply = reply;
    addTearDown(() {
      if (!reply.isCompleted) reply.complete();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: ActiveIncubationScreen(
          species: speciesDataForName('Chicken'),
          eggCount: 8,
          batchId: 'Batch #7',
          sessionId: 7,
          startDate: DateTime(2026),
        ),
      ),
    );
    await tester.pump();
    expect(
      requests.where((r) => r.url.path.endsWith('incubation_ownership')),
      hasLength(1),
    );
    expect(
      requests.where((r) => r.url.path.endsWith('shared_get_batch_settings')),
      isEmpty,
      reason: 'Caller-supplied batch details do not confirm owner access',
    );
    expect(find.text('Finish Batch'), findsNothing);

    reply.complete();
    await tester.pumpAndSettle();
    final settingsRequests = requests.where(
      (r) => r.url.path.endsWith('shared_get_batch_settings'),
    );
    expect(settingsRequests, hasLength(1));
    final settingsRequest = settingsRequests.single;
    expect(settingsRequest.method, 'POST');
    expect(settingsRequest.url.path, '/rest/v1/rpc/shared_get_batch_settings');
    expect(jsonDecode(settingsRequest.body), {'p_session_id': '7'});
    final readingRequests = requests.where(
      (r) => r.url.path.endsWith('latest_reading'),
    );
    expect(readingRequests, hasLength(1));
    expect(readingRequests.single.method, 'POST');
    expect(readingRequests.single.url.path, '/rest/v1/rpc/latest_reading');
    expect(jsonDecode(readingRequests.single.body), {'p_session_id': 7});
    expect(find.text('Finish Batch'), findsOneWidget);
  });

  testWidgets(
    'direct Active constructor resolves monitor view, not owner actions',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ActiveIncubationScreen(
            species: speciesDataForName('Chicken'),
            eggCount: 8,
            batchId: 'Batch #7',
            sessionId: 7,
            startDate: DateTime(2026),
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
    },
  );

  testWidgets(
    'direct unassigned Active constructor fails closed without readings',
    (tester) async {
      role = 'unassigned';
      await tester.pumpWidget(
        MaterialApp(
          home: ActiveIncubationScreen(
            species: speciesDataForName('Chicken'),
            eggCount: 8,
            batchId: 'Batch #7',
            sessionId: 7,
            startDate: DateTime(2026),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Batch record unavailable'), findsOneWidget);
      expect(find.text('Finish Batch'), findsNothing);
    },
  );

  testWidgets('direct monitor Batch Details cannot expose Finish Batch', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: BatchDetailsScreen(batch: BatchData.fromSession(_row))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Finish Batch'), findsNothing);
    expect(find.text('View Current Incubation'), findsOneWidget);
  });

  testWidgets(
    'direct monitor finish-dialog call has no owner form or save action',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showFinishBatchDialog(context, session: _row),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Finish Batch'), findsNothing);
      expect(find.textContaining('Only the owner can finish'), findsOneWidget);
    },
  );

  testWidgets(
    'owner completion dialog stays in AuthGate navigator and disappears on session loss',
    (tester) async {
      role = 'owner';
      final auth = _Auth();
      addTearDown(auth.changes.close);
      final root = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: root,
          home: AuthGate(
            authenticator: auth,
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () =>
                      showFinishBatchDialog(context, session: _row),
                  child: const Text('Open owner result'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open owner result'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(
        root.currentState!.canPop(),
        isFalse,
        reason: 'Private completion dialog belongs to the nested navigator',
      );
      auth.status = AccountAuthStatus.signedOut;
      auth.changes.add(auth.status);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(AccountAccessScreen), findsOneWidget);
    },
  );
}
