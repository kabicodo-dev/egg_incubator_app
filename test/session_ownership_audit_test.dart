// BE-01 — Audit: session ownership and database rules.
//
// Characterization tests: they pin DOWN what ownership means today so that
// changing it becomes a conscious, test-visible decision.
//
//   * "one active batch" is scoped to the whole table - never to a user,
//     device or tab;
//   * a session row carries NO owner or device identity;
//   * reads are unscoped, so every client sees every batch;
//   * active_settings is a single global row shared by all clients;
//   * a completion requires both the session ID and status = 'Active'.
//
// These assert current behavior, not desired behavior: they are expected to
// fail once per-device ownership (migration M2 in
// docs/security/BE-01-session-ownership-audit.md) is approved and implemented.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/services/supabase_service.dart';

/// Identity column names that must never appear in today's queries or
/// payloads: their absence is what makes sessions globally owned.
const _identityKeys = ['user_id', 'device_id', 'owner_id', 'auth.uid'];

class _FakeSupabaseApi extends http.BaseClient {
  final List<http.Request> requests = [];

  /// Each active-batch GET shifts the next entry; an exhausted queue answers
  /// "no active batch".
  final List<List<Map<String, dynamic>>> activeResponses = [];

  /// Rows returned by an unscoped sessions read (History / getSessions).
  List<Map<String, dynamic>> sessionRows = const [];

  /// Whether the global settings row exists yet. When false the probe reads
  /// "no row", which is what lets a second first-write INSERT a second row.
  bool settingsRowExists = true;

  /// Queue of responses for active_settings GET requests. When non-empty,
  /// each GET consumes the next entry; when empty, falls back to
  /// settingsRowExists logic.
  final List<List<Map<String, dynamic>>> settingsGetResponses = [];

  /// Stored settings rows, used by PATCH to apply updates after a singleton
  /// race reread.
  List<Map<String, dynamic>> settingsRows = const [];

  /// When set, the active_settings INSERT fails with this PostgREST error.
  ({int status, Map<String, dynamic> body})? insertError;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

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

    if (row.url.path.contains('active_settings')) {
      if (row.method == 'GET') {
        if (settingsGetResponses.isNotEmpty) {
          final rows = settingsGetResponses.removeAt(0);
          return _reply(row, jsonEncode(rows));
        }
        // An empty list makes maybeSingle() resolve to null, so the service
        // takes its INSERT branch (postgrest_builder.dart:509-511).
        return _reply(row, settingsRowExists ? '{"id": 42}' : '[]');
      }
      if (row.method == 'POST') {
        if (insertError != null) {
          return _reply(
            row,
            jsonEncode(insertError!.body),
            status: insertError!.status,
          );
        }
        final newRow = Map<String, dynamic>.from(jsonDecode(row.body));
        newRow['id'] = 42;
        settingsRows = [...settingsRows, newRow];
        // The database now has a unique index on active_settings ((1)), so
        // after the first successful INSERT a later probe finds the row.
        settingsRowExists = true;
        return _reply(row, jsonEncode(newRow));
      }
      if (row.method == 'PATCH') {
        final id = row.url.queryParameters['id'];
        final idValue =
            id != null && id.startsWith('eq.') ? id.substring(3) : id;
        final body = jsonDecode(row.body) as Map<String, dynamic>;
        settingsRows = settingsRows.map((s) {
          if ('${s['id']}' == idValue) {
            return {...s, ...body};
          }
          return s;
        }).toList();
        final affected =
            settingsRows.where((s) => '${s['id']}' == idValue).toList();
        return _reply(row, jsonEncode(affected));
      }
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

/// A stored active_settings row as Supabase returns it.
Map<String, dynamic> _settingsRow({
  required int id,
  required String eggType,
  required double temperature,
  required int humidity,
  required int incubationDays,
}) =>
    {
      'id': id,
      'egg_type': eggType,
      'target_temperature': temperature,
      'target_humidity': humidity,
      'incubation_days': incubationDays,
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
    api.settingsRowExists = true;
    api.insertError = null;
    api.settingsGetResponses.clear();
    api.settingsRows = const [];
  });

