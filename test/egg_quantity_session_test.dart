import 'dart:convert';
import 'support/scoped_owner_fixture.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/main.dart';
import 'package:egg_incubator_app/models/incubation_settings.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';

const _settings = IncubationSettings(
  targetTemperature: 37.5,
  targetHumidity: 55,
  incubationDays: 21,
  turningIntervalHours: 4,
  lockdownDay: 18,
);

/// Stands in for the Supabase REST API so the Start Incubation flow can be
/// tested without a live database. Requests that ask for a single row get an
/// object, everything else an empty list.
class _FakeSupabaseApi extends http.BaseClient {
  final List<http.Request> requests = [];

  /// When true, every 8-parameter Start attempt answers with the verified
  /// "function not found" PostgREST error so the six-parameter fallback runs.
  bool fullStartMissing = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    if (row.method == 'POST' &&
        row.url.path.endsWith('/rpc/start_incubation')) {
      final body = jsonDecode(row.body) as Map<String, dynamic>;
      if (fullStartMissing && body.containsKey('p_turning_interval_hours')) {
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              jsonEncode({
                'code': 'PGRST202',
                'message':
                    'Could not find the function public.start_incubation with '
                    'the supplied parameters.',
              }),
            ),
          ),
          404,
          request: row,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.StreamedResponse(
        Stream.value(utf8.encode('{"id": 42}')),
        200,
        request: row,
        headers: {'content-type': 'application/json'},
      );
    }
    if (row.method == 'POST' &&
        row.url.path.endsWith('/rpc/start_incubation_v2')) {
      if (fullStartMissing) {
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              jsonEncode({
                'code': 'PGRST202',
                'message':
                    'Could not find the function public.start_incubation_v2.',
              }),
            ),
          ),
          404,
          request: row,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.StreamedResponse(
        Stream.value(utf8.encode('{"id": 42}')),
        200,
        request: row,
        headers: {'content-type': 'application/json'},
      );
    }

    final wantsSingle = (row.headers['Accept'] ?? '').contains(
      'vnd.pgrst.object+json',
    );
    return http.StreamedResponse(
      Stream.value(utf8.encode(wantsSingle ? '{"id": 42}' : '[]')),
      200,
      request: row,
      headers: {'content-type': 'application/json'},
    );
  }

  /// The Start RPC bodies the app actually sent.
  List<Map<String, dynamic>> get startCalls => requests
      .where(
        (r) =>
            r.method == 'POST' && r.url.path.endsWith('/rpc/start_incubation'),
      )
      .map((r) => jsonDecode(r.body) as Map<String, dynamic>)
      .toList();

  int get startCallCount => startCalls.length;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final api = _FakeSupabaseApi();

  setUpAll(() async {
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-anon-key',
      // Assigned historical batch 7 establishes owner scope; no Active batch.
      httpClient: ScopedOwnerFixture(api, ownedIds: () => [7]),
      authOptions: FlutterAuthClientOptions(
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUri: false,
        // The default storage needs SharedPreferences, which no plugin
        // channel serves inside a test.
        pkceAsyncStorage: _MemoryAsyncStorage(),
      ),
      debug: false,
    );
    await useVerifiedFixtureOwner(Supabase.instance.client);
  });

  setUp(() {
    api.fullStartMissing = false;
  });

  void useScreen(WidgetTester tester) {
    // A little wider than the other suites: the placeholder test font renders
    // text noticeably wider than the app font, and the confirmation screen's
    // detail rows need the extra room. No production layout is involved.
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  test('a valid quantity is saved through the Start RPC', () async {
    final started = await SupabaseService().createSession(
      eggType: 'Chicken',
      startDate: DateTime(2026, 10, 2),
      eggQuantity: 12,
      settings: _settings,
    );

    expect(started.sessionId, 42);
    expect(started.turningAndLockdownSaved, isTrue);

    final call = api.startCalls.last;
    expect(call['p_egg_quantity'], 12);
    expect(call['p_egg_type'], 'Chicken');
    expect(call['p_target_temperature'], 37.5);
    expect(call['p_target_humidity'], 55);
    expect(call['p_incubation_days'], 21);
    expect(call['p_turning_interval_hours'], 4);
    expect(call['p_lockdown_day'], 18);
  });

  test(
    'the verified six-parameter Start is used only when the new one is absent',
    () async {
      api.fullStartMissing = true;
      final started = await SupabaseService().createSession(
        eggType: 'Chicken',
        startDate: DateTime(2026, 10, 2),
        eggQuantity: 12,
        settings: _settings,
      );

      expect(started.sessionId, 42);
      expect(started.turningAndLockdownSaved, isFalse);
      expect(started.limitation, contains('turning interval'));
      final fallback = api.startCalls.last;
      expect(fallback.containsKey('p_turning_interval_hours'), isFalse);
      expect(fallback.containsKey('p_lockdown_day'), isFalse);
      expect(fallback['p_incubation_days'], 21);
      expect(fallback['p_target_humidity'], 55);
    },
  );

  test('an invalid quantity is never sent to the Start RPC', () async {
    for (final value in [0, -1, 25, 999]) {
      final before = api.startCallCount;

      await expectLater(
        SupabaseService().createSession(
          eggType: 'Chicken',
          startDate: DateTime(2026, 10, 2),
          eggQuantity: value,
          settings: _settings,
        ),
        throwsA(isA<EggQuantityException>()),
      );

      expect(
        api.startCallCount,
        before,
        reason: '$value eggs must not reach the database',
      );
    }
  });

  testWidgets(
    'the chosen quantity reaches the checklist without a cloud Start',
    (tester) async {
      final insertsBefore = api.startCallCount;
      useScreen(tester);

      await tester.pumpWidget(
        const MaterialApp(
          home: IncubationSetupScreen(
            selectedSpecies: SpeciesData(
              name: 'Chicken',
              emoji: '\uD83D\uDC14',
              incubationDays: 21,
              temperature: '37.5\u00B0C',
              targetHumidity: 55,
              description: 'Chicken eggs typically require 21 days.',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 1. Quantity screen: type the maximum capacity.
      await tester.enterText(find.byType(TextField), '24');
      await tester.pump();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // 2. Checklist shows the same amount.
      expect(find.text('Incubation Checklist'), findsOneWidget);
      expect(find.text('24 eggs \u2022 21 days'), findsOneWidget);

      // 3. Complete the checklist and start the incubation.
      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(find.byType(Checkbox).at(i));
        await tester.tap(find.byType(Checkbox).at(i));
        await tester.pump();
      }

      await tester.ensureVisible(
        find.widgetWithText(ElevatedButton, 'Start Incubation'),
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Start Incubation'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        tester
            .widget<ElevatedButton>(
              find.widgetWithText(ElevatedButton, 'Start Incubation'),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Batch record saved'), findsNothing);
      expect(
        find.textContaining(
          'This version cannot send a Start command to the incubator.',
        ),
        findsOneWidget,
      );
      expect(api.startCallCount, insertsBefore);
    },
  );
}
