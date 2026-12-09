import 'package:egg_incubator_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Guidance transcribed from Kath's reference image (2026-12-09). These are
// guidance values for the selected species, not live readings or
// controller-verified settings.
const expectedLockdown = {
  'Chicken': (
    start: 'Day 18 of 21',
    temp: '36.9\u201337.5\u00B0C',
    humidity: '65\u201370% RH',
  ),
  'Duck': (
    start: 'Day 25 of 28',
    temp: '36.9\u201337.5\u00B0C',
    humidity: '70\u201375% RH',
  ),
  'Quail': (
    start: 'Day 14\u201315 of 18',
    temp: '37.2\u201337.5\u00B0C',
    humidity: '65\u201370% RH',
  ),
};

Future<void> pumpDetails(
  WidgetTester tester,
  SpeciesData species, {
  double width = 400,
  double textScale = 1,
  double height = 2000,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(home: SpeciesDetailsScreen(species: species)),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('default and preset species carry the sourced lockdown guidance', () {
    for (final species in defaultSpeciesList) {
      final expected = expectedLockdown[species.name]!;
      expect(species.lockdownStartLabel, expected.start);
      expect(species.lockdownTemperature, expected.temp);
      expect(species.lockdownHumidity, expected.humidity);
      expect(species.hasLockdownGuidance, isTrue);

      final loaded = SpeciesData.fromPreset({
        'id': 1,
        'egg_type': species.name,
        'incubation_days': species.incubationDays,
      });
      expect(loaded.lockdownStartLabel, species.lockdownStartLabel);
      expect(loaded.lockdownTemperature, species.lockdownTemperature);
      expect(loaded.lockdownHumidity, species.lockdownHumidity);
    }
  });

  test('each species has its own lockdown start day', () {
    final starts = defaultSpeciesList.map((s) => s.lockdownStartLabel).toList();
    expect(starts.toSet().length, defaultSpeciesList.length);
    expect(starts, isNot(contains('')));
    // Duck raises lockdown humidity above the chicken/quail range.
    final byName = {for (final s in defaultSpeciesList) s.name: s};
    expect(
      byName['Duck']!.lockdownHumidity,
      isNot(byName['Chicken']!.lockdownHumidity),
    );
    expect(
      byName['Quail']!.lockdownTemperature,
      isNot(byName['Chicken']!.lockdownTemperature),
    );
  });

  test('preset rows cannot supply or override lockdown values', () {
    final loaded = SpeciesData.fromPreset({
      'egg_type': 'Duck',
      'lockdown_start_label': 'Day 1 of 1',
      'lockdown_temperature': '99\u00B0C',
      'lockdown_humidity': '1% RH',
    });
    expect(loaded.lockdownStartLabel, duckLockdownGuidance.startLabel);
    expect(loaded.lockdownTemperature, duckLockdownGuidance.temperature);
    expect(loaded.lockdownHumidity, duckLockdownGuidance.humidity);
  });

  for (final species in defaultSpeciesList) {
    final expected = expectedLockdown[species.name]!;
    test('${species.name} description names its lockdown start day', () {
      expect(
        species.description,
        contains('Lockdown starts on ${expected.start}'),
      );
    });

    testWidgets('${species.name} details show its own lockdown guidance', (
      tester,
    ) async {
      await pumpDetails(tester, species);
      expect(find.text('LOCKDOWN'), findsOneWidget);
      expect(
        find.text('Lockdown is the final days before hatch.'),
        findsOneWidget,
      );
      expect(find.text('Lockdown starts'), findsOneWidget);
      expect(find.text(expected.start), findsOneWidget);
      expect(find.text('Lockdown temperature'), findsOneWidget);
      expect(find.text(expected.temp), findsOneWidget);
      expect(find.text('Lockdown humidity'), findsOneWidget);
      expect(find.text(expected.humidity), findsOneWidget);
      expect(find.text('Stop turning eggs'), findsOneWidget);
      expect(
        find.text('Guidance for this species, not a live reading.'),
        findsOneWidget,
      );
      // Existing rows and disclaimer stay in place.
      expect(find.text('Temperature'), findsOneWidget);
      expect(find.text('Humidity'), findsOneWidget);
      expect(
        find.text('Temperature and humidity are settings, not live readings.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('${species.name} details never show another species values', (
      tester,
    ) async {
      await pumpDetails(tester, species);
      for (final entry in expectedLockdown.entries) {
        if (entry.key == species.name) continue;
        final other = entry.value;
        expect(
          find.text(other.start),
          findsNothing,
          reason: '${species.name} must not show ${entry.key} lockdown start',
        );
        if (other.temp != expected.temp) {
          expect(
            find.text(other.temp),
            findsNothing,
            reason: '${species.name} must not show ${entry.key} temperature',
          );
        }
        if (other.humidity != expected.humidity) {
          expect(
            find.text(other.humidity),
            findsNothing,
            reason: '${species.name} must not show ${entry.key} humidity',
          );
        }
      }
    });

    testWidgets('${species.name} lockdown block fits 320px at 2.0x text', (
      tester,
    ) async {
      await pumpDetails(tester, species, width: 320, textScale: 2);
      expect(find.text('LOCKDOWN'), findsOneWidget);
      expect(find.text(expected.start), findsOneWidget);
      expect(find.text(expected.temp), findsOneWidget);
      expect(find.text(expected.humidity), findsOneWidget);
      expect(find.text('Stop turning eggs'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('unknown species shows no lockdown block', (tester) async {
    final unknown = SpeciesData.fromPreset({'egg_type': 'Unknown fixture'});
    expect(unknown.hasLockdownGuidance, isFalse);
    await pumpDetails(tester, unknown);
    expect(find.text('LOCKDOWN'), findsNothing);
    expect(find.text('Stop turning eggs'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