  group('BE-01 ownership characterization', () {
    test('the one-active check is scoped only by status, never by an owner',
        () async {
      api.activeResponses.add([
        _sessionRow(id: 7, species: 'Chicken', status: 'Active'),
      ]);

      final active = await SupabaseService().getActiveSession();
      expect(active?['id'], 7);

      final query = api.requests.last.url.query;
      expect(query, contains('status=eq.Active'),
          reason: 'only Active batches are considered');
      expect(query, contains('limit=1'),
          reason: 'the rule assumes at most one row');
      for (final key in _identityKeys) {
        expect(query, isNot(contains(key)),
            reason: 'today there is no owner to filter by: the rule is global');
      }
    });

    test('a session insert carries no owner or device identity', () async {
      api.activeResponses.add(const []);

      await SupabaseService().createSession(
        eggType: 'Duck',
        startDate: DateTime(2026, 10, 11),
        eggQuantity: 8,
        temperature: 37.5,
      );

      final insert = api.requests.firstWhere((r) =>
          r.method == 'POST' && r.url.path.contains('incubator_sessions'));
      final body = jsonDecode(insert.body) as Map<String, dynamic>;

      expect(
        body.keys,
        unorderedEquals(
            ['egg_type', 'start_date', 'egg_quantity', 'temperature', 'status']),
        reason: 'a row identifies its batch, not who or what started it',
      );
      for (final key in _identityKeys) {
        expect(body.containsKey(key), isFalse);
      }
    });

    test('History reads every batch regardless of who created it', () async {
      api.sessionRows = [
        _sessionRow(id: 1, species: 'Chicken', status: 'Completed'),
        _sessionRow(id: 2, species: 'Quail', status: 'Active'),
      ];

      final rows = await SupabaseService().getSessions();

      expect(rows, hasLength(2),
          reason: 'one shared history: nothing is filtered by owner');
      final query = api.requests.last.url.query;
      expect(query, contains('order=start_date.desc'));
      for (final key in _identityKeys) {
        expect(query, isNot(contains(key)));
      }
    });

    test('active_settings is a single global row shared by every client',
        () async {
      await SupabaseService().updateActiveSettings(
        eggType: 'Chicken',
        temperature: 37.5,
        humidity: 55,
        incubationDays: 21,
      );

      final probe = api.requests.first;
      expect(probe.method, 'GET');
      expect(probe.url.path, contains('active_settings'));
      expect(probe.url.query, contains('limit=1'),
          reason: 'there is exactly one row, and anyone may claim it');
      for (final key in _identityKeys) {
        expect(probe.url.query, isNot(contains(key)));
      }

      final writes =
          api.requests.where((r) => r.method != 'GET').toList(growable: false);
      expect(writes, hasLength(1),
          reason: 'one probe, then one write to that same global row');
      expect(writes.single.url.path, contains('active_settings'));
    });

    test('a second installation overwrites that same row (last writer wins)',
        () async {
      await SupabaseService().updateActiveSettings(
        eggType: 'Chicken',
        temperature: 37.5,
        humidity: 55,
        incubationDays: 21,
      );
      await SupabaseService().updateActiveSettings(
        eggType: 'Quail',
        temperature: 37.8,
        humidity: 50,
        incubationDays: 28,
      );

      final writes =
          api.requests.where((r) => r.method != 'GET').toList(growable: false);
      expect(writes, hasLength(2),
          reason: 'both installations update; neither creates a row');
      for (final write in writes) {
        expect(write.url.query, contains('id=eq.42'),
            reason: 'every installation writes ONE shared row - D3');
      }
      expect(
        utf8.decode(writes.last.bodyBytes),
        contains('Quail'),
        reason: 'the later write is the one that survives',
      );
    });

    test('the singleton index prevents a second first-write row', () async {
      // G2 was closed by a real unique index on active_settings ((1)). A
      // second first-write cannot create a second row: after the first INSERT
      // the probe finds the winner and the second write updates that row.
      api.settingsRowExists = false;

      await SupabaseService().updateActiveSettings(
        eggType: 'Chicken',
        temperature: 37.5,
        humidity: 55,
        incubationDays: 21,
      );
      await SupabaseService().updateActiveSettings(
        eggType: 'Duck',
        temperature: 37.6,
        humidity: 50,
        incubationDays: 28,
      );

      final inserts = api.requests
          .where((r) =>
              r.method == 'POST' && r.url.path.contains('active_settings'))
          .toList(growable: false);
      final patches = api.requests
          .where((r) =>
              r.method == 'PATCH' && r.url.path.contains('active_settings'))
          .toList(growable: false);
      expect(inserts, hasLength(1),
          reason: 'the singleton row is created exactly once');
      expect(patches, hasLength(1),
          reason: 'the second write updates the singleton winner');
      expect(api.settingsRows, hasLength(1),
          reason: 'two rows can no longer exist');
      expect(api.settingsRows.single['egg_type'], 'Duck');
    });

    test('lost singleton race: insert fails with 23505, reread finds row, '
        'update applied to winner', () async {
      // Stage: first GET (probe) returns no row; second GET (reread after
      // 23505) returns the winner's row.
      api.settingsGetResponses
        ..add([])
        ..add([_settingsRow(
          id: 42,
          eggType: 'Chicken',
          temperature: 37.5,
          humidity: 55,
          incubationDays: 21,
        )]);
      // INSERT fails with 23505: another client inserted the singleton first.
      api.insertError = (
        status: 409,
        body: {
          'code': '23505',
          'message':
              'duplicate key value violates unique constraint "active_settings_singleton"',
          'details': 'Key ((1)) already exists.',
          'hint': null,
        },
      );
      // Pre-populate settingsRows so the PATCH can find and update the row.
      api.settingsRows = [_settingsRow(
        id: 42,
        eggType: 'Chicken',
        temperature: 37.5,
        humidity: 55,
        incubationDays: 21,
      )];

      await SupabaseService().updateActiveSettings(
        eggType: 'Duck',
        temperature: 37.8,
        humidity: 50,
        incubationDays: 28,
      );

      // The reread found the winner row and the update was applied to it.
      final patch = api.requests.where(
        (r) => r.method == 'PATCH' && r.url.path.contains('active_settings'),
      ).single;
      expect(patch.url.query, contains('id=eq.42'));
      final body = jsonDecode(patch.body) as Map<String, dynamic>;
      expect(body['egg_type'], 'Duck');
      expect(body['target_temperature'], 37.8);
      expect(body['target_humidity'], 50);
      expect(body['incubation_days'], 28);
      // The stored row reflects the update.
      expect(api.settingsRows.single['egg_type'], 'Duck');
    });

    test('lost singleton race: insert fails with 23505, reread finds no row, '
        'error rethrown', () async {
      // Stage: both GETs return no row.
      api.settingsGetResponses
        ..add([])
        ..add([]);
      // INSERT fails with 23505.
      api.insertError = (
        status: 409,
        body: {
          'code': '23505',
          'message':
              'duplicate key value violates unique constraint "active_settings_singleton"',
          'details': 'Key ((1)) already exists.',
          'hint': null,
        },
      );

      await expectLater(
        SupabaseService().updateActiveSettings(
          eggType: 'Duck',
          temperature: 37.8,
          humidity: 50,
          incubationDays: 28,
        ),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('unrelated PostgREST error on settings insert is rethrown', () async {
      // Stage: GET returns no row, INSERT fails with a non-23505 error.
      api.settingsGetResponses.add([]);
      api.insertError = (
        status: 500,
        body: {
          'code': '42P01',
          'message': 'relation "active_settings" does not exist',
          'details': '',
          'hint': null,
        },
      );

      await expectLater(
        SupabaseService().updateActiveSettings(
          eggType: 'Duck',
          temperature: 37.8,
          humidity: 50,
          incubationDays: 28,
        ),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('unrelated 23505 on settings insert is rethrown, not recovered', () async {
      // Stage: probe returns no row. The insert fails with a 23505 that is
      // NOT the singleton index (e.g., a unique constraint on egg_type).
      api.settingsGetResponses.add([]);
      api.insertError = (
        status: 409,
        body: {
          'code': '23505',
          'message':
              'duplicate key value violates unique constraint "unique_egg_type"',
          'details': 'Key (egg_type)=(Duck) already exists.',
          'hint': null,
        },
      );

      await expectLater(
        SupabaseService().updateActiveSettings(
          eggType: 'Duck',
          temperature: 37.8,
          humidity: 50,
          incubationDays: 28,
        ),
        throwsA(isA<PostgrestException>()),
      );

      // No recovery UPDATE was attempted for an unrelated constraint.
      final patch = api.requests.where(
        (r) => r.method == 'PATCH' && r.url.path.contains('active_settings'),
      );
      expect(patch, isEmpty);
    });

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

      // The stored row reflects the completed values.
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
      // The stored row is untouched by the rejected conditional update.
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
