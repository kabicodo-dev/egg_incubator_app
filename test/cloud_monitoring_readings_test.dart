import 'dart:async';

import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/widgets/cloud_monitoring_readings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _now = '2026-12-07T06:14:00Z';

class _FakeService extends SupabaseService {
  _FakeService({this.reading, this.readingError});

  final Map<String, dynamic>? reading;
  final Object? readingError;
  int readingRequests = 0;

  @override
  Future<Map<String, dynamic>?> getLatestReading({int? sessionId}) async {
    readingRequests += 1;
    expect(sessionId, 91);
    if (readingError != null) throw readingError!;
    return reading;
  }
}

/// Service double for the refresh cadence. Its reading can change between
/// ticks, a [gate] holds a request open, and it records the highest number of
/// simultaneous requests so overlap is directly observable.
class _RefreshService extends SupabaseService {
  _RefreshService({this.reading});

  Map<String, dynamic>? reading;
  Object? error;
  int readingRequests = 0;
  int inFlight = 0;
  int maxInFlight = 0;
  Completer<void>? gate;

  @override
  Future<Map<String, dynamic>?> getLatestReading({int? sessionId}) async {
    readingRequests += 1;
    inFlight += 1;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    try {
      final pending = gate;
      if (pending != null) await pending.future;
      final failure = error;
      if (failure != null) throw failure;
      return reading;
    } finally {
      inFlight -= 1;
    }
  }
}

Map<String, dynamic> _row({
  Object? temperature = 37.6,
  Object? humidity = 54,
  String temperatureStatus = 'valid',
  String humidityStatus = 'valid',
  String? measuredAt = '2026-12-07T04:00:00Z',
  String receivedAt = '2026-12-07T04:01:00Z',
  String clockStatus = 'synced',
  String freshnessState = 'fresh',
  String? freshnessReason,
  String freshnessCheckedAt = '2026-12-07T06:14:00Z',
}) => {
  'id': 1,
  'session_id': 91,
  'temperature_c': temperature,
  'humidity_percent': humidity,
  'temperature_status': temperatureStatus,
  'humidity_status': humidityStatus,
  'measured_at': measuredAt,
  'clock_status': clockStatus,
  'received_at': receivedAt,
  'freshness_state': freshnessState,
  'freshness_reason': freshnessReason,
  'freshness_checked_at': freshnessCheckedAt,
};

Widget _app(SupabaseService service, {double width = 800}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: Size(width, 1800)),
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: CloudMonitoringSection(
            service: service,
            sessionId: 91,
            now: () => DateTime.parse(_now),
          ),
        ),
      ),
    ),
  );
}

Future<void> _show(
  WidgetTester tester,
  SupabaseService service, {
  double width = 800,
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(service, width: width));
  await tester.pumpAndSettle();
}

/// The section's re-read cadence while mounted and visible.
const _refreshInterval = Duration(seconds: 60);

Future<void> _tick(WidgetTester tester) async {
  await tester.pump(_refreshInterval);
  await tester.pump();
}

