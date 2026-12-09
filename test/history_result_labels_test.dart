// UI-01: hatch results must never appear before the farmer has finished a
// batch. An Active batch's History card reads "Incubation in progress" with
// the chosen egg quantity; a Completed batch keeps its real hatched count
// and success percentage - including a genuine 0% result.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/main.dart';
import 'support/scoped_owner_fixture.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';

/// The batch that is incubating RIGHT NOW: 12 chicken eggs, none hatched
/// because no result has been entered yet.
Map<String, dynamic> _activeRow() {
  final start = DateTime.now().subtract(const Duration(days: 2));
  return <String, dynamic>{
    'id': 9,
    'egg_type': 'Chicken',
    'start_date': start.toIso8601String(),
    'end_date': null,
    'egg_quantity': 12,
    'eggs_hatched': 0,
    'temperature': 37.5,
    'status': 'Active',
  };
}

/// A finished quail batch: 6 of 8 eggs hatched (75%).
const _completedRow = <String, dynamic>{
  'id': 3,
  'egg_type': 'Quail',
  'start_date': '2026-08-01T08:00:00',
  'end_date': '2026-08-18T08:00:00',
  'egg_quantity': 8,
  'eggs_hatched': 6,
  'temperature': 37.5,
  'status': 'Completed',
};

/// A finished batch where nothing hatched: a REAL 0% result that must be
/// shown, unlike the fake 0% of an incubating batch.
const _zeroHatchedRow = <String, dynamic>{
  'id': 2,
  'egg_type': 'Chicken',
  'start_date': '2026-07-01T08:00:00',
  'end_date': '2026-07-22T08:00:00',
  'egg_quantity': 10,
  'eggs_hatched': 0,
  'temperature': 37.5,
  'status': 'Completed',
};

/// Stands in for the Supabase REST API so the real History screen can be
/// pumped with known batches and no live database. Session queries answer
/// with the configured rows, everything else with an empty result.
class _FakeSupabaseApi extends http.BaseClient {
  List<Map<String, dynamic>> sessions = [];
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    final wantsSingle = (row.headers['Accept'] ?? '').contains(
      'vnd.pgrst.object+json',
    );

