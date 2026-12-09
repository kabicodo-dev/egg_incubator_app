import 'dart:async';

import 'package:egg_incubator_app/controllers/arduino_controller.dart';
import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/screens/incubation/active_incubation_screen.dart';
import 'package:egg_incubator_app/services/arduino_protocol.dart';
import 'package:egg_incubator_app/services/arduino_serial_service.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/cloud_monitoring_readings.dart';
import 'package:egg_incubator_app/widgets/hardware/hardware_status_pill.dart';
import 'package:egg_incubator_app/widgets/hardware/live_incubator_status_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _now = '2026-12-07T06:14:00Z';

/// A cloud row exactly as the `latest_reading` RPC returns it; the freshness
/// fields are the server's, never the phone's.
Map<String, dynamic> _row({
  String? freshnessState = 'fresh',
  String? measuredAt = '2026-12-07T04:00:00Z',
  String? receivedAt = '2026-12-07T04:01:00Z',
  String clockStatus = 'synced',
}) => {
  'id': 1,
  'session_id': 91,
  'temperature_c': 37.6,
  'humidity_percent': 54,
  'temperature_status': 'valid',
  'humidity_status': 'valid',
  'measured_at': measuredAt,
  'clock_status': clockStatus,
  'received_at': receivedAt,
  'freshness_state': freshnessState,
  'freshness_reason': null,
  'freshness_checked_at': _now,
};

CloudReadingSnapshot _snapshot(Map<String, dynamic> row) =>
    CloudReadingSnapshot.fromRow(row);

Text _label(WidgetTester tester) => tester.widget<Text>(
  find.byKey(const ValueKey('hardware-status-pill-label')),
);

Text _detail(WidgetTester tester) => tester.widget<Text>(
  find.byKey(const ValueKey('hardware-status-pill-detail')),
);

