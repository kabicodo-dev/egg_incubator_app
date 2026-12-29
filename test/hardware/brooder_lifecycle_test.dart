import 'dart:async';

import 'package:egg_incubator_app/controllers/chamber_console_controller.dart';
import 'package:egg_incubator_app/models/chamber_console_models.dart';
import 'package:egg_incubator_app/services/chamber_control_port.dart';
import 'package:egg_incubator_app/widgets/hardware/brooder_lifecycle_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chamber_test_fixtures.dart';

class _LifecycleHarness extends StatelessWidget {
  const _LifecycleHarness({required this.controller});

  final ChamberConsoleController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final brooder = controller.snapshot.brooder;
        return Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BrooderLifecycleStatus(
                  lifecycle: brooder.lifecycle,
                  day: brooder.day,
                ),
                const SizedBox(height: 12),
                BrooderLifecycleControls(controller: controller),
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<void> _pumpHarness(
  WidgetTester tester,
  ChamberConsoleController controller,
) async {
  tester.view.physicalSize = const Size(500, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: _LifecycleHarness(controller: controller)),
  );
  await tester.pump();
}

bool _startEnabled(WidgetTester tester) {
  final button = tester.widget<FilledButton>(
    find.byKey(const ValueKey('start-brooding-button')),
  );
  return button.onPressed != null;
}

bool _stopEnabled(WidgetTester tester) {
  final button = tester.widget<OutlinedButton>(
    find.byKey(const ValueKey('stop-brooder-button')),
  );
  return button.onPressed != null;
}