void main() {
  testWidgets('no cloud rows shows an honest no-readings state', (
    tester,
  ) async {
    final service = _FakeService();
    await _show(tester, service);
    expect(find.text('No readings received yet'), findsOneWidget);
    expect(find.textContaining('0 °C'), findsNothing);
    expect(find.text('Sensor fault'), findsNothing);
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    expect(service.readingRequests, 1);
  });

  testWidgets('cloud row shows value, measured time and synced clock', (
    tester,
  ) async {
    await _show(tester, _FakeService(reading: _row()));
    expect(find.text('37.6 °C'), findsOneWidget);
    expect(find.text('54.0 %'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('cloud-measured-time')))
          .data,
      contains('7 Dec 2026'),
    );
    expect(find.text('Clock synced'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('cloud-reading-age'))).data,
      'Last reading 2 h 14 min ago',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('cloud-received-time')))
          .data,
      contains('7 Dec 2026'),
    );
  });

  testWidgets('fault and unavailable channels never show a normal value', (
    tester,
  ) async {
    await _show(
      tester,
      _FakeService(
        reading: _row(
          temperature: null,
          humidity: null,
          temperatureStatus: 'fault',
          humidityStatus: 'unavailable',
        ),
      ),
    );
    expect(find.text('Sensor fault'), findsOneWidget);
    expect(find.text('Sensor unavailable'), findsOneWidget);
    expect(find.textContaining('0.0 °C'), findsNothing);
    expect(find.textContaining('0.0 %'), findsNothing);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  testWidgets('unsynced clock keeps receipt time separate from measurement', (
    tester,
  ) async {
    await _show(
      tester,
      _FakeService(reading: _row(measuredAt: null, clockStatus: 'unsynced')),
    );
    expect(find.text('Clock not synced'), findsOneWidget);
    expect(find.text('Measurement time unavailable'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('cloud-received-time')))
          .data,
      contains('7 Dec 2026'),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('cloud-reading-age'))).data,
      'Last report received 2 h 13 min ago',
    );
    expect(find.byKey(const ValueKey('cloud-measured-time')), findsNothing);
  });

  testWidgets('failed cloud read shows no invented value or sensor fault', (
    tester,
  ) async {
    await _show(tester, _FakeService(readingError: StateError('offline')));
    expect(find.text('Cloud readings unavailable'), findsOneWidget);
    expect(find.textContaining('not a sensor fault'), findsOneWidget);
    expect(find.textContaining('could not reach'), findsNothing);
    expect(find.textContaining('0 °C'), findsNothing);
    expect(find.text('No readings received yet'), findsNothing);
    expect(find.text('Sign in to see cloud readings'), findsNothing);
  });

  testWidgets('a signed-out account shows a sign-in state, not a failure', (
    tester,
  ) async {
    await _show(
      tester,
      _FakeService(readingError: const CloudReadingsSignedOutException()),
    );
    expect(find.text('Sign in to see cloud readings'), findsOneWidget);
    expect(find.byKey(const ValueKey('cloud-read-signed-out')), findsOneWidget);
    expect(find.text('Cloud readings unavailable'), findsNothing);
    expect(find.textContaining('not a sensor fault'), findsOneWidget);
    expect(find.text('No readings received yet'), findsNothing);
  });

  testWidgets('a row without a measurement time never fabricates one', (
    tester,
  ) async {
    await _show(
      tester,
      _FakeService(reading: _row(measuredAt: null, clockStatus: 'unknown')),
    );
    expect(find.text('Clock status unknown'), findsOneWidget);
    expect(find.text('Measurement time unavailable'), findsOneWidget);
    expect(find.byKey(const ValueKey('cloud-measured-time')), findsNothing);
    expect(find.textContaining('Last report received'), findsOneWidget);
  });

  testWidgets('server fresh classification is shown without a phone rule', (
    tester,
  ) async {
    await _show(tester, _FakeService(reading: _row(freshnessState: 'fresh')));
    expect(find.text('Reading fresh'), findsOneWidget);
    expect(find.byKey(const ValueKey('cloud-freshness-reason')), findsNothing);
  });

  testWidgets('server stale classification and reason are shown', (
    tester,
  ) async {
    await _show(
      tester,
      _FakeService(
        reading: _row(
          freshnessState: 'stale',
          freshnessReason: 'older_than_threshold',
        ),
      ),
    );
    expect(find.text('Reading stale'), findsOneWidget);
    expect(find.text('Outside the allowed freshness window.'), findsOneWidget);
    expect(find.text('Reading fresh'), findsNothing);
  });

  testWidgets('unknown freshness is never presented as fresh', (tester) async {
    await _show(
      tester,
      _FakeService(
        reading: _row(
          measuredAt: null,
          clockStatus: 'unsynced',
          freshnessState: 'unknown',
          freshnessReason: 'clock_unsynced',
        ),
      ),
    );
    expect(find.text('Freshness unknown'), findsOneWidget);
    expect(find.text('The device clock was not synced.'), findsOneWidget);
    expect(find.text('Reading fresh'), findsNothing);
  });

  group('live refresh', () {
    testWidgets('one initial read, then one reload per 60 s tick', (
      tester,
    ) async {
      final service = _RefreshService(reading: _row());
      await tester.pumpWidget(_app(service));
      await tester.pumpAndSettle();
      expect(service.readingRequests, 1);

      await tester.pump(const Duration(seconds: 59));
      expect(service.readingRequests, 1);

      await _tick(tester);
      expect(service.readingRequests, 2);

      await _tick(tester);
      expect(service.readingRequests, 3);
    });

    testWidgets('a tick during an in-flight read is skipped, not queued', (
      tester,
    ) async {
      final service = _RefreshService(reading: _row())
        ..gate = Completer<void>();
      await tester.pumpWidget(_app(service));
      await tester.pump();
      expect(service.readingRequests, 1);
      expect(service.inFlight, 1);

      // Two cadence ticks pass while the first request is still open.
      await tester.pump(_refreshInterval);
      await tester.pump(_refreshInterval);
      expect(service.readingRequests, 1);
      expect(service.maxInFlight, 1);

      service.gate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('37.6 °C'), findsOneWidget);

      service.gate = null;
      await _tick(tester);
      expect(service.readingRequests, 2);
      expect(service.maxInFlight, 1);
    });

    testWidgets('dispose cancels the timer and ignores a late result', (
      tester,
    ) async {
      final service = _RefreshService(reading: _row())
        ..gate = Completer<void>();
      await tester.pumpWidget(_app(service));
      await tester.pump();
      expect(service.readingRequests, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 5));
      expect(service.readingRequests, 1);

      // The abandoned request must not touch the unmounted state.
      service.gate!.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('pausing stops polling and resume re-reads once', (
      tester,
    ) async {
      final service = _RefreshService(reading: _row());
      await tester.pumpWidget(_app(service));
      await tester.pumpAndSettle();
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

      // The bounded cadence resumes after the immediate re-read.
      await _tick(tester);
      expect(service.readingRequests, 3);
    });

    testWidgets('a refresh shows the new server classification unchanged', (
      tester,
    ) async {
      final service = _RefreshService(reading: _row(freshnessState: 'fresh'));
      await tester.pumpWidget(_app(service));
      await tester.pumpAndSettle();
      expect(find.text('Reading fresh'), findsOneWidget);

      service.reading = _row(
        freshnessState: 'stale',
        freshnessReason: 'older_than_threshold',
      );
      await _tick(tester);

      expect(find.text('Reading stale'), findsOneWidget);
      expect(
        find.text('Outside the allowed freshness window.'),
        findsOneWidget,
      );
      expect(find.text('Reading fresh'), findsNothing);
      expect(find.text('37.6 °C'), findsOneWidget);
    });

    testWidgets('a parent rebuild does not restart the load', (tester) async {
      final first = _RefreshService(reading: _row());
      final second = _RefreshService(reading: _row());
      var service = first;
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: CloudMonitoringSection(
                    service: service,
                    sessionId: 91,
                    now: () => DateTime.parse(_now),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(first.readingRequests, 1);
      expect(find.text('37.6 °C'), findsOneWidget);

      // Screens such as the Active batch build the service from a getter, so a
      // rebuild hands this section a new instance for the same batch.
      service = second;
      rebuild(() {});
      await tester.pump();
      expect(second.readingRequests, 0);
      expect(find.text('37.6 °C'), findsOneWidget);

      // The next cadence read uses the current service.
      await _tick(tester);
      expect(second.readingRequests, 1);
      expect(first.readingRequests, 1);
    });

    testWidgets('a failed refresh shows the failed state, not old values', (
      tester,
    ) async {
      final service = _RefreshService(reading: _row());
      await tester.pumpWidget(_app(service));
      await tester.pumpAndSettle();
      expect(find.text('37.6 °C'), findsOneWidget);

      service.error = StateError('offline');
      await _tick(tester);

      expect(find.text('Cloud readings unavailable'), findsOneWidget);
      expect(find.text('37.6 °C'), findsNothing);
      expect(find.text('Reading fresh'), findsNothing);
      expect(find.textContaining('not a sensor fault'), findsOneWidget);
    });

    testWidgets('the card reports the last check and refreshes manually', (
      tester,
    ) async {
      final service = _RefreshService(reading: _row());
      await tester.pumpWidget(_app(service));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('cloud-updated-at')))
            .data,
        'Updated 2:14 PM PHT',
      );
      expect(find.byKey(const ValueKey('cloud-refresh')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cloud-refresh')));
      await tester.pump();
      await tester.pump();

      expect(service.readingRequests, 2);
      expect(tester.takeException(), isNull);
    });
  });
}
