import 'package:egg_incubator_app/models/incubation_settings.dart';
import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/screens/incubation/incubation_settings_screen.dart';
import 'package:egg_incubator_app/services/incubation_settings_port.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/scoped_owner_fixture.dart';

const _saved = IncubationSettings(
  targetTemperature: 37.5,
  targetHumidity: 55,
  incubationDays: 21,
  turningIntervalHours: 4,
  lockdownDay: 18,
);

const _chicken = SpeciesData(
  name: 'Chicken',
  emoji: 'x',
  incubationDays: 21,
  temperature: '37.5\u00B0C',
  targetHumidity: 55,
  description: '',
  lockdownStartLabel: chickenLockdownStartLabel,
  lockdownTemperature: chickenLockdownTemperature,
  lockdownHumidity: chickenLockdownHumidity,
);

class _FakePort implements IncubationSettingsPort {
  _FakePort({this.stored});

  IncubationSettings? stored;
  Object? readError;
  Object? saveError;
  bool applySaves = true;
  int saves = 0;
  Object? lastSessionId;
  IncubationSettings? lastSaved;
  String? lastReason;

  @override
  Future<IncubationSettings?> getBatchSettings(Object sessionId) async {
    lastSessionId = sessionId;
    if (readError != null) throw readError!;
    return stored;
  }

