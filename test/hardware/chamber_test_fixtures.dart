import 'dart:async';

import 'package:egg_incubator_app/controllers/chamber_console_controller.dart';
import 'package:egg_incubator_app/models/chamber_console_models.dart';
import 'package:egg_incubator_app/services/chamber_control_port.dart';
import 'package:egg_incubator_app/screens/hardware/chamber_console_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

HardwareConsoleSnapshot testSnapshot({
  ConsoleConnectionState connection = ConsoleConnectionState.preview,
  bool previewData = true,
  String? connectionMessage,
  IncubatorChamberState? incubator,
  BrooderChamberState? brooder,
  ChamberHardwareCapabilities? capabilities,
  List<ChamberFault>? faults,
}) {
  final base = HardwareConsoleSnapshot.preview();
  return base.copyWith(
    connection: connection,
    previewData: previewData,
    connectionMessage:
        connectionMessage ??
        (connection == ConsoleConnectionState.preview
            ? base.connectionMessage
            : null),
    incubator: incubator ?? base.incubator,
    brooder: brooder ?? base.brooder,
    capabilities: capabilities ?? base.capabilities,
    faults: faults,
  );
}

/// Controllable port for tests. `calls` records intents only; nothing touches
/// hardware. Completers allow the STARTING/STOPPING states to be observed.
class TestChamberControlPort implements ChamberControlPort {
  final List<String> calls = <String>[];

  Completer<ChamberCommandResult>? startCompleter;
  Completer<ChamberCommandResult>? stopCompleter;
  Completer<ChamberCommandResult>? targetCompleter;
  Completer<ChamberCommandResult>? manualOverrideCompleter;
  Completer<ChamberCommandResult>? actuatorCommandCompleter;

  ChamberCommandResult startResult = const ChamberCommandResult.acknowledged(
    brooderDay: 1,
  );
  ChamberCommandResult stopResult =
      const ChamberCommandResult.acknowledged();
  ChamberCommandResult targetResult =
      const ChamberCommandResult.acknowledged();
  ChamberCommandResult manualOverrideResult =
      const ChamberCommandResult.acknowledged();
  ChamberCommandResult actuatorCommandResult =
      const ChamberCommandResult.acknowledged();

  @override
  Future<ChamberCommandResult> startBrooder() {
    calls.add('startBrooder');
    final completer = startCompleter;
    if (completer != null) return completer.future;
    return Future.value(startResult);
  }

  @override
  Future<ChamberCommandResult> stopBrooder() {
    calls.add('stopBrooder');
    final completer = stopCompleter;
    if (completer != null) return completer.future;
    return Future.value(stopResult);
  }

  @override
  Future<ChamberCommandResult> setBrooderTargetTemperature(double celsius) {
    calls.add('setBrooderTargetTemperature:$celsius');
    final completer = targetCompleter;
    if (completer != null) return completer.future;
    return Future.value(targetResult);
  }

  @override
  Future<ChamberCommandResult> setManualOverride(
    String actuatorId,
    bool enabled,
  ) {
    calls.add('setManualOverride:$actuatorId:$enabled');
    final completer = manualOverrideCompleter;
    if (completer != null) return completer.future;
    return Future.value(manualOverrideResult);
  }

  @override
  Future<ChamberCommandResult> requestActuatorState(
    String actuatorId,
    bool on,
  ) {
    calls.add('requestActuatorState:$actuatorId:$on');
    final completer = actuatorCommandCompleter;
    if (completer != null) return completer.future;
    return Future.value(actuatorCommandResult);
  }
}

ChamberConsoleController testController({
  HardwareConsoleSnapshot? snapshot,
  TestChamberControlPort? port,
}) {
  return ChamberConsoleController(
    snapshot: snapshot ?? testSnapshot(),
    port: port ?? TestChamberControlPort(),
  );
}

Future<void> pumpConsole(
  WidgetTester tester,
  ChamberConsoleController controller, {
  Size size = const Size(450, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: ChamberConsolePage(controller: controller)),
  );
  await tester.pump();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}
