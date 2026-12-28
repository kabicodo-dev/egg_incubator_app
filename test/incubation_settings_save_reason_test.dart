import 'dart:async';
import 'dart:convert';

import 'package:egg_incubator_app/models/incubation_settings.dart';
import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/models/shared_workspace.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/scoped_owner_fixture.dart';

const _settings = IncubationSettings(
  targetTemperature: 37.5,
  targetHumidity: 55,
  incubationDays: 21,
  turningIntervalHours: 4,
  lockdownDay: 18,
);
const _reason = 'Raise the batch targets for the next cycle';

void main() {
  test(
    'SupabaseService sends the exact settings and reason parameter names',
    () async {
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://fixture.example.invalid',
        'fixture-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({'ok': true}),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await useVerifiedFixtureOwner(client);
      final service = SupabaseService(client: client);

      await service.saveBatchSettings(
        sessionId: fixtureDemoSessionId,
        settings: _settings,
        reason: _reason,
      );
      await service.upsertIncubatorPreset(
        eggType: 'Chicken',
        settings: _settings,
        deviceCode: 'smarthatch-test-device',
        reason: _reason,
      );

      expect(requests, hasLength(2));
      final save = requests[0];
      expect(save.url.path, '/rest/v1/rpc/shared_save_batch_settings');
      expect(jsonDecode(save.body), {
        'p_session_id': '$fixtureDemoSessionId',
        'p_target_temperature': 37.5,
        'p_target_humidity': 55.0,
        'p_incubation_days': 21,
        'p_turning_interval_hours': 4,
        'p_lockdown_day': 18,
        'p_reason': _reason,
      });

      final preset = requests[1];
      expect(preset.url.path, '/rest/v1/rpc/admin_upsert_incubator_preset');
      expect(jsonDecode(preset.body), {
        'p_egg_type': 'Chicken',
        'p_target_temperature': 37.5,
        'p_target_humidity': 55.0,
        'p_incubation_days': 21,
        'p_turning_interval_hours': 4,
        'p_lockdown_day': 18,
        'p_device_code': 'smarthatch-test-device',
        'p_reason': _reason,
      });

      await client.dispose();
    },
  );

  test('a short reason is rejected before any request', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://fixture.example.invalid',
      'fixture-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({'ok': true}),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await useVerifiedFixtureOwner(client);
    final service = SupabaseService(client: client);

    await expectLater(
      service.saveBatchSettings(
        sessionId: fixtureDemoSessionId,
        settings: _settings,
        reason: 'short',
      ),
      throwsArgumentError,
    );
    await expectLater(
      service.upsertIncubatorPreset(
        eggType: 'Chicken',
        settings: _settings,
        reason: 'short',
      ),
      throwsArgumentError,
    );
    expect(requests, isEmpty);
    await client.dispose();
  });

  test('Quail keeps 18 days in the admin RPC payload', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://fixture.example.invalid',
      'fixture-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({'ok': true}),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await useVerifiedFixtureOwner(client);
    final service = SupabaseService(client: client);

    await service.upsertIncubatorPreset(
      eggType: 'Quail',
      settings: _settings.copyWith(incubationDays: 12, lockdownDay: 11),
      reason: _reason,
    );
    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(body['p_incubation_days'], 18);
    expect(body['p_turning_interval_hours'], 4);
    await client.dispose();
  });

  test('SharedWorkspaceService sends the exact owner RPC and reason', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://fixture.example.invalid',
      'fixture-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({'ok': true}),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final auth = _Auth();
    final service = SharedWorkspaceService(client, auth);

    await service.saveSettings(
      SharedSessionId.parse('$fixtureDemoSessionId'),
      _settings,
      _reason,
    );
    expect(requests, hasLength(1));
    expect(requests.single.url.path, '/rest/v1/rpc/shared_save_batch_settings');
    expect(jsonDecode(requests.single.body), {
      'p_session_id': '$fixtureDemoSessionId',
      'p_target_temperature': 37.5,
      'p_target_humidity': 55.0,
      'p_incubation_days': 21,
      'p_turning_interval_hours': 4,
      'p_lockdown_day': 18,
      'p_reason': _reason,
    });

    await expectLater(
      service.saveSettings(
        SharedSessionId.parse('$fixtureDemoSessionId'),
        _settings,
        'short',
      ),
      throwsArgumentError,
    );
    expect(requests, hasLength(1), reason: 'no request for a short reason');

    service.dispose();
    await client.dispose();
    await auth.events.close();
  });

  test('the shared adapter forwards the mandatory reason', () async {
    final actions = _RecordingActions();
    final reader = _StubReader(
      SharedWorkspaceSession(
        id: SharedSessionId.parse('$fixtureDemoSessionId'),
        species: 'Chicken',
        status: 'Active',
        role: 'owner',
        canManageAccess: true,
        canEditSettings: true,
        quantity: 8,
        settings: _settings.toMap(),
      ),
    );
    final port = SharedSessionSettingsPort(reader: reader, actions: actions);

    final saved = await port.getBatchSettings(fixtureDemoSessionId);
    expect(saved!.sameValues(_settings), isTrue);
    await port.saveBatchSettings(
      sessionId: fixtureDemoSessionId,
      settings: _settings,
      reason: _reason,
    );
    expect(actions.reason, _reason);
    expect(actions.settings!.sameValues(_settings), isTrue);
    expect(actions.id!.value, '$fixtureDemoSessionId');
  });
}

class _Auth implements AccountAuthenticator, AccountSessionIdentity {
  final events = StreamController<AccountAuthStatus>.broadcast(sync: true);

  @override
  AccountAuthStatus status = AccountAuthStatus.signedIn;

  @override
  String? accountIdentity = fixtureAdminUserId;

  @override
  Stream<AccountAuthStatus> get statusChanges => events.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingActions implements SharedSessionActions {
  SharedSessionId? id;
  IncubationSettings? settings;
  String? reason;

  @override
  Future<String> submit(SharedSessionId id, int count) async =>
      throw UnimplementedError();

  @override
  Future<void> review(
    String resultId, {
    required bool approve,
    String? note,
  }) async => throw UnimplementedError();

  @override
  Future<void> saveSettings(
    SharedSessionId id,
    IncubationSettings settings,
    String reason,
  ) async {
    this.id = id;
    this.settings = settings;
    this.reason = reason;
  }
}

class _StubReader implements SharedWorkspaceReader {
  _StubReader(this._current);

  final SharedWorkspaceSession _current;

  @override
  SupabaseClient get client => throw UnimplementedError();

  @override
  Future<SharedWorkspace> load() async => throw UnimplementedError();

  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) async => _current;

  @override
  void dispose() {}
}