    final String body;
    if (row.url.path.contains('incubator_sessions')) {
      body = wantsSingle
          ? (sessions.isEmpty ? 'null' : jsonEncode(sessions.first))
          : jsonEncode(sessions);
    } else {
      body = wantsSingle ? '{"id": 42}' : '[]';
    }

    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      request: row,
      headers: {'content-type': 'application/json'},
    );
  }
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

  setUp(() => api.requests.clear());

  setUpAll(() async {
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-anon-key',
      httpClient: ScopedOwnerFixture(
        api,
        ownedIds: () => api.sessions.map((s) => s['id'] as int),
      ),
      authOptions: FlutterAuthClientOptions(
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUri: false,
        pkceAsyncStorage: _MemoryAsyncStorage(),
      ),
      debug: false,
    );
    await useVerifiedFixtureOwner(Supabase.instance.client);
  });

  /// Pumps History on a phone-sized surface and waits out the load.
  Future<void> pumpHistory(WidgetTester tester, {double width = 450}) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(home: HistoryScreen(service: SupabaseService())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.requests, isNotEmpty);
  }

  testWidgets(
    'an active batch reads as incubation in progress, never a 0% result',
    (tester) async {
      api.sessions = [_activeRow()];
      await pumpHistory(tester);

      // The in-progress wording with the chosen egg quantity.
      expect(find.text('Batch open \u00B7 12 eggs set'), findsOneWidget);
      // No result figures exist yet for a running batch.
      expect(find.text('0 / 12 eggs hatched'), findsNothing);
      expect(find.text('0%'), findsNothing);
      // The amber status badge identifies it as running.
      expect(find.text('Open'), findsOneWidget);
    },
  );

  testWidgets('a completed batch keeps its real hatch result', (tester) async {
    api.sessions = [_completedRow];
    await pumpHistory(tester);

    expect(find.text('6 / 8 eggs hatched'), findsOneWidget);
    expect(find.text('Hatchability: 75.0%'), findsOneWidget);
    expect(find.text('Incubation in progress'), findsNothing);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Eggs set: 8'), findsOneWidget);
    expect(find.text('Saved start: August 1, 2026'), findsOneWidget);
    expect(find.text('Completed: August 18, 2026'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byIcon(Icons.tune), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Hatch result')).dy,
      tester.getTopLeft(find.text('Batch record')).dy,
    );
    expect(find.textContaining('Avg'), findsNothing);
  });

  testWidgets(
    'old batch without a hatch count remains viewable, not fake zero',
    (tester) async {
      api.sessions = [
        Map<String, dynamic>.from(_completedRow)
          ..remove('eggs_hatched')
          ..['temperature'] = 36.8,
      ];
      await pumpHistory(tester);
      expect(find.text('Hatched count unavailable'), findsOneWidget);
      expect(find.text('Hatchability: Unavailable'), findsOneWidget);
      expect(find.text('Hatchability: 0.0%'), findsNothing);
      await tester.ensureVisible(find.text('View details'));
      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();
      expect(find.byType(BatchDetailsScreen), findsOneWidget);
      expect(find.text('Hatched'), findsOneWidget);
      expect(find.text('Hatchability'), findsOneWidget);
      expect(find.text('Unavailable'), findsNWidgets(3));
      // `incubator_sessions.temperature` is the Start target, never a stored
      // measurement, so details must not present it as one.
      expect(find.text('36.8°C'), findsNothing);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'new completed batch opens with stored counts, dates and result',
    (tester) async {
      api.sessions = [
        Map<String, dynamic>.from(_completedRow)
          ..['egg_type'] = 'Duck'
          ..['eggs_hatched'] = 1,
      ];
      await pumpHistory(tester);
      expect(find.textContaining('Duck ·'), findsOneWidget);
      expect(find.text('1 / 8 eggs hatched'), findsOneWidget);
      expect(find.text('Hatchability: 12.5%'), findsOneWidget);
      api.requests.clear();
      await tester.ensureVisible(find.text('View details'));
      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();
      expect(find.byType(BatchDetailsScreen), findsOneWidget);
      expect(find.text('Eggs set'), findsOneWidget);
      expect(find.text('8'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('12.5%'), findsOneWidget);
      expect(find.text('2026-08-01'), findsOneWidget);
      expect(find.text('2026-08-18'), findsOneWidget);
      expect(find.text('Completed Date'), findsOneWidget);
      expect(
        api.requests,
        isEmpty,
        reason:
            'Completed details must not request current readings or presets',
      );
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  for (final values in [
    {'egg_quantity': 0, 'eggs_hatched': 0},
    {'egg_quantity': -1, 'eggs_hatched': 0},
    {'egg_quantity': 8, 'eggs_hatched': 9},
    {'egg_quantity': 8, 'eggs_hatched': -1},
    {'egg_quantity': 8, 'eggs_hatched': '6'},
  ]) {
    testWidgets('invalid legacy result $values remains readable', (
      tester,
    ) async {
      api.sessions = [Map<String, dynamic>.from(_completedRow)..addAll(values)];
      await pumpHistory(tester);
      expect(find.text('Hatchability: Unavailable'), findsOneWidget);
      await tester.ensureVisible(find.text('View details'));
      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();
      expect(find.byType(BatchDetailsScreen), findsOneWidget);
      expect(find.text('Unavailable'), findsWidgets);
      expect(tester.takeException(), isNull);
      expect(api.requests.every((r) => r.method == 'GET'), isTrue);
    });
  }

  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('legacy dates and completed result remain readable at $width', (
      tester,
    ) async {
      api.sessions = [
        Map<String, dynamic>.from(_completedRow)
          ..['start_date'] = '2026-99-01'
          ..['end_date'] = null,
      ];
      await pumpHistory(tester, width: width);
      expect(find.text('Saved start: 2026-99-01'), findsOneWidget);
      expect(find.text('Completed: Unavailable'), findsOneWidget);
      expect(find.text('Hatchability: 75.0%'), findsOneWidget);
      expect(find.text('View details'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a single completed batch reads Batch #1, not its database id',
    (tester) async {
      // The owner's real record keeps database id 5; the UI numbers it per
      // account instead of showing the row id.
      api.sessions = [Map<String, dynamic>.from(_completedRow)..['id'] = 5];
      await pumpHistory(tester);

      expect(find.text('Batch #1'), findsOneWidget);
      expect(find.text('Batch #5'), findsNothing);

      // The details screen stays consistent: same alias, no id label.
      await tester.ensureVisible(find.text('View details'));
      await tester.tap(find.text('View details'));
      await tester.pumpAndSettle();
      expect(find.byType(BatchDetailsScreen), findsOneWidget);
      expect(find.text('Batch #1'), findsWidgets);
      expect(find.text('Batch #5'), findsNothing);
    },
  );

  testWidgets('numbering follows start date, so a later batch is #2', (
    tester,
  ) async {
    api.sessions = [
      // Newest first, as the real descending query returns them.
      Map<String, dynamic>.from(_completedRow)
        ..['id'] = 12
        ..['start_date'] = '2026-10-01T08:00:00'
        ..['end_date'] = '2026-10-22T08:00:00',
      Map<String, dynamic>.from(_completedRow)..['id'] = 5,
    ];
    await pumpHistory(tester);

    // id 5 started 2026-08-01; id 12 started 2026-10-01.
    expect(find.text('Batch #1'), findsOneWidget);
    expect(find.text('Batch #2'), findsOneWidget);
    expect(find.text('Batch #5'), findsNothing);
    expect(find.text('Batch #12'), findsNothing);
  });

  testWidgets('active and completed batches stay clearly distinct together', (
    tester,
  ) async {
    // Newest first, as the real descending query returns them.
    api.sessions = [_activeRow(), _completedRow];
    await pumpHistory(tester);

    expect(find.text('Batch open \u00B7 12 eggs set'), findsOneWidget);
    // Oldest first: the August completed batch is #1, the running one #2.
    await tester.ensureVisible(find.text('Batch #1'));
    await tester.tap(find.text('Batch #1'));
    await tester.pumpAndSettle();
    expect(find.text('6 / 8 eggs hatched'), findsOneWidget);
    expect(find.text('Hatchability: 75.0%'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
  });

  testWidgets(
    'a completed batch with zero hatched still shows its real 0% result',
    (tester) async {
      api.sessions = [_zeroHatchedRow];
      await pumpHistory(tester);

      // The farmer-entered result of 0 hatched eggs is a genuine outcome and
      // must remain visible - the fix only removes PREMATURE results.
      expect(find.text('0 / 10 eggs hatched'), findsOneWidget);
      expect(find.text('Hatchability: 0.0%'), findsOneWidget);
      expect(find.text('Incubation in progress'), findsNothing);
      expect(find.text('Completed'), findsOneWidget);
    },
  );
}
