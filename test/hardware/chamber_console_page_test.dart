import 'package:egg_incubator_app/models/chamber_console_models.dart';
import 'package:egg_incubator_app/screens/hardware/chamber_console_page.dart';
import 'package:egg_incubator_app/screens/profile/account_settings_screen.dart';
import 'package:egg_incubator_app/services/chamber_control_port.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chamber_test_fixtures.dart';

void main() {
  testWidgets('preview console shows independent Incubator Control and '
      'Brooder Control sections with clear preview labelling', (tester) async {
    final controller = testController();
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(find.text('Hardware Console'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('connection-banner-title')))
          .data,
      'Preview data',
    );
    expect(
      find.textContaining('not connected to hardware'),
      findsWidgets,
    );

    expect(find.byKey(const ValueKey('incubator-control-section')), findsOneWidget);
    expect(find.byKey(const ValueKey('brooder-control-section')), findsOneWidget);
    expect(find.text('Incubator Control'), findsOneWidget);
    expect(find.text('Brooder Control'), findsOneWidget);

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('incubation-lifecycle-label')))
          .data,
      'INCUBATING',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('brooder-lifecycle-label')))
          .data,
      'IDLE',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('brooder-day-label')))
          .data,
      'Brooder day: —',
    );

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('target-incubator-temperature')))
          .data,
      '37.5 °C',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('target-incubator-humidity')))
          .data,
      '45–55 %',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('target-brooder-temperature')))
          .data,
      '32.0 °C',
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reading-incubator-temperature')),
        matching: find.text('37.5 °C'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reading-incubator-humidity')),
        matching: find.text('52 %'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reading-brooder-temperature')),
        matching: find.text('32.0 °C'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reading-brooder-humidity')),
        matching: find.text('50 %'),
      ),
      findsOneWidget,
    );

    expect(find.byKey(const ValueKey('actuator-incubatorBulb')), findsOneWidget);
    expect(find.byKey(const ValueKey('actuator-incubatorFan')), findsOneWidget);
    expect(find.byKey(const ValueKey('actuator-exhaustFan')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('actuator-incubatorHumidifier')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('actuator-eggTurningServo')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('actuator-brooderBulb')), findsOneWidget);
    expect(find.byKey(const ValueKey('actuator-brooderFan')), findsNothing);
    expect(
      find.byKey(const ValueKey('actuator-brooderHumidifier')),
      findsOneWidget,
    );

    expect(
      tester.widget<Text>(find.byKey(const ValueKey('incubator-mode-label'))).data,
      'AUTOMATIC',
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('brooder-mode-label'))).data,
      'AUTOMATIC',
    );
  });

  testWidgets('loading state replaces chamber sections with a loading card', (
    tester,
  ) async {
    final controller = testController(
      snapshot: testSnapshot(
        connection: ConsoleConnectionState.loading,
        previewData: false,
      ),
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('connection-banner-title')))
          .data,
      'Loading device state',
    );
    expect(find.byKey(const ValueKey('chamber-console-loading')), findsOneWidget);
    expect(find.text('Loading chamber state…'), findsOneWidget);
    expect(find.byKey(const ValueKey('incubator-control-section')), findsNothing);
    expect(find.byKey(const ValueKey('brooder-control-section')), findsNothing);
  });

  testWidgets('disconnected state disables lifecycle and target controls', (
    tester,
  ) async {
    final controller = testController(
      snapshot: testSnapshot(
        connection: ConsoleConnectionState.disconnected,
        previewData: false,
      ),
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('connection-banner-title')))
          .data,
      'Disconnected',
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('start-brooding-button')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('stop-brooder-button')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('edit-brooder-target-button')),
          )
          .onPressed,
      isNull,
    );
    expect(find.textContaining('Controls are disabled'), findsWidgets);
  });

  testWidgets('stale connection state is called out and disables commands', (
    tester,
  ) async {
    final controller = testController(
      snapshot: testSnapshot(
        connection: ConsoleConnectionState.stale,
        previewData: false,
      ),
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('connection-banner-title')))
          .data,
      'Stale data',
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('start-brooding-button')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('edit-brooder-target-button')),
          )
          .onPressed,
      isNull,
    );
    expect(find.textContaining('Data is stale'), findsWidgets);
  });

  testWidgets('connection fault state is called out and disables commands', (
    tester,
  ) async {
    final controller = testController(
      snapshot: testSnapshot(
        connection: ConsoleConnectionState.fault,
        previewData: false,
        connectionMessage: 'Telemetry link failed.',
      ),
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('connection-banner-title')))
          .data,
      'Connection fault',
    );
    expect(find.text('Telemetry link failed.'), findsWidgets);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('start-brooding-button')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('edit-brooder-target-button')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('faults are shown as persistent chamber notices', (tester) async {
    final controller = testController(
      snapshot: testSnapshot(
        faults: const [
          ChamberFault(
            id: 'inc-sensor',
            chamber: ChamberId.incubator,
            title: 'Temperature sensor fault',
            message: 'Incubator temperature and humidity readings are invalid.',
          ),
          ChamberFault(
            id: 'brooder-warn',
            chamber: ChamberId.brooder,
            title: 'Brooder sensor warning',
            message: 'Brooder sensor has not reported recently.',
            severity: ChamberFaultSeverity.warning,
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(find.byKey(const ValueKey('fault-inc-sensor')), findsOneWidget);
    expect(
      find.text('INCUBATOR · Temperature sensor fault'),
      findsOneWidget,
    );
    expect(
      find.text('Incubator temperature and humidity readings are invalid.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('fault-brooder-warn')), findsOneWidget);
    expect(find.text('BROODER · Brooder sensor warning'), findsOneWidget);
  });

  testWidgets('brooder target can be edited and updates only after ACK', (
    tester,
  ) async {
    final port = TestChamberControlPort();
    final controller = testController(port: port);
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('edit-brooder-target-button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Brooder target temperature'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('brooder-target-field')),
      '33.5',
    );
    await tester.tap(find.byKey(const ValueKey('save-brooder-target-button')));
    await tester.pumpAndSettle();

    expect(port.calls, ['setBrooderTargetTemperature:33.5']);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('target-brooder-temperature')))
          .data,
      '33.5 °C',
    );
    expect(find.text('Brooder target updated'), findsOneWidget);
    expect(
      find.textContaining('This is a target, not a measured reading'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reading-brooder-temperature')),
        matching: find.text('32.0 °C'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('brooder target command failure keeps the old target and shows '
      'the failure', (tester) async {
    final port = TestChamberControlPort()
      ..targetResult = const ChamberCommandResult.failed(
        'Device did not acknowledge the target.',
      );
    final controller = testController(port: port);
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('edit-brooder-target-button')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('brooder-target-field')),
      '35',
    );
    await tester.tap(find.byKey(const ValueKey('save-brooder-target-button')));
    await tester.pumpAndSettle();

    expect(port.calls, ['setBrooderTargetTemperature:35.0']);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('target-brooder-temperature')))
          .data,
      '32.0 °C',
    );
    expect(find.text('Brooder target update failed'), findsOneWidget);
    expect(
      find.text('Device did not acknowledge the target.'),
      findsOneWidget,
    );
  });

  testWidgets('target edit is disabled when the capability is not confirmed', (
    tester,
  ) async {
    final controller = testController(
      snapshot: testSnapshot(
        capabilities: const ChamberHardwareCapabilities(
          exhaustFan: true,
          brooderFan: false,
          brooderHumidifier: true,
          brooderTargetConfiguration: false,
        ),
      ),
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('edit-brooder-target-button')),
          )
          .onPressed,
      isNull,
    );
    expect(
      find.text(
        'Target editing is not enabled by the approved firmware contract.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('narrow 320px screen at 2x text scale renders without overflow '
      'and confirmation dialog remains usable', (tester) async {
    final controller = testController();
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    final errors = <String>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString());
    };
    try {
      await tester.pumpWidget(
        MaterialApp(home: ChamberConsolePage(controller: controller)),
      );
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const ValueKey('start-brooding-button')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('start-brooding-button')));
      await tester.pumpAndSettle();
      expect(find.text('Confirm physical transfer'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    } finally {
      FlutterError.onError = previous;
    }

    expect(errors, isEmpty);
  });

  testWidgets('Account Hardware diagnostics opens the new chamber console', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(450, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: AccountSettingsScreen()),
    );
    await tester.pump();

    await tester.tap(find.text('Hardware diagnostics'));
    await tester.pumpAndSettle();

    expect(find.byType(ChamberConsolePage), findsOneWidget);
    expect(find.text('Incubator Control'), findsOneWidget);
    expect(find.text('Brooder Control'), findsOneWidget);
    expect(find.text('Hardware simulator (legacy preview)'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
