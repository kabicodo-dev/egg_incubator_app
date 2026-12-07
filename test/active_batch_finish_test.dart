import 'dart:async';
import 'dart:convert';
import 'package:egg_incubator_app/services/supabase_service.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/main.dart';
import 'support/scoped_owner_fixture.dart';

/// The batch that is incubating RIGHT NOW: 8 chicken eggs started [daysAgo]
/// days ago. Built at call time so the "Day N" maths stays stable.
Map<String, dynamic> _activeRow({int daysAgo = 0, int quantity = 8}) {
  final start = DateTime.now().subtract(Duration(days: daysAgo));
  return <String, dynamic>{
    'id': 7,
    'egg_type': 'Chicken',
    'start_date': start.toIso8601String(),
    'end_date': null,
    'egg_quantity': quantity,
    'eggs_hatched': 0,
    'temperature': 37.5,
    'status': 'Active',
  };
}

/// Stands in for the Supabase REST API with a STATEFUL session list: session
/// queries honour `status=`, `id=` and `limit=` filters, and the completion
/// owner result RPC is applied atomically to the stored row.
bool _resultWrite(http.Request request) =>
    request.method == 'POST' &&
    request.url.path.endsWith('/rpc/shared_submit_result');

class _FakeSupabaseApi extends http.BaseClient {
  List<Map<String, dynamic>> sessions = [];
  bool failComplete = false;
  bool ignoreComplete = false;
  Completer<void>? completionGate;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final row = request as http.Request;
    requests.add(row);