Future<void> _showPill(
  WidgetTester tester,
  Widget pill, {
  double width = 390,
  double height = 700,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, height),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(body: Stack(children: [pill])),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// One stored Active batch plus the RPC row the screen's cloud section reads.
class _ScreenService extends SupabaseService {
  _ScreenService({this.reading, this.status = 'Active'});

  final Map<String, dynamic>? reading;
  final String status;
  int readingRequests = 0;

  @override
  Future<Map<String, dynamic>?> getSessionById(int id) async => {
    'id': id,
    'egg_type': 'Chicken',
    'egg_quantity': 12,
    'start_date': '2026-11-01T00:00:00Z',
    'end_date': null,
    'eggs_hatched': null,
    'temperature': 37.5,
    'status': status,
    '_access_role': 'owner',
  };

  @override
  Future<Map<String, dynamic>?> getLatestReading({int? sessionId}) async {
    readingRequests += 1;
    return reading;
  }
}

Future<void> _showScreen(
  WidgetTester tester,
  SupabaseService service, {
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 1400),
          textScaler: TextScaler.linear(scale),
        ),
        child: ActiveIncubationScreen(
          species: defaultSpeciesList.first,
          eggCount: 12,
          batchId: 'Batch #91',
          sessionId: 91,
          startDate: DateTime.utc(2026, 11, 1),
          service: service,
          now: () => DateTime.parse(_now),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Local serial transport that reports a connected, live controller. It is
/// here only to prove a phone-side "connected" value cannot drive the pill.
class _FakeSerial implements ArduinoSerialService {
  final _connection = StreamController<ArduinoConnectionState>();
  final _telemetry = StreamController<ArduinoTelemetry>();
  final _ack = StreamController<ArduinoAck>();
  final _error = StreamController<String>();

  @override
  Stream<ArduinoConnectionState> get connectionStream => _connection.stream;
  @override
  Stream<ArduinoTelemetry> get telemetryStream => _telemetry.stream;
  @override
  Stream<ArduinoAck> get ackStream => _ack.stream;
  @override
  Stream<String> get errorStream => _error.stream;
  @override
  bool get isConnected => true;

  @override
  Future<List<String>> listPorts() async => const [];
  @override
  Future<void> connect({required String portName, int baudRate = 9600}) async {}
  @override
  Future<void> disconnect() async {}
  @override
  Future<ArduinoAck> sendCommand(
    ArduinoCommand command, {
    Duration timeout = const Duration(seconds: 3),
  }) async => ArduinoAck(
    id: command.id,
    success: true,
    actuator: command.actuator,
    state: command.state,
  );
  @override
  Future<void> sendLcdUpdate(LcdUpdateCommand lcdCommand) async {}
  @override
  Future<void> dispose() async {
    await _connection.close();
    await _telemetry.close();
    await _ack.close();
    await _error.close();
  }

  void emitConnectedAndTelemetry() {
    _connection.add(
      const ArduinoConnectionState(
        status: ArduinoConnectionStatus.connected,
        portName: 'COM-test',
      ),
    );
    _telemetry.add(
      ArduinoTelemetry.fromJson({
        'type': 'telemetry',
        'incubator': {'temperature': 37.5, 'humidity': 50},
      }, receivedAt: DateTime.now()),
    );
  }
}

void main() {
  group('HardwareStatusPill states', () {
    testWidgets('server fresh shows Online in the success colour', (
      tester,
    ) async {
      await _showPill(
        tester,
        HardwareStatusPill(reading: _snapshot(_row(freshnessState: 'fresh'))),
      );
      expect(_label(tester).data, 'Online');
      expect(_label(tester).style!.color, AppColors.success);
      expect(_detail(tester).data, 'measured 7 Dec 2026 · 12:00 PM PHT');
      expect(find.byIcon(Icons.sensors), findsOneWidget);
      expect(
        find.byKey(const ValueKey('hardware-status-pill')),
        findsOneWidget,
      );
    });

    testWidgets('server stale shows Offline in the warning colour', (
      tester,
    ) async {
      await _showPill(
        tester,
        HardwareStatusPill(reading: _snapshot(_row(freshnessState: 'stale'))),
      );
      expect(_label(tester).data, 'Offline');
      expect(_label(tester).style!.color, AppColors.warning);
      expect(find.byIcon(Icons.sensors_off), findsOneWidget);
      expect(find.text('Online'), findsNothing);
    });

    testWidgets('a row the server did not classify stays Unknown', (
      tester,
    ) async {
      await _showPill(
        tester,
        HardwareStatusPill(
          reading: _snapshot(
            _row(freshnessState: null, clockStatus: 'unsynced'),
          ),
        ),
      );
      expect(_label(tester).data, 'Unknown');
      expect(_label(tester).style!.color, AppColors.textSecondary);
      expect(find.text('Online'), findsNothing);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('no reading yet stays Unknown with honest wording', (
      tester,
    ) async {
      await _showPill(tester, const HardwareStatusPill(reading: null));
      expect(_label(tester).data, 'Unknown');
      expect(_detail(tester).data, 'no readings yet');
      expect(find.text('Online'), findsNothing);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('a failed read is Unknown, not Offline or Online', (
      tester,
    ) async {
      await _showPill(
        tester,
        const HardwareStatusPill(reading: null, unavailable: true),
      );
      expect(_label(tester).data, 'Unknown');
      expect(_detail(tester).data, 'readings unavailable');
    });

    testWidgets('a reading without a measurement time never fabricates one', (
      tester,
    ) async {
      await _showPill(
        tester,
        HardwareStatusPill(
          reading: _snapshot(_row(freshnessState: 'stale', measuredAt: null)),
        ),
      );
      expect(_label(tester).data, 'Offline');
      expect(_detail(tester).data, 'measured time unavailable');
    });

    testWidgets('320 px at 2.0 text scale fits without overflow', (
      tester,
    ) async {
      await _showPill(
        tester,
        HardwareStatusPill(reading: _snapshot(_row(freshnessState: 'fresh'))),
        width: 320,
        scale: 2,
      );
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(
        find.byKey(const ValueKey('hardware-status-pill')),
      );
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.bottom, lessThanOrEqualTo(700));
      expect(_label(tester).data, 'Online');
    });
  });

  group('pill is driven only by the server classification', () {
    testWidgets('a live local controller never makes the pill Online', (
      tester,
    ) async {
      final serial = _FakeSerial();
      final controller = ArduinoController(service: serial);
      serial.emitConnectedAndTelemetry();
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }
      // The phone-side link really is live in this test...
      expect(controller.isConnected, isTrue);
      expect(controller.isLive, isTrue);

      // ...but the pill still has no reading to show.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                LiveIncubatorStatusCard(controller: controller),
                const HardwareStatusPill(reading: null),
              ],
            ),
          ),
        ),
      );
      // No pumpAndSettle: the live controller refreshes on a periodic timer.
      await tester.pump();
      await tester.pump();

      final pill = find.byKey(const ValueKey('hardware-status-pill'));
      expect(pill, findsOneWidget);
      expect(
        find.descendant(of: pill, matching: find.text('Unknown')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pill, matching: find.text('Online')),
        findsNothing,
      );
      for (final forbidden in ['connected', 'ESP32', 'online']) {
        expect(
          find.descendant(of: pill, matching: find.textContaining(forbidden)),
          findsNothing,
          reason: 'the pill must not claim "$forbidden"',
        );
      }

      // Stop the controller's periodic refresh (it also disposes the fake
      // transport) before the test ends.
      controller.dispose();
    });
  });

  group('ActiveIncubationScreen wiring', () {
    testWidgets('an Active batch shows the pill from the same single read', (
      tester,
    ) async {
      final service = _ScreenService(reading: _row(freshnessState: 'fresh'));
      await _showScreen(tester, service);

      expect(find.byType(HardwareStatusPill), findsOneWidget);
      expect(_label(tester).data, 'Online');
      // The cloud section still renders the same row, and it was read once.
      expect(
        find.byKey(const ValueKey('cloud-monitoring-card')),
        findsOneWidget,
      );
      expect(find.text('Reading fresh'), findsOneWidget);
      expect(service.readingRequests, 1);
    });

    testWidgets('a stale server reading shows Offline on the screen', (
      tester,
    ) async {
      await _showScreen(
        tester,
        _ScreenService(reading: _row(freshnessState: 'stale')),
      );
      expect(_label(tester).data, 'Offline');
      expect(find.text('Reading stale'), findsOneWidget);
    });

    testWidgets('a closed batch record shows no hardware pill', (tester) async {
      await _showScreen(
        tester,
        _ScreenService(
          reading: _row(freshnessState: 'fresh'),
          status: 'Completed',
        ),
      );
      expect(find.byType(HardwareStatusPill), findsNothing);
      expect(find.text('This batch record is closed'), findsOneWidget);
    });

    testWidgets('no cloud row shows Unknown with no readings yet', (
      tester,
    ) async {
      final service = _ScreenService();
      await _showScreen(tester, service);
      expect(_label(tester).data, 'Unknown');
      expect(_detail(tester).data, 'no readings yet');
      expect(find.text('No readings received yet'), findsOneWidget);
      expect(service.readingRequests, 1);
    });

    testWidgets('320 px at 2.0 text scale keeps the screen and pill intact', (
      tester,
    ) async {
      await _showScreen(
        tester,
        _ScreenService(reading: _row(freshnessState: 'fresh')),
        width: 320,
        scale: 2,
      );
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(
        find.byKey(const ValueKey('hardware-status-pill')),
      );
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    });
  });
}
