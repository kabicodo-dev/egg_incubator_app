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

/// The error the fake `latest_reading` RPC replies with.
///
/// Only the fields PostgREST sends on a failure are modelled: the HTTP status,
/// the error `code`, and the human-readable `message`.
class _RpcFailure {
  const _RpcFailure({
    required this.status,
    required this.code,
    required this.message,
  });

  final int status;
  final String code;
  final String message;
}

class _ReadingApi extends http.BaseClient {
  /// Default: the `latest_reading` RPC has not been deployed yet.
  static const missingRpcFailure = _RpcFailure(
    status: 404,
    code: 'PGRST202',
    message:
        'Could not find the function public.latest_reading(p_session_id) '
        'in the schema cache',
  );

  _RpcFailure rpcFailure = missingRpcFailure;

  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    if (row.url.path.endsWith('/rpc/latest_reading')) {
      return _reply(
        row,
        jsonEncode({'code': rpcFailure.code, 'message': rpcFailure.message}),
        status: rpcFailure.status,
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
  final api = _ReadingApi();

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

  setUp(() {
    api.requests.clear();
    api.rpcFailure = _ReadingApi.missingRpcFailure;
  });

  Iterable<http.Request> tableRequests() => api.requests.where(
    (r) => r.url.path.endsWith('/incubation_sensor_readings'),
  );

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

  test(
    'a non-missing-function RPC error is rethrown without a table read',
    () async {
      api.rpcFailure = const _RpcFailure(
        status: 403,
        code: '42501',
        message: 'permission denied for function latest_reading',
      );

      await expectLater(
        SupabaseService().getLatestReading(sessionId: 42),
        throwsA(
          isA<PostgrestException>()
              .having((e) => e.code, 'code', '42501')
              .having(
                (e) => e.message,
                'message',
                contains('permission denied'),
              ),
        ),
      );

      expect(
        api.requests.any((r) => r.url.path.endsWith('/rpc/latest_reading')),
        isTrue,
        reason: 'the RPC is attempted first',
      );
      expect(
        tableRequests(),
        isEmpty,
        reason: 'a real failure must not be masked by the fallback',
      );
    },
  );

  test(
    'a bare 404 code falls back even without the missing-function wording',
    () async {
      api.rpcFailure = const _RpcFailure(
        status: 404,
        code: '404',
        message: 'Not Found',
      );

      final reading = await SupabaseService().getLatestReading(sessionId: 42);

      final tableRequest = tableRequests().single;
      expect(tableRequest.url.queryParameters['session_id'], 'eq.42');
      expect(reading?['temperature_c'], 37.6);
    },
  );

  test(
    'missing-function wording alone falls back on an unrelated code',
    () async {
      api.rpcFailure = const _RpcFailure(
        status: 400,
        code: 'PGRST000',
        message:
            'Could not find the function public.latest_reading(p_session_id) '
            'in the schema cache',
      );

      final reading = await SupabaseService().getLatestReading(sessionId: 42);

      final tableRequest = tableRequests().single;
      expect(tableRequest.url.queryParameters['session_id'], 'eq.42');
      expect(reading?['temperature_c'], 37.6);
    },
  );
}
