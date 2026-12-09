// Home's floating hardware status pill.
//
// The pill is the existing widget with its existing rule: it may only report
// what the server's `latest_reading` classification says about the Active
// batch. These tests drive Home through a fake service that returns a raw RPC
// row, then check the labels, how many reads Home made and when it made them.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:egg_incubator_app/models/shared_session_id.dart';
import 'package:egg_incubator_app/models/shared_workspace.dart';
import 'package:egg_incubator_app/navigation/main_navigation.dart';
import 'package:egg_incubator_app/screens/home/home_screen.dart';
import 'package:egg_incubator_app/services/shared_workspace_service.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/widgets/hardware/hardware_status_pill.dart';

/// A cloud row exactly as the `latest_reading` RPC returns it. The freshness
/// fields belong to the server; the phone never recalculates them.
Map<String, dynamic> _readingRow({String? freshnessState = 'fresh'}) => {
  'id': 1,
  'session_id': 9,
  'temperature_c': 37.6,
  'humidity_percent': 54,
  'temperature_status': 'valid',
  'humidity_status': 'valid',
  'measured_at': '2026-12-07T04:00:00Z',
  'clock_status': 'synced',
  'received_at': '2026-12-07T04:01:00Z',
  'freshness_state': freshnessState,
  'freshness_reason': null,
  'freshness_checked_at': '2026-12-07T06:14:00Z',
};

Map<String, dynamic> _session({int id = 9, String status = 'Active'}) => {
  'id': id,
  'egg_type': 'Chicken',
  'egg_quantity': 12,
  'start_date': '2026-12-01T08:00:00',
  'end_date': status == 'Completed' ? '2026-12-22T08:00:00' : null,
  'eggs_hatched': status == 'Completed' ? 11 : null,
  'temperature': 37.5,
  'status': status,
  '_access_role': 'owner',
};

/// Legacy-service double: it answers the batch list and the batch-scoped
/// reading reads, and counts every reading request it receives.
class _HomeService extends SupabaseService {
  _HomeService({this.sessions = const [], this.reading});

  final List<Map<String, dynamic>> sessions;

  /// Mutable so a test can flip what the server reports between refreshes.
  Map<String, dynamic>? reading;
  bool failReading = false;
  int readingRequests = 0;
  final List<int> readingSessionIds = [];

  @override
  Future<List<Map<String, dynamic>>> getSessions() async => sessions;

  @override
  Future<Map<String, dynamic>?> getLatestReading({int? sessionId}) async {
    readingRequests += 1;
    if (sessionId != null) readingSessionIds.add(sessionId);
    if (failReading) throw StateError('reading read failed');
    return reading;
  }
}

/// Workspace reader double. Its `client` is never touched: the injected
/// service is the one Home reads through, so no real client is created.
class _WorkspaceReader implements SharedWorkspaceReader {
  _WorkspaceReader(this.workspace);

  final SharedWorkspace workspace;
  int loads = 0;

  @override
  Future<SharedWorkspace> load() async {
    loads += 1;
    return workspace;
  }

  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) async =>
      workspace.sessions.firstWhere((s) => s.id == id);

  @override
  SupabaseClient get client =>
      throw UnimplementedError('the injected service supplies the client');

  @override
  void dispose() {}
}

SharedWorkspace _workspace({String status = 'Active'}) => SharedWorkspace(
  accountId: 'owner-account',
  canManageOwned: true,
  sessions: [
    SharedWorkspaceSession(
      id: SharedSessionId.parse('91'),
      species: 'Chicken',
      status: status,
      role: 'owner',
      canManageAccess: true,
      quantity: 12,
      storedStart: '2026-12-01',
    ),
  ],
);

Finder _pill() => find.byKey(const ValueKey('hardware-status-pill'));

Finder _inPill(Finder matching) =>
    find.descendant(of: _pill(), matching: matching);

Text _label(WidgetTester tester) => tester.widget<Text>(
  find.byKey(const ValueKey('hardware-status-pill-label')),
);

Text _detail(WidgetTester tester) => tester.widget<Text>(
  find.byKey(const ValueKey('hardware-status-pill-detail')),
);

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(450, 836),
  double scale = 1,
  bool scaffold = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final screen = MediaQuery(
    data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
    // Home always renders inside the shell's Scaffold in the app, so the tests
    // provide the same Material/text-style context (and a real SafeArea).
    child: scaffold ? Scaffold(body: home) : home,
  );
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Home re-reads the Active batch's cloud row on this cadence while visible.
const _refreshInterval = Duration(seconds: 30);

