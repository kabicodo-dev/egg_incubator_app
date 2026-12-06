// Focused least-privilege test for getLatestReading().
//
// Pins the exact PostgREST query the client issues: batch-scoped SELECT on
// incubation_sensor_readings, only the approved current-status columns,
// ordered by received_at server-side. Uses a recording fake HTTP client, so
// no network, database or extra dependency is involved.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/services/supabase_service.dart';

const _validReading = <String, dynamic>{
  'temperature_c': 37.5,
  'humidity_percent': 55,
  'temperature_status': 'valid',
  'humidity_status': 'valid',
  'measured_at': '2026-12-03T10:00:00.000Z',
  'received_at': '2026-12-03T10:00:30.000Z',
};

class _RecordingApi extends http.BaseClient {
  final List<http.Request> requests = [];
  Map<String, dynamic>? readingRow = _validReading;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    if (row.url.path.contains('incubation_sensor_readings')) {
      // A single object satisfies maybeSingle() (object+json Accept). A null
      // fixture returns an empty array so the no-reading path is exercised.
      return _reply(
        row,
        readingRow == null ? '[]' : jsonEncode(readingRow),
      );
    }
    return _reply(row, '[]');
  }

  http.StreamedResponse _reply(http.Request row, String body) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(body)),
        200,
        request: row,
        headers: {'content-type': 'application/json'},
      );
}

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final api = _RecordingApi();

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
    api.readingRow = _validReading;
  });

  test('selects only the reviewed status and time fields', () async {
    final reading = await SupabaseService().getLatestReading(
      sessionId: 1,
    );

    final request = api.requests.singleWhere(
      (r) => r.url.path.contains('incubation_sensor_readings'),
    );
    expect(request.method, 'GET');
    expect(
      request.url.queryParameters['select'],
      'temperature_c,humidity_percent,temperature_status,humidity_status,measured_at,received_at',
      reason: 'only the reviewed status and time fields are requested',
    );
    expect(
      request.url.queryParameters['session_id'],
      'eq.1',
      reason: 'batch-scoped by session_id',
    );
    expect(
      request.url.queryParameters.keys,
      isNot(contains('eq.session_id')),
      reason: 'PostgREST filter values belong in the session_id key',
    );
    expect(
      request.url.queryParameters.keys,
      isNot(contains('id')),
      reason: 'the row id is never requested',
    );
    expect(reading?['temperature_c'], 37.5);
    expect(reading?['humidity_percent'], 55);
  });

  test('uses the requested batch id, never a global latest query', () async {
    await SupabaseService().getLatestReading(sessionId: 42);

    final request = api.requests.singleWhere(
      (r) => r.url.path.contains('incubation_sensor_readings'),
    );
    expect(
      request.url.queryParameters['session_id'],
      'eq.42',
      reason: 'the caller account/batch switch must change the filter',
    );
  });

  test('returns null when the batch has no reading', () async {
    api.readingRow = null;

    final reading = await SupabaseService().getLatestReading(sessionId: 1);

    expect(reading, isNull);
    final request = api.requests.singleWhere(
      (r) => r.url.path.contains('incubation_sensor_readings'),
    );
    expect(request.url.queryParameters['session_id'], 'eq.1');
  });

  test('orders by received_at descending with limit 1 (server-side sort)',
      () async {
    await SupabaseService().getLatestReading(sessionId: 1);

    final request = api.requests.singleWhere(
      (r) => r.url.path.contains('incubation_sensor_readings'),
    );
    expect(
      request.url.queryParameters['order'],
      'received_at.desc.nullslast',
      reason: 'ordering is by received_at descending with nulls last',
    );
    expect(request.url.query, contains('limit=1'));
  });
}