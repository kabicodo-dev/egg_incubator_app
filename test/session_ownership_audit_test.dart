// BE-01 / SEC-04 — Batch ownership, per-batch settings and completion guard.
//
// The old characterization suite pinned the legacy global model (one shared
// settings row, unscoped reads). That model was replaced by per-batch settings
// plus the atomic start_incubation RPC, so these tests assert the new
// contract:
//
//   * a start is ONE RPC call that carries the batch and its setpoints;
//   * a second active batch is refused by the server, not by a client probe;
//   * settings are read and written per session;
//   * a completion requires both the session ID and status = 'Active'.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/services/supabase_service.dart';

class _FakeSupabaseApi extends http.BaseClient {
  final List<http.Request> requests = [];

  /// Each active-batch GET shifts the next entry; an exhausted queue answers
  /// "no active batch".
  final List<List<Map<String, dynamic>>> activeResponses = [];

  /// Rows returned by an unscoped sessions read.
  List<Map<String, dynamic>> sessionRows = const [];

  /// Stored settings rows returned by a scoped active_settings GET.
  List<Map<String, dynamic>> settingsRows = const [];

  /// When set, start_incubation fails with this PostgREST error.
  ({int status, Map<String, dynamic> body})? rpcError;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    if (row.url.path.contains('/rest/v1/rpc/start_incubation')) {
      if (rpcError != null) {
        return _reply(
          row,
          jsonEncode(rpcError!.body),
          status: rpcError!.status,
        );
      }
      return _reply(
        row,
        jsonEncode({'session_id': 42, 'settings_id': 1, 'status': 'Active'}),
      );
    }

    if (row.url.path.contains('/rest/v1/rpc/update_incubation_settings')) {
      return _reply(
        row,
        jsonEncode({'session_id': 42, 'settings_id': 1}),
      );
    }

    if (row.url.path.contains('incubator_sessions')) {
      if (row.method == 'GET') {
        if (row.url.query.contains('status=eq.Active')) {
          final rows = activeResponses.isEmpty
              ? const []
              : activeResponses.removeAt(0);
          return _reply(row, jsonEncode(rows));
        }
        return _reply(row, jsonEncode(sessionRows));
      }
      if (row.method == 'POST') {
        return _reply(row, jsonEncode({'id': 42}));
      }
      if (row.method == 'PATCH') {
        final id = row.url.queryParameters['id'];
        final status = row.url.queryParameters['status'];
        final idValue =
            id != null && id.startsWith('eq.') ? id.substring(3) : id;
        final statusValue = status != null && status.startsWith('eq.')
            ? status.substring(3)
            : status;
        final body = jsonDecode(row.body) as Map<String, dynamic>;
        final affected = <Map<String, dynamic>>[];
        for (final s in sessionRows) {
          final idMatch = '${s['id']}' == idValue;
          final statusMatch =
              statusValue == null || '${s['status']}' == statusValue;
          if (idMatch && statusMatch) {
            s.addAll(body);
            affected.add({'id': s['id']});
          }
        }
        return _reply(row, jsonEncode(affected));
      }
    }

    // Auth token refresh for verified-user sign-in tests.
    if (row.url.path.contains('/auth/v1/token') && row.method == 'POST') {
      return _reply(row, jsonEncode(_verifiedSession()));
    }

    if (row.url.path.contains('active_settings') && row.method == 'GET') {
      return _reply(row, jsonEncode(settingsRows));
    }

    // Everything else (presets, auth): benign defaults.
    final wantsSingle =
        (row.headers['Accept'] ?? '').contains('vnd.pgrst.object+json');
    return _reply(row, wantsSingle ? '{"id": 42}' : '[]');
  }

  http.StreamedResponse _reply(
    http.Request row,
    String body, {
    int status = 200,
  }) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(body)),
        status,
        request: row,
        headers: {'content-type': 'application/json'},
      );
}

