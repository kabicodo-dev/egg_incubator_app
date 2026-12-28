// Focused guard test for getLatestReading().
//
// The live-monitoring read is now batch-scoped: the client must never fall
// back to a global "latest" row, and it must not issue any request at all
// when there is no session to scope to or no signed-in verified account.
//
// The full column/ordering assertion lives with the cloud monitoring tests
// (test/cloud_monitoring_readings_test.dart), which exercise the batch-scoped
// query itself. This file pins the two safety properties that previously
// mattered least-privilege-wise:
//   1. no session id  -> no request, returns null (never a global reading);
//   2. not signed in  -> a distinct signed-out state, not a service failure.
//
// It uses a recording fake HTTP client, so no network, database or extra
// dependency is involved.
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
    return http.StreamedResponse(
      Stream.value(utf8.encode('[]')),
      200,
      request: row,
      headers: {'content-type': 'application/json'},
    );
  }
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

  test('no session id means no request and no global reading', () async {
    final reading = await SupabaseService().getLatestReading();

    expect(reading, isNull);
    expect(
      api.requests,
      isEmpty,
      reason: 'a global "latest" reading is never evidence for a batch',
    );
  });

  test('an unsigned request is a signed-out state, not a service failure',
      () async {
    await expectLater(
      SupabaseService().getLatestReading(sessionId: 5),
      throwsA(isA<CloudReadingsSignedOutException>()),
    );
    expect(
      api.requests,
      isEmpty,
      reason: 'nothing is queried before the account is known',
    );
  });
}
