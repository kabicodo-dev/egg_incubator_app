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

Future<void> _show(
  WidgetTester tester,
  SupabaseService service, {
  double width = 800,
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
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
    ),
  );
  await tester.pumpAndSettle();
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
    await _show(
      tester,
      _FakeService(reading: _row(freshnessState: 'fresh')),
    );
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
    expect(
      find.text('Outside the allowed freshness window.'),
      findsOneWidget,
    );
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
}
