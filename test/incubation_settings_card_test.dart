import 'package:egg_incubator_app/models/incubation_settings.dart';
import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/widgets/incubation_settings_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _species = SpeciesData(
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

const _saved = IncubationSettings(
  targetTemperature: 37.5,
  targetHumidity: 55,
  incubationDays: 21,
  turningIntervalHours: 4,
  lockdownDay: 18,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 390,
  double scale = 1,
  double height = 2000,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('saved targets are labelled as saved, not current readings', (
    tester,
  ) async {
    await _pump(
      tester,
      IncubationSettingsCard(
        savedSettings: _saved.toMap(),
        species: _species,
        onEdit: () {},
      ),
    );

    expect(find.text(IncubationSettingsCard.title), findsOneWidget);
    expect(find.text(IncubationSettingsCard.caption), findsOneWidget);
    expect(find.text('Saved for this batch'), findsOneWidget);
    expect(find.text('Species default'), findsNothing);
    expect(find.text('37.5 °C'), findsOneWidget);
    expect(find.text('55%'), findsOneWidget);
    expect(find.text('21 days'), findsOneWidget);
    expect(find.text('4 h'), findsOneWidget);
    expect(find.text('Day 18 of 21'), findsOneWidget);
    expect(find.text('Species guidance: Day 18 of 21'), findsOneWidget);
    expect(find.byKey(IncubationSettingsCard.editKey), findsOneWidget);
    expect(find.text('CURRENT READINGS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a conflicting saved lockdown and guidance stay distinct', (
    tester,
  ) async {
    await _pump(
      tester,
      IncubationSettingsCard(
        savedSettings: _saved.copyWith(lockdownDay: 17).toMap(),
        species: _species,
      ),
    );

    expect(find.text('Day 17 of 21'), findsOneWidget);
    expect(find.text('Species guidance: Day 18 of 21'), findsOneWidget);
    expect(find.text('Day 18 of 21'), findsNothing);
    expect(find.byKey(IncubationSettingsCard.editKey), findsNothing);
  });

  testWidgets('species default is shown when nothing is saved', (tester) async {
    await _pump(tester, const IncubationSettingsCard(species: _species));

    expect(find.text('Species default'), findsOneWidget);
    expect(find.text('Saved for this batch'), findsNothing);
    expect(find.text('37.5\u00B0C'), findsOneWidget);
    expect(find.text('55%'), findsOneWidget);
    expect(find.text('21 days'), findsOneWidget);
    // The species default has no numeric turning interval or lockdown day.
    expect(find.text('—'), findsNWidgets(2));
    expect(find.text('Species guidance: Day 18 of 21'), findsOneWidget);
  });

  testWidgets('a legacy three-field saved row shows dashes, not guesses', (
    tester,
  ) async {
    await _pump(
      tester,
      const IncubationSettingsCard(
        savedSettings: {
          'target_temperature': 37.5,
          'target_humidity': 55,
          'incubation_days': 21,
        },
        species: _species,
      ),
    );

    expect(find.text('Saved for this batch'), findsOneWidget);
    expect(find.text('37.5 °C'), findsOneWidget);
    expect(find.text('21 days'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
  });

  testWidgets('edit action fires only when supplied', (tester) async {
    var edits = 0;
    await _pump(
      tester,
      IncubationSettingsCard(
        savedSettings: _saved.toMap(),
        species: _species,
        onEdit: () => edits++,
      ),
    );
    await tester.tap(find.byKey(IncubationSettingsCard.editKey));
    await tester.pump();
    expect(edits, 1);
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('renders without overflow at $width px / $scale x', (
        tester,
      ) async {
        await _pump(
          tester,
          IncubationSettingsCard(
            savedSettings: _saved.toMap(),
            species: _species,
            onEdit: () {},
          ),
          width: width,
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        final card = tester.getRect(find.byKey(IncubationSettingsCard.cardKey));
        expect(card.left, greaterThanOrEqualTo(0));
        expect(card.right, lessThanOrEqualTo(width));
      });
    }
  }
}
