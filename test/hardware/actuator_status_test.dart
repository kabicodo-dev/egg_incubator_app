import 'package:egg_incubator_app/models/chamber_console_models.dart';
import 'package:egg_incubator_app/services/chamber_control_port.dart';
import 'package:egg_incubator_app/widgets/hardware/actuator_status_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chamber_test_fixtures.dart';

Future<void> _pumpActuator(
  WidgetTester tester,
  ActuatorStatus status,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: ActuatorStatusTile(status: status),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('ActuatorStatusTile', () {
    for (final observation in ActuatorObservation.values) {
      testWidgets('renders observed ${observation.label}', (tester) async {
        await _pumpActuator(
          tester,
          ActuatorStatus(
            id: 'testActuator',
            label: 'Test actuator',
            observed: observation,
          ),
        );
        expect(find.text(observation.label), findsOneWidget);
        expect(find.text('Test actuator'), findsOneWidget);
      });
    }

    testWidgets('missing telemetry stays UNKNOWN and is never shown as OFF', (
      tester,
    ) async {
      await _pumpActuator(
        tester,
        const ActuatorStatus(
          id: 'brooderBulb',
          label: 'Brooder bulb',
          observed: ActuatorObservation.unknown,
        ),
      );
      expect(find.text('UNKNOWN'), findsOneWidget);
      expect(find.text('OFF'), findsNothing);
      expect(find.text('ON'), findsNothing);
    });

    testWidgets('distinguishes requested state from observed state and says an '
        'acknowledgement is not physical verification', (tester) async {
      await _pumpActuator(
        tester,
        const ActuatorStatus(
          id: 'incubatorBulb',
          label: 'Incubator bulb',
          observed: ActuatorObservation.off,
          requested: ActuatorRequestedState.on,
          commandPhase: ActuatorCommandPhase.acknowledged,
        ),
      );
      expect(find.text('OFF'), findsOneWidget);
      expect(find.text('Requested: ON'), findsOneWidget);
      expect(
        find.text('Acknowledged — physical state not verified'),
        findsOneWidget,
      );
      expect(
        find.text('Observed state differs from the requested state.'),
        findsOneWidget,
      );
    });

    testWidgets('shows stale observed state without replacing it with a request', (
      tester,
    ) async {
      await _pumpActuator(
        tester,
        const ActuatorStatus(
          id: 'incubatorFan',
          label: 'Circulation fan',
          observed: ActuatorObservation.stale,
          requested: ActuatorRequestedState.on,
          commandPhase: ActuatorCommandPhase.pending,
        ),
      );
      expect(find.text('STALE'), findsOneWidget);
      expect(find.text('Requested: ON'), findsOneWidget);
      expect(find.text('Awaiting acknowledgement'), findsOneWidget);
      expect(find.text('ON'), findsNothing);
    });
  });

  group('Console telemetry, actuator and capability states', () {
    testWidgets('unknown, stale and fault telemetry render honestly', (
      tester,
    ) async {
      final base = testSnapshot();
      final snapshot = testSnapshot(
        incubator: base.incubator.copyWith(
          temperature: const ChamberReading.unknown(),
          humidity: const ChamberReading.stale(52.0),
        ),
        brooder: base.brooder.copyWith(
          humidity: const ChamberReading.fault(),
          bulb: base.brooder.bulb.copyWith(
            observed: ActuatorObservation.unknown,
          ),
        ),
      );
      final controller = testController(snapshot: snapshot);
      addTearDown(controller.dispose);
      await pumpConsole(tester, controller);

      final incubatorTemp = find.byKey(
        const ValueKey('reading-incubator-temperature'),
      );
      expect(
        find.descendant(of: incubatorTemp, matching: find.text('—')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: incubatorTemp, matching: find.text('UNKNOWN')),
        findsOneWidget,
      );

      final incubatorHumidity = find.byKey(
        const ValueKey('reading-incubator-humidity'),
      );
      expect(
        find.descendant(of: incubatorHumidity, matching: find.text('52 %')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: incubatorHumidity, matching: find.text('STALE')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: incubatorHumidity,
          matching: find.text('Last reported value — not current'),
        ),
        findsOneWidget,
      );

      final brooderHumidity = find.byKey(
        const ValueKey('reading-brooder-humidity'),
      );
      expect(
        find.descendant(of: brooderHumidity, matching: find.text('—')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: brooderHumidity, matching: find.text('FAULT')),
        findsOneWidget,
      );

      final brooderBulb = find.byKey(const ValueKey('actuator-brooderBulb'));
      expect(
        find.descendant(of: brooderBulb, matching: find.text('UNKNOWN')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: brooderBulb, matching: find.text('OFF')),
        findsNothing,
      );
    });

    testWidgets('command acknowledgement updates only requested state, not '
        'observed state', (tester) async {
      final port = TestChamberControlPort();
      final base = testSnapshot(
        capabilities: const ChamberHardwareCapabilities(
          exhaustFan: true,
          brooderFan: false,
          brooderHumidifier: true,
          brooderTargetConfiguration: true,
          manualOverrideActuators: {'incubatorBulb'},
        ),
        incubator: testSnapshot().incubator.copyWith(
          bulb: testSnapshot().incubator.bulb.copyWith(
            observed: ActuatorObservation.off,
          ),
        ),
      );
      final controller = testController(snapshot: base, port: port);
      addTearDown(controller.dispose);
      await pumpConsole(tester, controller);

      await tapVisible(
        tester,
        find.byKey(const ValueKey('enable-manual-incubatorBulb')),
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('manual-on-incubatorBulb')),
      );
      await tester.pumpAndSettle();

      expect(port.calls, [
        'setManualOverride:incubatorBulb:true',
        'requestActuatorState:incubatorBulb:true',
      ]);
      final bulb = controller.snapshot.incubator.bulb;
      expect(bulb.observed, ActuatorObservation.off);
      expect(bulb.requested, ActuatorRequestedState.on);
      expect(bulb.commandPhase, ActuatorCommandPhase.acknowledged);

      final tile = find.byKey(const ValueKey('actuator-incubatorBulb'));
      expect(
        find.descendant(of: tile, matching: find.text('OFF')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text('Requested: ON')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tile,
          matching: find.text('Acknowledged — physical state not verified'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text('ON')),
        findsNothing,
      );
    });

    testWidgets('optional hardware rows appear only when confirmed', (
      tester,
    ) async {
      final base = testSnapshot();
      final controller = testController(
        snapshot: testSnapshot(
          capabilities: const ChamberHardwareCapabilities(
            exhaustFan: false,
            brooderFan: false,
            brooderHumidifier: false,
            brooderTargetConfiguration: false,
          ),
        ),
      );
      addTearDown(controller.dispose);
      await pumpConsole(tester, controller);

      expect(
        find.byKey(const ValueKey('actuator-exhaustFan')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('actuator-brooderFan')), findsNothing);
      expect(
        find.byKey(const ValueKey('actuator-brooderHumidifier')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('actuator-incubatorBulb')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('actuator-brooderBulb')), findsOneWidget);

      controller.applySnapshot(
        testSnapshot(
          capabilities: base.capabilities.copyWith(
            exhaustFan: true,
            brooderFan: true,
            brooderHumidifier: true,
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('actuator-exhaustFan')), findsOneWidget);
      expect(find.byKey(const ValueKey('actuator-brooderFan')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('actuator-brooderHumidifier')),
        findsOneWidget,
      );
    });

    testWidgets('manual command failure is shown and leaves observed state '
        'unchanged', (tester) async {
      final port = TestChamberControlPort()
        ..actuatorCommandResult = const ChamberCommandResult.failed(
          'Firmware rejected the relay command.',
        );
      final base = testSnapshot(
        capabilities: const ChamberHardwareCapabilities(
          exhaustFan: true,
          brooderFan: false,
          brooderHumidifier: true,
          brooderTargetConfiguration: true,
          manualOverrideActuators: {'incubatorBulb'},
        ),
      );
      final snapshot = testSnapshot(
        capabilities: base.capabilities,
        incubator: base.incubator.copyWith(
          bulb: base.incubator.bulb.copyWith(
            observed: ActuatorObservation.off,
            manualOverrideActive: true,
          ),
        ),
      );
      final controller = testController(snapshot: snapshot, port: port);
      addTearDown(controller.dispose);
      await pumpConsole(tester, controller);

      await tapVisible(
        tester,
        find.byKey(const ValueKey('manual-on-incubatorBulb')),
      );
      await tester.pumpAndSettle();

      final bulb = controller.snapshot.incubator.bulb;
      expect(bulb.observed, ActuatorObservation.off);
      expect(bulb.requested, ActuatorRequestedState.on);
      expect(bulb.commandPhase, ActuatorCommandPhase.failed);
      expect(find.text('Manual command failed'), findsOneWidget);
      expect(find.text('Firmware rejected the relay command.'), findsWidgets);
      final tile = find.byKey(const ValueKey('actuator-incubatorBulb'));
      expect(
        find.descendant(of: tile, matching: find.text('OFF')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text('Command failed')),
        findsOneWidget,
      );
    });
  });
}
