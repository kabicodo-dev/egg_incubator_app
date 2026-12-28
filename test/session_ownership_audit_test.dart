// SHARE-01/D32 supersede BE-01's characterization of unsafe global access.
// Keep the seven original risk areas, now asserting scoped reads/refused writes.
// Mock provider responses do not establish deployed RLS or valid JWT signatures.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:egg_incubator_app/models/incubation_settings.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'support/scoped_owner_fixture.dart';

const _settings = IncubationSettings(
  targetTemperature: 37.5,
  targetHumidity: 55,
  incubationDays: 21,
  turningIntervalHours: 4,
  lockdownDay: 18,
);

void main() {
  late SupabaseClient client;
  late SupabaseService service;
  late List<http.Request> requests;
  late List<Map<String, dynamic>> sessions;
  late List<int> owned;
  late List<int> shared;

  setUp(() async {
    requests = [];
    owned = [5];
    shared = [];
    sessions = [
      {'id': 5, 'egg_type': 'Chicken', 'egg_quantity': 8, 'status': 'Active'},
    ];
    client = SupabaseClient(
      'https://scope-fixture.example.invalid',
      'fixture-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        final rows = switch (request.url.pathSegments.last) {
          'incubation_ownership' => [
            for (final id in owned) {'session_id': id},
          ],
          'incubation_memberships' => [
            for (final id in shared) {'session_id': id},
          ],
          'incubator_sessions' => sessions,
          _ => <Map<String, dynamic>>[],
        };
        return http.Response(
          jsonEncode(rows),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await useVerifiedFixtureOwner(client);
    service = SupabaseService(client: client);
  });
  tearDown(() => client.dispose());

  test('one-active lookup scopes the account and then Active status', () async {
    expect((await service.getActiveSession())?['id'], 5);
    final scope = requests.first;
    expect(scope.url.queryParameters['owner_user_id'], 'eq.$fixtureOwnerId');
    final query = requests.last.url.queryParameters;
    expect(query['id'], 'in.(5)');
    expect(query['status'], 'eq.Active');
    expect(query['limit'], '1');
    expect(requests.every((r) => r.method == 'GET'), isTrue);
  });

  test('unassigned account cannot self-create an owner batch', () async {
    owned = [];
    await expectLater(
      service.createSession(
        eggType: 'Chicken',
        startDate: DateTime(2026),
        eggQuantity: 8,
        settings: _settings,
      ),
      throwsStateError,
    );
    expect(requests.where((r) => r.method != 'GET'), isEmpty);
  });

  test('History includes only owned and explicitly shared IDs', () async {
    shared = [7];
    sessions.addAll([
      {'id': 7, 'status': 'Active'},
      {'id': 99, 'status': 'Completed'}, // must not leak through a bad response
    ]);
    final rows = await service.getSessions();
    expect(rows.map((r) => r['id']), [5, 7]);
    expect(rows.map((r) => r['_access_role']), ['owner', 'monitor']);
    final membership = requests.firstWhere(
      (r) => r.url.path.endsWith('incubation_memberships'),
    );
    expect(membership.url.queryParameters['user_id'], 'eq.$fixtureOwnerId');
    expect(membership.url.queryParameters['role'], 'eq.monitor');
    expect(membership.url.queryParameters['status'], 'eq.active');
    final query = requests.firstWhere(
      (r) => r.url.path.endsWith('incubator_sessions'),
    );
    expect(query.url.queryParameters['id'], 'in.(7,5)');
  });

  Future<void> settings() => service.updateActiveSettings(
    eggType: 'Chicken',
    temperature: 37.5,
    humidity: 55,
    incubationDays: 21,
  );

  test(
    'even an owner cannot read/write the unscoped settings singleton',
    () async {
      await expectLater(settings(), throwsUnsupportedError);
      expect(
        requests.any((r) => r.url.path.contains('active_settings')),
        isFalse,
      );
      expect(requests.where((r) => r.method != 'GET'), isEmpty);
    },
  );

  test(
    'monitor cannot overwrite global settings from another installation',
    () async {
      owned = [];
      shared = [5];
      await expectLater(settings(), throwsStateError);
      expect(requests.where((r) => r.method != 'GET'), isEmpty);
      expect(
        requests.any((r) => r.url.path.contains('active_settings')),
        isFalse,
      );
    },
  );

  test(
    'concurrent settings attempts cannot insert duplicate singleton rows',
    () async {
      await Future.wait([
        expectLater(settings(), throwsUnsupportedError),
        expectLater(settings(), throwsUnsupportedError),
      ]);
      expect(requests.where((r) => r.method != 'GET'), isEmpty);
    },
  );

  test(
    'monitor completion cannot use owner RPC or legacy session PATCH',
    () async {
      owned = [];
      shared = [5];
      await expectLater(
        service.completeSession(sessionId: 5, eggsHatched: 6),
        throwsStateError,
      );
      expect(requests.where((r) => r.method != 'GET'), isEmpty);
    },
  );

  test(
    'unlinked global telemetry stays unavailable without any request',
    () async {
      expect(await service.getLatestReading(), isNull);
      expect(requests, isEmpty);
    },
  );
}
