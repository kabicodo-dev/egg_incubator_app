// Focused least-privilege test for getLatestReading().
//
// Pins the exact PostgREST query the client issues: only the two approved
// current-status columns are selected, while ordering by recorded_at is done
// server-side. It uses a recording fake HTTP client, so no network, database
// or extra dependency is involved.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/services/supabase_service.dart';

class _RecordingApi extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    if (row.url.path.contains('sensor_readings')) {
      // A single object satisfies maybeSingle() (object+json Accept).
      return _reply(
        row,
        jsonEncode({'current_temperature': 37.5, 'current_humidity': 55}),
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

  setUp(() => api.requests.clear());

  test('selects only current_temperature and current_humidity', () async {
    final reading = await SupabaseService().getLatestReading();

    final request = api.requests.singleWhere(
      (r) => r.url.path.contains('sensor_readings'),
    );
    expect(request.method, 'GET');
    expect(
      request.url.queryParameters['select'],
      'current_temperature,current_humidity',
      reason: 'only the two approved status fields are requested',
    );
    expect(
      request.url.queryParameters.keys,
      isNot(contains('id')),
      reason: 'the row id is never requested',
    );
    expect(reading?['current_temperature'], 37.5);
    expect(reading?['current_humidity'], 55);
  });

  test('orders by recorded_at descending with limit 1 (server-side sort)',
      () async {
    await SupabaseService().getLatestReading();

    final request = api.requests.singleWhere(
      (r) => r.url.path.contains('sensor_readings'),
    );
    expect(
      request.url.queryParameters['order'],
      'recorded_at.desc.nullslast',
      reason: 'ordering is by recorded_at descending with nulls last',
    );
    expect(request.url.query, contains('limit=1'));
  });
}