  @override
  Future<void> saveBatchSettings({
    required Object sessionId,
    required IncubationSettings settings,
    required String reason,
  }) async {
    saves++;
    lastSessionId = sessionId;
    lastReason = reason;
    if (saveError != null) throw saveError!;
    lastSaved = settings;
    if (applySaves) stored = settings;
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 390,
  double scale = 1,
  double height = 2200,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

Widget _screen(
  _FakePort port, {
  IncubationSettings? initial = _saved,
  Object sessionId = fixtureDemoSessionId,
  SpeciesData species = _chicken,
  String? readOnlyReason,
}) => IncubationSettingsScreen(
  sessionId: sessionId,
  species: species,
  batchLabel: 'Batch #$sessionId',
  initialSettings: initial,
  readOnlyReason: readOnlyReason,
  service: port,
);

IncubationSettings _edited({double temperature = 37.6}) =>
    _saved.copyWith(targetTemperature: temperature);

Future<void> _enterReason(
  WidgetTester tester, [
  String reason = 'Adjust the saved targets for this batch',
]) async {
  await tester.enterText(
    find.byKey(IncubationSettingsScreen.reasonField),
    reason,
  );
  await tester.pump();
}

Future<void> _confirmSave(WidgetTester tester) async {
  await tester.tap(find.byKey(IncubationSettingsScreen.saveButton));
  await tester.pumpAndSettle();
  expect(find.text('Save target settings?'), findsOneWidget);
  await tester.tap(find.widgetWithText(FilledButton, 'Save targets'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'TEST session 13 owner saves exactly the five targets and keeps a notice',
    (tester) async {
      // Verified TEST assignment: admin@gmail.com owns session 13. The app only
      // receives the selected batch identity; no email or id is hardcoded.
      final port = _FakePort(stored: _saved);
      await _pump(tester, _screen(port));

      expect(find.text('Batch #13'), findsOneWidget);
      expect(find.text('37.5'), findsOneWidget);
      expect(find.text('No changes to save.'), findsOneWidget);
      expect(
        tester
            .widget<ElevatedButton>(
              find.byKey(IncubationSettingsScreen.saveButton),
            )
            .onPressed,
        isNull,
      );

      await tester.enterText(
        find.byKey(IncubationSettingsScreen.temperatureField),
        '37.6',
      );
      await tester.pump();
      await _enterReason(tester);
      await _confirmSave(tester);

      expect(port.saves, 1);
      expect(port.lastSessionId, fixtureDemoSessionId);
      expect(port.lastReason, 'Adjust the saved targets for this batch');
      expect(port.lastSaved!.sameValues(_edited()), isTrue);
      expect(find.text('Target settings saved'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      // The success card is persistent, not a timed snackbar.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Target settings saved'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets('cancel keeps the old targets and sends nothing', (tester) async {
    final port = _FakePort(stored: _saved);
    await _pump(tester, _screen(port));
    await tester.enterText(
      find.byKey(IncubationSettingsScreen.humidityField),
      '60',
    );
    await tester.pump();
    await _enterReason(tester);
    await tester.tap(find.byKey(IncubationSettingsScreen.saveButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Humidity: 55%'), findsOneWidget);
    expect(find.textContaining('Humidity: 60%'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(port.saves, 0);
    expect(find.text('Target settings saved'), findsNothing);
  });

  testWidgets('each bound is checked inline and keeps Save disabled', (
    tester,
  ) async {
    final port = _FakePort(stored: _saved);
    await _pump(tester, _screen(port));

    Future<void> expectInvalid(
      String key,
      String value,
      String message,
      String restore,
    ) async {
      await tester.enterText(find.byKey(ValueKey(key)), value);
      await tester.pump();
      expect(find.text(message), findsOneWidget);
      expect(
        tester
            .widget<ElevatedButton>(
              find.byKey(IncubationSettingsScreen.saveButton),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byKey(ValueKey(key)), restore);
      await tester.pump();
    }

    await expectInvalid(
      'incubation-settings-temperature',
      '20',
      'Enter a target temperature from 30.0 to 45.0 °C.',
      '37.5',
    );
    await expectInvalid(
      'incubation-settings-humidity',
      '101',
      'Enter a target humidity from 0 to 100%.',
      '55',
    );
    await expectInvalid(
      'incubation-settings-days',
      '61',
      'Enter incubation days from 1 to 60.',
      '21',
    );
    await expectInvalid(
      'incubation-settings-turning',
      '25',
      'Enter an egg-turning interval from 1 to 24 hours.',
      '4',
    );
    await expectInvalid(
      'incubation-settings-lockdown',
      '21',
      'Enter a lockdown day from 1 to 20. Lockdown must start before hatch day.',
      '18',
    );
    expect(port.saves, 0);
  });

  testWidgets('a reason of at least ten characters is required to save', (
    tester,
  ) async {
    final port = _FakePort(stored: _saved);
    await _pump(tester, _screen(port));
    await tester.enterText(
      find.byKey(IncubationSettingsScreen.temperatureField),
      '37.6',
    );
    await tester.pump();
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(IncubationSettingsScreen.saveButton),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(IncubationSettingsScreen.reasonField),
      'short',
    );
    await tester.pump();
    expect(
      find.text('Enter at least 10 characters explaining the change.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(IncubationSettingsScreen.saveButton),
          )
          .onPressed,
      isNull,
    );

    await _enterReason(tester, 'Raise the target a little');
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(IncubationSettingsScreen.saveButton),
          )
          .onPressed,
      isNotNull,
    );
    expect(port.saves, 0);
  });

  testWidgets('a blank field is rejected with a friendly message', (
    tester,
  ) async {
    final port = _FakePort(stored: _saved);
    await _pump(tester, _screen(port));
    await tester.enterText(
      find.byKey(IncubationSettingsScreen.turningField),
      '',
    );
    await tester.pump();
    expect(
      find.text('Enter the egg-turning interval in hours.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(IncubationSettingsScreen.saveButton),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('an unconfirmed readback never claims a save', (tester) async {
    final port = _FakePort(stored: _saved)..applySaves = false;
    await _pump(tester, _screen(port));
    await tester.enterText(
      find.byKey(IncubationSettingsScreen.temperatureField),
      '37.6',
    );
    await tester.pump();
    await _enterReason(tester);
    await _confirmSave(tester);

    expect(port.saves, 1);
    expect(find.text('Settings not confirmed'), findsOneWidget);
    expect(find.text('Target settings saved'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a failed save shows a persistent error, not success', (
    tester,
  ) async {
    final port = _FakePort(stored: _saved)
      ..saveError = StateError('not authorized');
    await _pump(tester, _screen(port));
    await tester.enterText(
      find.byKey(IncubationSettingsScreen.lockdownField),
      '17',
    );
    await tester.pump();
    await _enterReason(tester);
    await _confirmSave(tester);

    expect(find.text('Settings not confirmed'), findsOneWidget);
    expect(find.text('Target settings saved'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('closed or monitor batches explain why editing is unavailable', (
    tester,
  ) async {
    final port = _FakePort(stored: _saved);
    await _pump(
      tester,
      _screen(
        port,
        readOnlyReason:
            'This batch record is closed. Its saved targets stay as a record '
            'and cannot be changed here.',
      ),
    );

    expect(find.text('Settings editing unavailable'), findsOneWidget);
    expect(find.textContaining('cannot be changed here'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(IncubationSettingsScreen.temperatureField),
          )
          .enabled,
      isFalse,
    );
    expect(
      tester
          .widget<ElevatedButton>(
            find.byKey(IncubationSettingsScreen.saveButton),
          )
          .onPressed,
      isNull,
    );
    expect(port.saves, 0);
  });

  testWidgets('Quail days stay read-only at the confirmed 18', (tester) async {
    final port = _FakePort(
      stored: const IncubationSettings(
        targetTemperature: 37.5,
        targetHumidity: 58,
        incubationDays: 18,
        turningIntervalHours: 4,
        lockdownDay: 14,
      ),
    );
    await _pump(
      tester,
      _screen(port, species: defaultSpeciesList[2], initial: port.stored),
    );

    final days = tester.widget<TextField>(
      find.byKey(IncubationSettingsScreen.daysField),
    );
    expect(days.readOnly, isTrue);
    expect(days.controller!.text, '18');
    expect(
      find.text(
        'Quail incubation is fixed at 18 days, so this field cannot be '
        'changed here.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the screen loads existing targets when none are passed', (
    tester,
  ) async {
    final port = _FakePort(stored: _saved);
    await _pump(tester, _screen(port, initial: null));
    expect(port.lastSessionId, fixtureDemoSessionId);
    expect(
      tester
          .widget<TextField>(
            find.byKey(IncubationSettingsScreen.temperatureField),
          )
          .controller!
          .text,
      '37.5',
    );
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('owner editor renders at $width px / $scale x', (
        tester,
      ) async {
        final port = _FakePort(stored: _saved);
        await _pump(tester, _screen(port), width: width, scale: scale);
        expect(tester.takeException(), isNull);
        expect(find.byType(FarmerNoticeCard), findsWidgets);
      });
    }
  }
}
