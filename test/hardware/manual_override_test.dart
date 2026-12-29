import 'package:egg_incubator_app/models/chamber_console_models.dart';
import 'package:egg_incubator_app/services/chamber_control_port.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chamber_test_fixtures.dart';

HardwareConsoleSnapshot _manualSnapshot({
  bool active = false,
  IncubatorChamberState? incubator,
  List<ChamberFault>? faults,
  ConsoleConnectionState connection = ConsoleConnectionState.preview,
}) {
  final base = testSnapshot(connection: connection);
  return testSnapshot(
    connection: connection,
    capabilities: const ChamberHardwareCapabilities(
      exhaustFan: true,
      brooderFan: false,
      brooderHumidifier: true,
      brooderTargetConfiguration: true,
      manualOverrideActuators: {'incubatorBulb'},
    ),
    incubator:
        incubator ??
        base.incubator.copyWith(
          bulb: base.incubator.bulb.copyWith(
            observed: ActuatorObservation.off,
            manualOverrideActive: active,
          ),
        ),
    faults: faults,
  );
}

void main() {
  testWidgets('manual controls are absent when the approved contract does not '
      'support them', (tester) async {
    final controller = testController();
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(
      find.byKey(const ValueKey('manual-override-incubatorBulb')),
      findsNothing,
    );
    expect(find.text('Enable manual override'), findsNothing);
    expect(
      find.textContaining(
        'Manual override is unavailable until the approved firmware contract',
      ),
      findsWidgets,
    );
  });

  testWidgets('manual override requires explicit enable, shows override mode '
      'and returns to automatic', (tester) async {
    final port = TestChamberControlPort();
    final controller = testController(snapshot: _manualSnapshot(), port: port);
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    Text modeLabel() => tester.widget<Text>(
      find.byKey(const ValueKey('incubator-mode-label')),
    );
    expect(modeLabel().data, 'AUTOMATIC');
    expect(find.byKey(const ValueKey('manual-on-incubatorBulb')), findsNothing);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('enable-manual-incubatorBulb')),
    );
    await tester.pumpAndSettle();

    expect(port.calls, ['setManualOverride:incubatorBulb:true']);
    expect(controller.snapshot.incubator.bulb.manualOverrideActive, isTrue);
    expect(modeLabel().data, 'MANUAL OVERRIDE ACTIVE');
    expect(
      find.byKey(const ValueKey('manual-on-incubatorBulb')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('return-auto-incubatorBulb')),
      findsOneWidget,
    );
    expect(find.text('Manual override enabled'), findsOneWidget);
    expect(
      find.textContaining('Automatic control is overridden'),
      findsWidgets,
    );

    await tapVisible(
      tester,
      find.byKey(const ValueKey('manual-on-incubatorBulb')),
    );
    await tester.pumpAndSettle();

    expect(port.calls, [
      'setManualOverride:incubatorBulb:true',
      'requestActuatorState:incubatorBulb:true',
    ]);
    expect(controller.snapshot.incubator.bulb.observed, ActuatorObservation.off);
    expect(
      controller.snapshot.incubator.bulb.requested,
      ActuatorRequestedState.on,
    );

    await tapVisible(
      tester,
      find.byKey(const ValueKey('return-auto-incubatorBulb')),
    );
    await tester.pumpAndSettle();

    expect(port.calls, [
      'setManualOverride:incubatorBulb:true',
      'requestActuatorState:incubatorBulb:true',
      'setManualOverride:incubatorBulb:false',
    ]);
    final bulb = controller.snapshot.incubator.bulb;
    expect(bulb.manualOverrideActive, isFalse);
    expect(bulb.requested, ActuatorRequestedState.automatic);
    expect(bulb.commandPhase, ActuatorCommandPhase.none);
    expect(modeLabel().data, 'AUTOMATIC');
    expect(find.byKey(const ValueKey('manual-on-incubatorBulb')), findsNothing);
    expect(find.text('Returned to automatic'), findsOneWidget);
  });

  testWidgets('sensor fault protection disables manual enable and manual '
      'changes but still allows return to automatic', (tester) async {
    final base = testSnapshot();
    final port = TestChamberControlPort();
    final controller = testController(
      snapshot: _manualSnapshot(
        incubator: base.incubator.copyWith(
          temperature: const ChamberReading.fault(),
          bulb: base.incubator.bulb.copyWith(
            observed: ActuatorObservation.off,
          ),
        ),
      ),
      port: port,
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    final enableButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('enable-manual-incubatorBulb')),
    );
    expect(enableButton.onPressed, isNull);
    expect(
      find.textContaining('sensor fault protection is active'),
      findsOneWidget,
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('enable-manual-incubatorBulb')),
    );
    expect(port.calls, isEmpty);
  });

  testWidgets('an already active override cannot change state during a sensor '
      'fault but can return to automatic', (tester) async {
    final base = testSnapshot();
    final port = TestChamberControlPort();
    final snapshot = _manualSnapshot(
      incubator: base.incubator.copyWith(
        temperature: const ChamberReading.fault(),
        bulb: base.incubator.bulb.copyWith(
          observed: ActuatorObservation.off,
          manualOverrideActive: true,
        ),
      ),
    );
    final controller = testController(snapshot: snapshot, port: port);
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    final manualOn = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('manual-on-incubatorBulb')),
    );
    expect(manualOn.onPressed, isNull);
    final returnButton = tester.widget<FilledButton>(
      find.byKey(const ValueKey('return-auto-incubatorBulb')),
    );
    expect(returnButton.onPressed, isNotNull);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('return-auto-incubatorBulb')),
    );
    await tester.pumpAndSettle();
    expect(port.calls, ['setManualOverride:incubatorBulb:false']);
    expect(controller.snapshot.incubator.bulb.manualOverrideActive, isFalse);
  });

  testWidgets('blocking safety interlock disables manual override enable', (
    tester,
  ) async {
    final controller = testController(
      snapshot: _manualSnapshot(
        faults: const [
          ChamberFault(
            id: 'inc-overheat',
            chamber: ChamberId.incubator,
            title: 'Overtemperature interlock',
            message: 'Heater output is locked off until temperature recovers.',
            blocksManualOverride: true,
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(find.text('INCUBATOR · Overtemperature interlock'), findsOneWidget);
    final enableButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('enable-manual-incubatorBulb')),
    );
    expect(enableButton.onPressed, isNull);
    expect(find.textContaining('Blocked by safety interlock'), findsOneWidget);
  });

  testWidgets('manual override enable failure keeps manual mode off and shows '
      'the failure', (tester) async {
    final port = TestChamberControlPort()
      ..manualOverrideResult = const ChamberCommandResult.failed(
        'Firmware rejected manual mode.',
      );
    final controller = testController(snapshot: _manualSnapshot(), port: port);
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('enable-manual-incubatorBulb')),
    );
    await tester.pumpAndSettle();

    expect(port.calls, ['setManualOverride:incubatorBulb:true']);
    expect(controller.snapshot.incubator.bulb.manualOverrideActive, isFalse);
    expect(find.text('Manual override failed'), findsOneWidget);
    expect(find.text('Firmware rejected manual mode.'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('incubator-mode-label'))).data,
      'AUTOMATIC',
    );
  });

  testWidgets('manual controls are disabled while disconnected', (tester) async {
    final controller = testController(
      snapshot: _manualSnapshot(connection: ConsoleConnectionState.disconnected),
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    final enableButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('enable-manual-incubatorBulb')),
    );
    expect(enableButton.onPressed, isNull);
    expect(
      find.textContaining('unavailable while device state is not connected'),
      findsOneWidget,
    );
  });
}