void main() {
  testWidgets('every brooder lifecycle state renders its label, meaning and '
      'enabled actions without auto-starting', (tester) async {
    for (final state in BrooderLifecycleState.values) {
      final port = TestChamberControlPort();
      final controller = testController(
        snapshot: testSnapshot(
          brooder: HardwareConsoleSnapshot.preview().brooder.copyWith(
            lifecycle: state,
            day: state == BrooderLifecycleState.brooding ? 3 : null,
          ),
        ),
        port: port,
      );
      addTearDown(controller.dispose);

      await _pumpHarness(tester, controller);

      expect(
        tester.widget<Text>(
          find.byKey(const ValueKey('brooder-lifecycle-label')),
        ).data,
        state.label,
        reason: 'label for $state',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('brooder-lifecycle-description')),
            )
            .data,
        state.description,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('brooder-day-label')))
            .data,
        state == BrooderLifecycleState.brooding
            ? 'Brooder day: Day 3'
            : 'Brooder day: —',
      );
      expect(
        _startEnabled(tester),
        state.canRequestStart,
        reason: 'start availability for $state',
      );
      expect(
        _stopEnabled(tester),
        state.canRequestStop,
        reason: 'stop availability for $state',
      );
      // Merely rendering any lifecycle state never sends a command.
      expect(port.calls, isEmpty, reason: 'no auto command for $state');
    }
  });

  testWidgets('start requires explicit physical-transfer confirmation and '
      'never sends before the checkbox is ticked', (tester) async {
    final port = TestChamberControlPort();
    final controller = testController(port: port);
    addTearDown(controller.dispose);
    await _pumpHarness(tester, controller);

    await tester.tap(find.byKey(const ValueKey('start-brooding-button')));
    await tester.pumpAndSettle();

    expect(find.text('Confirm physical transfer'), findsOneWidget);
    expect(
      find.textContaining('does not start automatically'),
      findsOneWidget,
    );
    final confirmButton = find.byKey(
      const ValueKey('confirm-start-brooder-button'),
    );
    expect(tester.widget<FilledButton>(confirmButton).onPressed, isNull);
    expect(port.calls, isEmpty);

    await tester.tap(find.byKey(const ValueKey('confirm-physical-transfer')));
    await tester.pump();
    expect(tester.widget<FilledButton>(confirmButton).onPressed, isNotNull);

    await tester.tap(confirmButton);
    await tester.pumpAndSettle();

    expect(port.calls, ['startBrooder']);
    expect(controller.snapshot.brooder.lifecycle, BrooderLifecycleState.brooding);
    expect(controller.snapshot.brooder.day, 1);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('brooder-lifecycle-label')))
          .data,
      'BROODING',
    );
  });

  testWidgets('cancelling the transfer confirmation leaves the brooder IDLE', (
    tester,
  ) async {
    final port = TestChamberControlPort();
    final controller = testController(port: port);
    addTearDown(controller.dispose);
    await _pumpHarness(tester, controller);

    await tester.tap(find.byKey(const ValueKey('start-brooding-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(port.calls, isEmpty);
    expect(controller.snapshot.brooder.lifecycle, BrooderLifecycleState.idle);
  });

  testWidgets('start shows STARTING while pending then BROODING on ACK', (
    tester,
  ) async {
    final port = TestChamberControlPort()
      ..startCompleter = Completer<ChamberCommandResult>();
    final controller = testController(port: port);
    addTearDown(controller.dispose);
    await _pumpHarness(tester, controller);

    await tester.tap(find.byKey(const ValueKey('start-brooding-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-physical-transfer')));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('confirm-start-brooder-button')),
    );
    await tester.pump();

    expect(controller.snapshot.brooder.lifecycle, BrooderLifecycleState.starting);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('brooder-lifecycle-label')))
          .data,
      'STARTING',
    );
    expect(find.text('Waiting for start acknowledgement…'), findsOneWidget);
    expect(_startEnabled(tester), isFalse);
    expect(_stopEnabled(tester), isFalse);

    port.startCompleter!.complete(
      const ChamberCommandResult.acknowledged(brooderDay: 1),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('brooder-lifecycle-label')))
          .data,
      'BROODING',
    );
  });

  testWidgets('start command failure moves the brooder to FAULT and shows an '
      'error notice', (tester) async {
    final port = TestChamberControlPort()
      ..startResult = const ChamberCommandResult.failed(
        'Brooder relay did not acknowledge the start.',
      );
    final controller = testController(port: port);
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('start-brooding-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-physical-transfer')));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('confirm-start-brooder-button')),
    );
    await tester.pumpAndSettle();

    expect(controller.snapshot.brooder.lifecycle, BrooderLifecycleState.fault);
    expect(find.text('Brooder start failed'), findsOneWidget);
    expect(
      find.text('Brooder relay did not acknowledge the start.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('brooder-lifecycle-label')))
          .data,
      'FAULT',
    );
  });

  testWidgets('stop shows STOPPING while pending then STOPPED on ACK', (
    tester,
  ) async {
    final port = TestChamberControlPort()
      ..stopCompleter = Completer<ChamberCommandResult>();
    final controller = testController(
      snapshot: testSnapshot(
        brooder: HardwareConsoleSnapshot.preview().brooder.copyWith(
          lifecycle: BrooderLifecycleState.brooding,
          day: 2,
        ),
      ),
      port: port,
    );
    addTearDown(controller.dispose);
    await _pumpHarness(tester, controller);

    expect(_startEnabled(tester), isFalse);
    expect(_stopEnabled(tester), isTrue);

    await tester.tap(find.byKey(const ValueKey('stop-brooder-button')));
    await tester.pump();

    expect(controller.snapshot.brooder.lifecycle, BrooderLifecycleState.stopping);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('brooder-lifecycle-label')))
          .data,
      'STOPPING',
    );
    expect(find.text('Waiting for stop acknowledgement…'), findsOneWidget);
    expect(_startEnabled(tester), isFalse);
    expect(_stopEnabled(tester), isFalse);

    port.stopCompleter!.complete(const ChamberCommandResult.acknowledged());
    await tester.pumpAndSettle();

    expect(controller.snapshot.brooder.lifecycle, BrooderLifecycleState.stopped);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('brooder-lifecycle-label')))
          .data,
      'STOPPED',
    );
    expect(_startEnabled(tester), isTrue);
    expect(_stopEnabled(tester), isFalse);
  });

  testWidgets('stop command failure moves the brooder to FAULT and shows an '
      'error notice', (tester) async {
    final port = TestChamberControlPort()
      ..stopResult = const ChamberCommandResult.failed(
        'Stop request timed out.',
      );
    final controller = testController(
      snapshot: testSnapshot(
        brooder: HardwareConsoleSnapshot.preview().brooder.copyWith(
          lifecycle: BrooderLifecycleState.brooding,
          day: 4,
        ),
      ),
      port: port,
    );
    addTearDown(controller.dispose);
    await pumpConsole(tester, controller);

    await tapVisible(tester, find.byKey(const ValueKey('stop-brooder-button')));
    await tester.pumpAndSettle();

    expect(controller.snapshot.brooder.lifecycle, BrooderLifecycleState.fault);
    expect(find.text('Brooder stop failed'), findsOneWidget);
    expect(find.text('Stop request timed out.'), findsOneWidget);
  });

  testWidgets('controller rejects start without physical-transfer confirmation', (
    tester,
  ) async {
    final port = TestChamberControlPort();
    final controller = testController(port: port);
    addTearDown(controller.dispose);

    final started = await controller.startBrooder(transferConfirmed: false);

    expect(started, isFalse);
    expect(port.calls, isEmpty);
    expect(controller.snapshot.brooder.lifecycle, BrooderLifecycleState.idle);
    expect(controller.notice?.title, 'Physical transfer not confirmed');
  });
}