/// Keeps Supabase's auth storage in memory: the real one needs
/// SharedPreferences, which no plugin channel serves inside a test.
class _MemoryAsyncStorage implements GotrueAsyncStorage {
  final Map<String, String> _store = {};

  @override
  Future<String?> getItem({required String key}) async => _store[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _store[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _store.remove(key);
  }
}

Map<String, dynamic> _sessionRow({
  required int id,
  required String species,
  required String status,
}) =>
    {
      'id': id,
      'egg_type': species,
      'start_date': '2026-10-11T10:58:51',
      'end_date': null,
      'egg_quantity': 8,
      'eggs_hatched': 0,
      'temperature': 37.5,
      'status': status,
    };

/// A verified, registered, non-anonymous session for sign-in gate tests.
Map<String, dynamic> _verifiedSession() => {
      'access_token': 'fictional-access-token',
      'refresh_token': 'fictional-test-refresh-token',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': '00000000-0000-4000-8000-000000000001',
        'aud': 'authenticated',
        'email': 'farmer@example.invalid',
        'created_at': '2026-11-06T00:00:00Z',
        'email_confirmed_at': '2026-11-06T00:00:00Z',
        'is_anonymous': false,
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final api = _FakeSupabaseApi();

  setUpAll(() async {
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-anon-key',
      httpClient: api,
      authOptions: FlutterAuthClientOptions(
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUri: false,
        pkceAsyncStorage: _MemoryAsyncStorage(),
      ),
      debug: false,
    );
  });

  setUp(() {
    api.requests.clear();
    api.activeResponses.clear();
    api.sessionRows = const [];
    api.settingsRows = const [];
    api.rpcError = null;
  });

  group('per-batch start and settings', () {
    test('start_incubation is one RPC carrying the batch and its setpoints',
        () async {
      final id = await SupabaseService().startIncubation(
        eggType: 'Duck',
        startDate: DateTime(2026, 10, 11),
        eggQuantity: 8,
        targetTemperature: 37.5,
        targetHumidity: 55,
        incubationDays: 28,
      );

      expect(id, 42);
      expect(api.requests, hasLength(1),
          reason: 'no client-side pre-check or second write');
      final rpc = api.requests.single;
      expect(rpc.method, 'POST');
      expect(rpc.url.path, contains('/rest/v1/rpc/start_incubation'));

      final body = jsonDecode(rpc.body) as Map<String, dynamic>;
      expect(body['p_egg_type'], 'Duck');
      expect(body['p_egg_quantity'], 8);
      expect(body['p_target_temperature'], 37.5);
      expect(body['p_target_humidity'], 55);
      expect(body['p_incubation_days'], 28);
    });

    test('a second active batch is refused by the server', () async {
      api.activeResponses.add([
        _sessionRow(id: 9, species: 'Quail', status: 'Active'),
      ]);
      api.rpcError = (
        status: 400,
        body: {
          'code': 'P0001',
          'message': 'active_batch_exists',
          'details': null,
          'hint': null,
        },
      );

      await expectLater(
        SupabaseService().startIncubation(
          eggType: 'Duck',
          startDate: DateTime(2026, 10, 11),
          eggQuantity: 8,
          targetTemperature: 37.5,
          targetHumidity: 55,
          incubationDays: 28,
        ),
        throwsA(
          isA<ActiveBatchException>().having(
            (e) => e.message,
            'message',
            contains('Batch #9 (Quail)'),
          ),
        ),
      );
    });

    test('an invalid quantity never reaches the RPC', () async {
      await expectLater(
        SupabaseService().startIncubation(
          eggType: 'Chicken',
          startDate: DateTime(2026, 10, 11),
          eggQuantity: 3,
          targetTemperature: 37.5,
          targetHumidity: 55,
          incubationDays: 21,
        ),
        throwsA(isA<EggQuantityException>()),
      );
      expect(api.requests, isEmpty);
    });

    test('settings are read for the requested batch only', () async {
      api.settingsRows = [
        {
          'id': 1,
          'session_id': 5,
          'egg_type': 'Chicken',
          'target_temperature': 37.5,
          'target_humidity': 55,
          'incubation_days': 21,
        },
      ];

      final settings = await SupabaseService().getActiveSettings(sessionId: 5);
      expect(settings?['session_id'], 5);

      final read = api.requests.single;
      expect(read.method, 'GET');
      expect(read.url.path, contains('active_settings'));
      expect(read.url.query, contains('session_id=eq.5'));
    });

    test('settings updates go through the session-scoped RPC', () async {
      await SupabaseService().updateActiveSettings(
        sessionId: 5,
        eggType: 'Chicken',
        temperature: 37.5,
        humidity: 55,
        incubationDays: 21,
      );

      final rpc = api.requests.single;
      expect(rpc.url.path, contains('/rest/v1/rpc/update_incubation_settings'));
      final body = jsonDecode(rpc.body) as Map<String, dynamic>;
      expect(body['p_session_id'], 5);
      expect(body['p_egg_type'], 'Chicken');
      expect(body['p_target_temperature'], 37.5);
    });

    test('the one-active check is scoped to the caller\'s own batch', () async {
      await Supabase.instance.client.auth
          .setSession('fictional-test-refresh-token');

      final own = await SupabaseService().getOwnActiveSession();
      expect(own, isNull, reason: 'no staged owned batch');

      final read = api.requests.last;
      expect(read.method, 'GET');
      expect(read.url.path, contains('incubator_sessions'));
      expect(read.url.query, contains('status=eq.Active'));
      expect(
        read.url.query,
        contains('owner_user_id=eq.00000000-0000-4000-8000-000000000001'),
        reason: 'a monitored batch must not read as the caller\'s own',
      );
    });
  });

