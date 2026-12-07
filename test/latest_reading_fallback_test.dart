import 'dart:convert';

import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/widgets/cloud_monitoring_readings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/scoped_owner_fixture.dart';

class _MemoryStorage implements GotrueAsyncStorage {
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

class _MissingRpcApi extends http.BaseClient {
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    if (row.url.path.endsWith('/rpc/latest_reading')) {
      return _reply(
        row,
        jsonEncode({
          'code': 'PGRST202',
          'message':
              'Could not find the function public.latest_reading(p_session_id) '
              'in the schema cache',
        }),
        status: 404,
      );
    }

    if (row.url.path.endsWith('/incubation_sensor_readings')) {
      return _reply(
        row,
        jsonEncode([
          {
            'id': 7,
            'session_id': 42,
            'temperature_c': 37.6,
            'humidity_percent': 55,
            'temperature_status': 'valid',
            'humidity_status': 'valid',
            'measured_at': '2026-12-07T04:00:00Z',
            'clock_status': 'synced',
            'received_at': '2026-12-07T04:01:00Z',
            'firmware_version': '1.2.3',
          },
        ]),
      );
    }

    return _reply(row, '[]');
  }

  http.StreamedResponse _reply(
    http.Request row,
    String body, {
    int status = 200,
  }) => http.StreamedResponse(
    Stream.value(utf8.encode(body)),
    status,
    request: row,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = _MissingRpcApi();

  setUpAll(() async {
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-placeholder-not-a-credential',
      httpClient: ScopedOwnerFixture(api, ownedIds: () => [42]),
      debug: false,
      authOptions: FlutterAuthClientOptions(
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUri: false,
        pkceAsyncStorage: _MemoryStorage(),
      ),
    );
    await useVerifiedFixtureOwner(Supabase.instance.client);
  });

  setUp(() => api.requests.clear());

  test(
    'missing latest_reading RPC falls back to the batch-scoped table read',
    () async {
      final reading = await SupabaseService().getLatestReading(sessionId: 42);

      expect(
        api.requests.any((r) => r.url.path.endsWith('/rpc/latest_reading')),
        isTrue,
        reason: 'the RPC is attempted first',
      );
      final tableRequest = api.requests.singleWhere(
        (r) => r.url.path.endsWith('/incubation_sensor_readings'),
      );
      expect(tableRequest.url.queryParameters['session_id'], 'eq.42');
      expect(reading?['temperature_c'], 37.6);
      expect(reading?['freshness_state'], isNull);

      final snapshot = CloudReadingSnapshot.fromRow(reading!);
      expect(snapshot.freshnessState, CloudFreshnessState.unknown);
      expect(
        snapshot.freshnessReason,
        isNull,
        reason: 'the fallback must not invent a server reason',
      );
    },
  );
}
