// P6.1 - ONE active incubation at a time, ONE fixed species per batch.
//
// Locks in the three enforcement layers of the one-active rule:
//   1. the start RPC refuses a second active batch for the same owner before
//      anything is returned (the pre-check is no longer a separate client
//      write),
//   2. the database unique-index mapping (a lost race between devices or
//      tabs reads as the same farmer-friendly refusal, never a crash),
//   3. the UI guards (the Start button cannot double-submit, and the setup
//      screen blocks while the caller's OWN batch runs and guides the farmer
//      to it - a batch the user only monitors does not block their start).
//
// The egg-quantity rule stays untouched and still runs first.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/main.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';

/// A running batch exactly as Supabase returns it.
Map<String, dynamic> _activeRow({
  int id = 5,
  String species = 'Chicken',
  int quantity = 12,
}) => {
  'id': id,
  'egg_type': species,
  'start_date': '2026-10-11T10:58:51',
  'end_date': null,
  'egg_quantity': quantity,
  'eggs_hatched': 0,
  'temperature': 37.5,
  'status': 'Active',
};

/// Stands in for the Supabase REST API so the one-active rule can be tested
/// without a live database.
///
/// Active-batch checks are answered from a queue of responses (an exhausted
/// queue means "no active batch"), so a test can stage the exact sequence
/// behind a pre-check, a race, or a blocked screen.
class _FakeSupabaseApi extends http.BaseClient {
  final List<http.Request> requests = [];

  /// Each active-batch GET shifts the next entry; an exhausted queue (or an
  /// empty one) answers "no active batch".
  final List<List<Map<String, dynamic>>> activeResponses = [];

  /// When set, the start RPC fails with this PostgREST error.
  ({int status, Map<String, dynamic> body})? insertError;

  /// Successful start RPCs; an error response is a refusal, not a write.
  int _successfulStarts = 0;