  group('SEC-04 completion guard', () {
    test('a completion requires both session ID and Active status', () async {
      api.sessionRows = [
        _sessionRow(id: 5, species: 'Chicken', status: 'Active'),
      ];
      await Supabase.instance.client.auth
          .setSession('fictional-test-refresh-token');

      await SupabaseService().completeSession(sessionId: 5, eggsHatched: 10);

      final patch = api.requests.last;
      expect(patch.method, 'PATCH');
      expect(patch.url.query, contains('id=eq.5'));
      expect(patch.url.query, contains('status=eq.Active'));

      final body = jsonDecode(patch.body) as Map<String, dynamic>;
      expect(body['status'], 'Completed');
      expect(body['eggs_hatched'], 10);

      expect(api.sessionRows.single['status'], 'Completed');
      expect(api.sessionRows.single['eggs_hatched'], 10);
    });

    test('a completed session cannot be completed again', () async {
      api.sessionRows = [
        _sessionRow(id: 5, species: 'Chicken', status: 'Completed'),
      ];
      await Supabase.instance.client.auth
          .setSession('fictional-test-refresh-token');

      await expectLater(
        SupabaseService().completeSession(sessionId: 5, eggsHatched: 10),
        throwsA(isA<SessionNotActiveException>()),
      );

      final patch = api.requests.last;
      expect(patch.method, 'PATCH');
      expect(patch.url.query, contains('id=eq.5'));
      expect(patch.url.query, contains('status=eq.Active'));
      expect(api.sessionRows.single['status'], 'Completed');
      expect(api.sessionRows.single['eggs_hatched'], 0);
    });

    test('a nonexistent session cannot be completed', () async {
      await Supabase.instance.client.auth
          .setSession('fictional-test-refresh-token');

      await expectLater(
        SupabaseService().completeSession(sessionId: 999, eggsHatched: 10),
        throwsA(isA<SessionNotActiveException>()),
      );

      final patch = api.requests.last;
      expect(patch.method, 'PATCH');
      expect(patch.url.query, contains('id=eq.999'));
      expect(patch.url.query, contains('status=eq.Active'));
    });
  });
}