/// Advances fake time by one refresh interval and lets the read settle.
Future<void> _tick(WidgetTester tester) async {
  await tester.pump(_refreshInterval);
  await tester.pump();
}

void main() {
  group('the pill follows the server classification', () {
    testWidgets('a fresh server reading shows Online', (tester) async {
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(freshnessState: 'fresh'),
      );
      await _pump(tester, HomeScreen(service: service));

      expect(_pill(), findsOneWidget);
      expect(_label(tester).data, 'Online');
      expect(_detail(tester).data, 'measured 7 Dec 2026 · 12:00 PM PHT');
      expect(_inPill(find.byIcon(Icons.sensors)), findsOneWidget);
    });

    testWidgets('a stale server reading shows Offline', (tester) async {
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(freshnessState: 'stale'),
      );
      await _pump(tester, HomeScreen(service: service));

      expect(_label(tester).data, 'Offline');
      expect(_inPill(find.byIcon(Icons.sensors_off)), findsOneWidget);
      expect(_inPill(find.text('Online')), findsNothing);
    });

    testWidgets('a row the server did not classify stays Unknown', (
      tester,
    ) async {
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(freshnessState: null),
      );
      await _pump(tester, HomeScreen(service: service));

      expect(_label(tester).data, 'Unknown');
      expect(_inPill(find.text('Online')), findsNothing);
      expect(_inPill(find.text('Offline')), findsNothing);
    });

    testWidgets('no reading at all shows Unknown with "no readings yet"', (
      tester,
    ) async {
      final service = _HomeService(sessions: [_session()], reading: null);
      await _pump(tester, HomeScreen(service: service));

      expect(_label(tester).data, 'Unknown');
      expect(_detail(tester).data, 'no readings yet');
      expect(_inPill(find.text('Online')), findsNothing);
      expect(_inPill(find.text('Offline')), findsNothing);
    });

    testWidgets('a failed read is Unknown, never Offline or Online', (
      tester,
    ) async {
      final service = _HomeService(sessions: [_session()])..failReading = true;
      await _pump(tester, HomeScreen(service: service));

      expect(_label(tester).data, 'Unknown');
      expect(_detail(tester).data, 'readings unavailable');
      expect(_inPill(find.text('Offline')), findsNothing);
      expect(_inPill(find.text('Online')), findsNothing);
    });

    testWidgets('the server classification is not recomputed on the phone', (
      tester,
    ) async {
      // The measurement is hours old, but the server still says "fresh".
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(freshnessState: 'fresh'),
      );
      await _pump(tester, HomeScreen(service: service));

      // A local threshold would have called this offline; the pill does not.
      expect(_label(tester).data, 'Online');
      expect(_detail(tester).data, 'measured 7 Dec 2026 · 12:00 PM PHT');
    });

    testWidgets('with no Active batch there is no pill and no reading read', (
      tester,
    ) async {
      final service = _HomeService(
        sessions: [_session(id: 3, status: 'Completed')],
        reading: _readingRow(),
      );
      await _pump(tester, HomeScreen(service: service));

      expect(_pill(), findsNothing);
      expect(find.byType(HardwareStatusPill), findsNothing);
      expect(find.text('Unknown'), findsNothing);
      expect(service.readingRequests, 0);
      expect(find.text('Start a new incubation'), findsOneWidget);
    });
  });

  group('the pill refreshes on a bounded cadence', () {
    testWidgets('one read per load, scoped to the Active batch only', (
      tester,
    ) async {
      final service = _HomeService(
        sessions: [
          _session(id: 3, status: 'Completed'),
          _session(id: 9),
        ],
        reading: _readingRow(),
      );
      await _pump(tester, HomeScreen(service: service));

      expect(service.readingRequests, 1);
      expect(service.readingSessionIds, [9]);
      expect(_label(tester).data, 'Online');
    });

    testWidgets('each 30 s tick re-reads exactly once', (tester) async {
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(),
      );
      await _pump(tester, HomeScreen(service: service));
      expect(service.readingRequests, 1);

      await _tick(tester);
      expect(service.readingRequests, 2);
      // A rebuild in between is not another request.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(service.readingRequests, 2);

      await _tick(tester);
      expect(service.readingRequests, 3);
    });

    testWidgets('a server flip on the tick turns Online into Offline', (
      tester,
    ) async {
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(freshnessState: 'fresh'),
      );
      await _pump(tester, HomeScreen(service: service));
      expect(_label(tester).data, 'Online');

      service.reading = _readingRow(freshnessState: 'stale');
      await _tick(tester);
      expect(service.readingRequests, 2);
      expect(_label(tester).data, 'Offline');
    });

    testWidgets('a failed refresh keeps the last known state, then ages out', (
      tester,
    ) async {
      var clock = DateTime.utc(2026, 12, 7, 6, 14);
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(freshnessState: 'fresh'),
      );
      await _pump(tester, HomeScreen(service: service, now: () => clock));
      expect(_label(tester).data, 'Online');

      // A transient failure does not flip a fresh reading to Unknown/Offline.
      service.failReading = true;
      await _tick(tester);
      expect(service.readingRequests, 2);
      expect(_label(tester).data, 'Online');
      expect(_detail(tester).data, 'measured 7 Dec 2026 · 12:00 PM PHT');

      // Once that last successful read is older than the server's freshness
      // window, its classification can no longer be presented.
      clock = clock.add(const Duration(minutes: 3));
      await _tick(tester);
      expect(_label(tester).data, 'Unknown');
      expect(_detail(tester).data, 'readings unavailable');
    });

    testWidgets('dispose cancels the timer: no read after the screen closes', (
      tester,
    ) async {
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(),
      );
      await _pump(tester, HomeScreen(service: service));
      expect(service.readingRequests, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 5));
      expect(service.readingRequests, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a paused app stops polling, and resume re-reads once', (
      tester,
    ) async {
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(),
      );
      await _pump(tester, HomeScreen(service: service));
      expect(service.readingRequests, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      await tester.pump(const Duration(minutes: 5));
      expect(
        service.readingRequests,
        1,
        reason: 'there must be no background polling while paused',
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(service.readingRequests, 2);

      // The bounded cadence is back after the resume.
      await _tick(tester);
      expect(service.readingRequests, 3);
    });
  });

  group('the pill stays clear of Home content', () {
    testWidgets('it floats above the bottom navigation, not over it', (
      tester,
    ) async {
      final service = _HomeService(
        sessions: [_session()],
        reading: _readingRow(),
      );
      await _pump(tester, MainNavigation(service: service), scaffold: false);

      expect(_pill(), findsOneWidget);
      final pill = tester.getRect(_pill());
      final nav = tester.getRect(find.byType(MainBottomBar));
      expect(
        pill.bottom,
        lessThanOrEqualTo(nav.top),
        reason: 'the pill must clear the bottom navigation bar',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the "Readings unavailable" notice is unchanged and not '
        'covered by the pill', (tester) async {
      final reader = _WorkspaceReader(_workspace());
      final service = _HomeService(reading: _readingRow());
      await _pump(
        tester,
        HomeScreen(workspaceReader: reader, service: service),
        size: const Size(390, 1400),
      );

      // The honest notice is unchanged and still rendered...
      expect(find.text('Readings unavailable'), findsOneWidget);
      expect(
        find.textContaining(
          'Saved batch status does not confirm current incubator operation.',
        ),
        findsOneWidget,
      );
      // ...and the pill describes the same Active batch through the reader's
      // exact session id.
      expect(service.readingSessionIds, [91]);
      expect(_label(tester).data, 'Online');

      final pill = tester.getRect(_pill());
      for (final text in [
        find.text('Readings unavailable'),
        find.textContaining(
          'Saved batch status does not confirm current incubator operation.',
        ),
      ]) {
        expect(
          tester.getRect(text).overlaps(pill),
          isFalse,
          reason: 'the notice text must not be covered by the pill',
        );
      }
    });

    testWidgets('320 px at 2.0 text scale fits, and the last card clears the '
        'pill', (tester) async {
      final reader = _WorkspaceReader(_workspace());
      final service = _HomeService(reading: _readingRow());
      await _pump(
        tester,
        HomeScreen(workspaceReader: reader, service: service),
        size: const Size(320, 800),
        scale: 2,
      );

      expect(tester.takeException(), isNull);
      final pill = tester.getRect(_pill());
      expect(pill.left, greaterThanOrEqualTo(0));
      expect(pill.right, lessThanOrEqualTo(320));
      expect(pill.bottom, lessThanOrEqualTo(800));
      expect(_label(tester).data, 'Online');

      // Scrolled to the end, the final content sits above the pill: the list
      // reserves its own bottom room instead of hiding content behind it.
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -10000),
      );
      await tester.pump();

      final lastText = tester.getRect(
        find.textContaining('No completed batches yet'),
      );
      final pillAfterScroll = tester.getRect(_pill());
      expect(lastText.bottom, lessThanOrEqualTo(pillAfterScroll.top));
      expect(tester.takeException(), isNull);
    });
  });
}