  void reset() {
    requests.clear();
    activeResponses.clear();
    insertError = null;
    _successfulStarts = 0;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    if (row.url.path.contains('/rest/v1/rpc/start_incubation')) {
      final error = insertError;
      if (error != null) {
        return _reply(row, jsonEncode(error.body), status: error.status);
      }
      _successfulStarts++;
      return _reply(
        row,
        jsonEncode({'session_id': 42, 'settings_id': 1, 'status': 'Active'}),
      );
    }

    final isSessions = row.url.path.contains('incubator_sessions');
    final isActiveCheck =
        isSessions &&
        row.method == 'GET' &&
        row.url.query.contains('status=eq.Active');

    if (isActiveCheck) {
      final rows = activeResponses.isEmpty
          ? const []
          : activeResponses.removeAt(0);
      return _reply(row, jsonEncode(rows));
    }
    if (isSessions && row.method == 'GET') {
      return _reply(row, '[]');
    }
    if (isSessions && row.method == 'POST') {
      final error = insertError;
      if (error != null) {
        return _reply(row, jsonEncode(error.body), status: error.status);
      }
      return _reply(row, jsonEncode({'id': 42}));
    }
    // Everything else (presets, active_settings, auth): benign defaults.
    final wantsSingle = (row.headers['Accept'] ?? '').contains(
      'vnd.pgrst.object+json',
    );
    return _reply(row, wantsSingle ? '{"id": 42}' : '[]');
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

  int get sessionInserts => _successfulStarts;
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
      httpClient: api,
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
  });

  setUp(api.reset);

  void usePhoneScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(450, 836);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> tickChecklist(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.ensureVisible(find.byType(Checkbox).at(i));
      await tester.tap(find.byType(Checkbox).at(i));
      await tester.pump();
    }
  }

  // ── Service layer ────────────────────────────────────────────────────────

  test(
    'starting is refused while a batch of ANY species is incubating',
    () async {
      // A Chicken batch is running; the farmer tries to start a Duck batch.
      api.activeResponses.add([_activeRow(id: 3, species: 'Chicken')]);
      api.insertError = (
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
            allOf(contains('Batch #3 (Chicken)'), contains('still incubating')),
          ),
        ),
      );

      expect(api.sessionInserts, 0, reason: 'no session row may be written');
    },
  );

  test('the egg quantity rule still runs before anything else', () async {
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
    expect(api.sessionInserts, 0);
  });

  test('a lost one-active race (database unique index) reads as the same '
      'friendly refusal', () async {
    // The pre-check passes, another device inserts first, the database
    // unique index rejects the second insert with 23505, and the follow-up
    // read names the winning batch.
    api.activeResponses.add([
      _activeRow(id: 9, species: 'Quail'),
    ]); // the race winner, read back for the message
    api.insertError = (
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

  test('a lost race without a readable winner still refuses cleanly', () async {
    // The follow-up read answers "no active batch".
    api.activeResponses.add([]);
    api.insertError = (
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
        eggType: 'Chicken',
        startDate: DateTime(2026, 10, 11),
        eggQuantity: 8,
        targetTemperature: 37.5,
        targetHumidity: 55,
        incubationDays: 21,
      ),
      throwsA(
        isA<ActiveBatchException>().having(
          (e) => e.message,
          'message',
          contains('another screen'),
        ),
      ),
    );
  });

  test(
    'getActiveSession reads only the newest Active batch, at most one row',
    () async {
      api.activeResponses.add([_activeRow(id: 12, species: 'Duck')]);

      final active = await SupabaseService().getActiveSession();
      expect(active?['id'], 12);
      expect(active?['egg_type'], 'Duck');

      final check = api.requests.last;
      expect(
        check.url.query,
        contains('status=eq.Active'),
        reason: 'only the Active batch is considered',
      );
      expect(
        check.url.query,
        contains('limit=1'),
        reason: 'never more than one row',
      );

      expect(
        await SupabaseService().getActiveSession(),
        isNull,
        reason: 'an empty table means no batch is running',
      );
    },
  );

  // ── UI guards ────────────────────────────────────────────────────────────

  testWidgets(
    'setup is blocked while a batch runs and guides the farmer to it',
    (tester) async {
      usePhoneScreen(tester);
      api.activeResponses.add([_activeRow(id: 5, species: 'Chicken')]);

      await tester.pumpWidget(const MaterialApp(home: IncubationSetupScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Review your current batch'), findsOneWidget);
      expect(find.textContaining('Batch #5 (Chicken)'), findsOneWidget);
      expect(
        find.text('What are you hatching?'),
        findsNothing,
        reason: 'the setup form stays hidden',
      );
      expect(
        find.text('Start Incubation'),
        findsNothing,
        reason: 'no start is offered while a batch runs',
      );

      await tester.tap(
        find.widgetWithText(ElevatedButton, 'View Current Incubation'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        find.byType(ActiveIncubationScreen),
        findsOneWidget,
        reason: 'opens the existing batch route, not a new Start',
      );
    },
  );

  testWidgets('double-tapping unavailable Start creates no session', (
    tester,
  ) async {
    usePhoneScreen(tester);

    await tester.pumpWidget(
      const MaterialApp(
        home: IncubationChecklistScreen(species: chicken, eggCount: 8),
      ),
    );
    await tester.pump();
    await tickChecklist(tester);

    await tester.ensureVisible(
      find.widgetWithText(ElevatedButton, 'Start Incubation'),
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Start Incubation'));
    // Second tap while the first request is still in flight: the button is
    // already disabled, so the tap must be ignored.
    await tester.tap(
      find.widgetWithText(ElevatedButton, 'Start Incubation'),
      warnIfMissed: false,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(
      api.sessionInserts,
      0,
      reason: 'no verified controller Start adapter',
    );
    expect(find.text('Batch record saved'), findsNothing);

    // Hardware targets were written only AFTER the session row existed, so
    // a refused start can never overwrite a running batch's settings.
    final calls = api.requests
        .map((r) => '${r.method} ${r.url.path}')
        .toList(growable: false);
    final sessionPost = calls.indexOf('POST /rest/v1/incubator_sessions');
    final settingsWrite = calls.indexWhere(
      (c) =>
          c.startsWith('PATCH /rest/v1/active_settings') ||
          c.startsWith('POST /rest/v1/active_settings'),
    );
    expect(sessionPost, -1);
    expect(
      settingsWrite,
      -1,
      reason: 'no settings writes for unavailable Start',
    );
  });

  testWidgets('a blocked Start shows the farmer-friendly refusal', (
    tester,
  ) async {
    usePhoneScreen(tester);
    api.activeResponses.add([_activeRow(id: 5, species: 'Chicken')]);

    await tester.pumpWidget(
      const MaterialApp(
        home: IncubationChecklistScreen(species: chicken, eggCount: 8),
      ),
    );
    await tester.pump();
    await tickChecklist(tester);

    await tester.ensureVisible(
      find.widgetWithText(ElevatedButton, 'Start Incubation'),
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Start Incubation'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.textContaining('Incubation cannot start from this app yet'),
      findsOneWidget,
      reason: 'the refusal reads as a plain sentence',
    );
    expect(
      api.sessionInserts,
      0,
      reason: 'the pre-check refused before any write',
    );
  });
}

/// A fixed chicken description for the checklist tests; the screens render
/// species by name, so the shared default value is enough.
const chicken = SpeciesData(
  name: 'Chicken',
  emoji: '\uD83D\uDC14',
  incubationDays: 21,
  temperature: '37.5\u00B0C',
  targetHumidity: 55,
  description: 'Chicken eggs typically require 21 days of incubation.',
);