    // Existing owner-result RPC: the server owns approval and timestamps.
    if (_resultWrite(row)) {
      if (completionGate != null) await completionGate!.future;
      if (failComplete) {
        return http.StreamedResponse(
          Stream.value(utf8.encode('{"message":"internal error"}')),
          500,
          request: row,
          headers: {'content-type': 'application/json'},
        );
      }
      final body = jsonDecode(row.body) as Map<String, dynamic>;
      for (final s in sessions) {
        if (!ignoreComplete && s['id'] == body['p_session_id']) {
          s.addAll({
            'status': 'Completed',
            'eggs_hatched': body['p_eggs_hatched'],
            'end_date': DateTime.now().toIso8601String(),
          });
        }
      }
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'result_id': 'owner-result',
              'session_id': body['p_session_id'],
              'submitted_by': fixtureOwnerId,
              'eggs_hatched': body['p_eggs_hatched'],
              'status': 'approved',
            }),
          ),
        ),
        200,
        request: row,
        headers: {'content-type': 'application/json'},
      );
    }

    final wantsSingle = (row.headers['Accept'] ?? '').contains(
      'vnd.pgrst.object+json',
    );

    String body;
    if (row.url.path.contains('incubator_sessions')) {
      var rows = sessions;
      final status = row.url.queryParameters['status'];
      if (status != null) {
        final v = status.startsWith('eq.') ? status.substring(3) : status;
        rows = rows.where((s) => '${s['status']}' == v).toList();
      }
      final id = row.url.queryParameters['id'];
      if (id != null && id.startsWith('eq.')) {
        final v = id.startsWith('eq.') ? id.substring(3) : id;
        rows = rows.where((s) => '${s['id']}' == v).toList();
      }
      final limit = row.url.queryParameters['limit'];
      if (limit != null) {
        rows = rows.take(int.tryParse(limit) ?? rows.length).toList();
      }
      body = wantsSingle
          ? (rows.isEmpty ? 'null' : jsonEncode(rows.first))
          : jsonEncode(rows);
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

  setUp(() {
    api.failComplete = false;
    api.ignoreComplete = false;
    api.completionGate = null;
    // Each test asserts on the requests made by THAT test only.
    api.requests.clear();
  });
  tearDown(
    () => expect(
      api.requests.where((r) => r.method == 'PATCH'),
      isEmpty,
      reason: 'Completion must never use the legacy session UPDATE',
    ),
  );

  /// Pumps [home] on a phone-sized surface and waits out the loads.
  Future<void> pumpAt(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(450, 836);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> openCompletion(
    WidgetTester tester,
    Map<String, dynamic> session,
  ) async {
    await pumpAt(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => showFinishBatchDialog(context, session: session),
            child: const Text('Open completion'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open completion'));
    await tester.pumpAndSettle();
  }

  for (final quantity in <Object?>[0, -1, null, '8']) {
    testWidgets('invalid original eggs set $quantity blocks completion', (
      tester,
    ) async {
      final row = _activeRow()..['egg_quantity'] = quantity;
      api.sessions = [row];
      await openCompletion(tester, row);
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(
        find.textContaining('Original eggs set is missing'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<ElevatedButton>(
              find.widgetWithText(ElevatedButton, 'Finish Batch'),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Confirmation summary'), findsNothing);
      expect(api.requests.where(_resultWrite), isEmpty);
    });
  }

  testWidgets('maximum manual count previews and saves exactly that count', (
    tester,
  ) async {
    api.sessions = [_activeRow()];
    await openCompletion(tester, api.sessions.single);
    expect(find.text('Eggs set: 8'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '8');
    await tester.pump();
    expect(find.text('Hatchability: 100.0%'), findsOneWidget);
    expect(find.text('Hatchability: (8 / 8) × 100 = 100.0%'), findsOneWidget);
    expect(api.requests.where(_resultWrite), isEmpty);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Finish Batch'));
    await tester.pumpAndSettle();
    expect(api.sessions.single['eggs_hatched'], 8);
    expect(find.text('Finish batch record?'), findsNothing);
    expect(api.requests.where(_resultWrite), hasLength(1));
  });

  testWidgets('pending save cannot show success or submit twice', (
    tester,
  ) async {
    api.sessions = [_activeRow()];
    api.completionGate = Completer<void>();
    await openCompletion(tester, api.sessions.single);
    await tester.enterText(find.byType(TextField), '1');
    await tester.pump();
    expect(find.text('Hatchability: 12.5%'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Finish Batch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Finish batch record?'), findsOneWidget);
    expect(api.sessions.single['status'], 'Active');
    expect(api.requests.where(_resultWrite), hasLength(1));
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton).last).onPressed,
      isNull,
    );
    api.completionGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Finish batch record?'), findsNothing);
  });

  testWidgets(
    'HTTP success without matching persisted result is not completion',
    (tester) async {
      api.sessions = [_activeRow()];
      api.ignoreComplete = true;
      await openCompletion(tester, api.sessions.single);
      await tester.enterText(find.byType(TextField), '6');
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Finish Batch'));
      await tester.pumpAndSettle();
      expect(find.text('Finish batch record?'), findsOneWidget);
      expect(find.text('Save not confirmed'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Save not confirmed')).dy,
        lessThan(tester.getTopLeft(find.byType(TextField)).dy),
      );
      expect(api.sessions.single['status'], 'Active');
    },
  );

  testWidgets('changed original eggs set blocks the write', (tester) async {
    api.sessions = [_activeRow()];
    await openCompletion(
      tester,
      Map<String, dynamic>.from(api.sessions.single),
    );
    api.sessions.single['egg_quantity'] = 7;
    await tester.enterText(find.byType(TextField), '8');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Finish Batch'));
    await tester.pumpAndSettle();
    expect(api.requests.where(_resultWrite), isEmpty);
    expect(find.text('Save not confirmed'), findsOneWidget);
  });

  testWidgets('cancel never persists a manual count', (tester) async {
    api.sessions = [_activeRow()];
    await openCompletion(tester, api.sessions.single);
    await tester.enterText(find.byType(TextField), '6');
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.requests.where(_resultWrite), isEmpty);
    expect(api.sessions.single['status'], 'Active');
  });

  testWidgets('saved session date is not confirmed physical Start', (
    tester,
  ) async {
    api.sessions = [_activeRow(daysAgo: 3)];
    await pumpAt(
      tester,
      activeIncubationScreenFor(api.sessions.first, service: SupabaseService()),
    );

    expect(find.text('Day 4 of 21'), findsNothing);
    expect(find.text('—/21'), findsOneWidget);
    // The farmer can end this batch whenever they choose.
    expect(find.text('Finish Batch'), findsOneWidget);
    expect(
      find.textContaining('does not switch off the incubator'),
      findsOneWidget,
    );
  });

  testWidgets(
    'finishing saves the exact hatched count and completes the batch',
    (tester) async {
      api.sessions = [_activeRow()];
      await pumpAt(
        tester,
        activeIncubationScreenFor(
          api.sessions.first,
          service: SupabaseService(),
        ),
      );

      await tester.ensureVisible(find.text('Finish Batch'));
      await tester.tap(find.text('Finish Batch'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The dialog opens with the batch details and a preview placeholder.
      expect(find.text('Finish batch record?'), findsOneWidget);
      expect(find.textContaining('Chicken \u00B7 8 eggs'), findsOneWidget);
      expect(
        find.textContaining('Enter the hatched count to preview'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), '6');
      await tester.pump();
      expect(find.text('Hatchability: 75.0%'), findsOneWidget);
      expect(find.text('Confirmation summary'), findsOneWidget);
      expect(find.text('Eggs set: 8; manually hatched: 6'), findsOneWidget);

      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Finish Batch').last,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 300));

      // Exactly one owner result RPC, followed by matching persisted readback.
      final patch = api.requests.singleWhere(_resultWrite);
      final body = jsonDecode(patch.body) as Map<String, dynamic>;
      expect(body, {'p_session_id': 7, 'p_eggs_hatched': 6});
      expect(api.sessions.single['status'], 'Completed');
      expect(api.sessions.single['end_date'], isNotNull);

      // The farmer lands on a fresh dashboard: the batch is finished, so a
      // new incubation may start.
      expect(find.byType(ActiveIncubationScreen), findsNothing);
      expect(find.text('Start a new incubation'), findsOneWidget);

      // The prominent saved-result card persists; it is not a timed snackbar.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Hatch results saved'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Hatch results saved')).dy,
        lessThan(tester.getTopLeft(find.text('Start a new incubation')).dy),
      );
    },
  );

  testWidgets(
    'invalid counts are rejected before anything is sent to the database',
    (tester) async {
      api.sessions = [_activeRow()];
      await pumpAt(
        tester,
        activeIncubationScreenFor(
          api.sessions.first,
          service: SupabaseService(),
        ),
      );

      await tester.ensureVisible(find.text('Finish Batch'));
      await tester.tap(find.text('Finish Batch'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      Future<void> check(String input) async {
        await tester.enterText(find.byType(TextField), input);
        await tester.pump();
        final button = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Finish Batch').last,
        );
        expect(
          button.onPressed,
          isNull,
          reason: 'input "$input" must be invalid',
        );
      }

      await check('9'); // above the original 8 eggs
      expect(find.text('Enter a whole number from 0 to 8.'), findsOneWidget);
      await check('-1'); // negative
      await check('1.5'); // decimal
      await check('+1'); // signed/non-digit input
      await check('0x2'); // hexadecimal is not a manual decimal count
      await check('abc'); // not a number
      await check(''); // nothing entered

      // Nothing ever reached the database.
      expect(api.requests.where(_resultWrite), isEmpty);
    },
  );

  testWidgets('zero hatched eggs is a valid, saved result', (tester) async {
    api.sessions = [_activeRow()];
    await pumpAt(
      tester,
      activeIncubationScreenFor(api.sessions.first, service: SupabaseService()),
    );

    await tester.ensureVisible(find.text('Finish Batch'));
    await tester.tap(find.text('Finish Batch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField), '0');
    await tester.pump();
    expect(find.text('Hatchability: 0.0%'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Finish Batch').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final patch = api.requests.singleWhere(_resultWrite);
    final body = jsonDecode(patch.body) as Map<String, dynamic>;
    expect(body, {'p_session_id': 7, 'p_eggs_hatched': 0});
    expect(api.sessions.single['status'], 'Completed');

    // Drain the confirmation snackbar's auto-hide timer.
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a failed save keeps the batch incubating and explains why', (
    tester,
  ) async {
    api.sessions = [_activeRow()];
    api.failComplete = true;
    await pumpAt(
      tester,
      activeIncubationScreenFor(api.sessions.first, service: SupabaseService()),
    );

    await tester.ensureVisible(find.text('Finish Batch'));
    await tester.tap(find.text('Finish Batch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField), '6');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Finish Batch').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // A clear error is shown and the dialog stays open for a retry.
    expect(find.text('Save not confirmed'), findsOneWidget);
    expect(find.text('Finish batch record?'), findsOneWidget);

    // The stored batch is untouched - still Active.
    expect(api.sessions.single['status'], 'Active');
    expect(api.sessions.single['eggs_hatched'], 0);
  });

  testWidgets('an overdue batch is never completed automatically - only the '
      'farmer ends it', (tester) async {
    // Started 40 days ago: far beyond the 21-day cycle, yet the record is
    // still Active and nothing completes it by itself.
    api.sessions = [_activeRow(daysAgo: 40)];
    await pumpAt(
      tester,
      activeIncubationScreenFor(api.sessions.first, service: SupabaseService()),
    );

    await tester.ensureVisible(find.text('Finish Batch'));
    expect(find.text('Finish Batch'), findsOneWidget);
    expect(api.requests.where(_resultWrite), isEmpty);
    expect(api.sessions.single['status'], 'Active');
  });

  testWidgets('a batch that is already finished cannot be incubated or '
      're-completed', (tester) async {
    final row = _activeRow()
      ..addAll({
        'status': 'Completed',
        'end_date': DateTime.now().toIso8601String(),
        'eggs_hatched': 6,
      });
    api.sessions = [row];
    await pumpAt(
      tester,
      activeIncubationScreenFor(row, service: SupabaseService()),
    );

    expect(find.text('This batch record is closed'), findsOneWidget);
    expect(find.text('Finish Batch'), findsNothing);
    expect(find.text('Day 1 of 21'), findsNothing);
  });

  testWidgets('after a successful finish a new incubation can start', (
    tester,
  ) async {
    api.sessions = [_activeRow()];
    await pumpAt(
      tester,
      activeIncubationScreenFor(api.sessions.first, service: SupabaseService()),
    );

    await tester.ensureVisible(find.text('Finish Batch'));
    await tester.tap(find.text('Finish Batch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), '7');
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Finish Batch').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.sessions.single['status'], 'Completed');

    // Drain the confirmation snackbar's auto-hide timer.
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));

    // The farmer starts the next batch through Home's primary button, the
    // same path the app offers after a completion.
    await tester.tap(find.text('Start a new incubation'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // With no Active row left, setup opens straight to the form.
    expect(find.text('What are you hatching?'), findsOneWidget);
    expect(find.text('A saved batch already exists'), findsNothing);
  });
}
