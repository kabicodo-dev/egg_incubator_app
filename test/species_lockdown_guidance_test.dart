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

/// Pumps the details screen while collecting every framework error, so an
/// overflow hidden behind the widget tree cannot pass as a clean pump.
Future<List<String>> pumpDetailsCapturingErrors(
  WidgetTester tester,
  SpeciesData species, {
  double width = 400,
  double textScale = 1,
}) async {
  final errors = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) => errors.add(details.exceptionAsString());
  try {
    await pumpDetails(tester, species, width: width, textScale: textScale);
  } finally {
    FlutterError.onError = previous;
  }
  return errors;
}

const lockdownCardKeys = [
  SpeciesDetailsScreen.lockdownTemperatureCardKey,
  SpeciesDetailsScreen.lockdownHumidityCardKey,
  SpeciesDetailsScreen.lockdownTurningCardKey,
];

/// Text that sits inside one specific inner card, so an identical profile
/// label above the lockdown block cannot satisfy the finder.
Finder inLockdownCard(Key cardKey, String text) =>
    find.descendant(of: find.byKey(cardKey), matching: find.text(text));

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
      // The day line stays in the outer card, next to the heading.
      expect(find.text('Lockdown starts'), findsOneWidget);
      expect(find.text(expected.start), findsOneWidget);
      for (final key in lockdownCardKeys) {
        expect(
          find.descendant(
            of: find.byKey(key),
            matching: find.text(expected.start),
          ),
          findsNothing,
          reason: 'the day line is not one of the three fact cards',
        );
      }

      // Temperature, humidity and the turning action each get their own card,
      // each carrying its own label and the species value.
      expect(
        find.byKey(SpeciesDetailsScreen.lockdownTemperatureCardKey),
        findsOneWidget,
      );
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownTemperatureCardKey,
          'Temperature',
        ),
        findsOneWidget,
      );
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownTemperatureCardKey,
          species.lockdownTemperature,
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(SpeciesDetailsScreen.lockdownHumidityCardKey),
        findsOneWidget,
      );
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownHumidityCardKey,
          'Humidity',
        ),
        findsOneWidget,
      );
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownHumidityCardKey,
          species.lockdownHumidity,
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(SpeciesDetailsScreen.lockdownTurningCardKey),
        findsOneWidget,
      );
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownTurningCardKey,
          'Egg turning',
        ),
        findsOneWidget,
      );
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownTurningCardKey,
          'Stop turning eggs',
        ),
        findsOneWidget,
      );

      expect(
        find.text('Guidance for this species, not a live reading.'),
        findsOneWidget,
      );
      // Existing profile rows stay in place; their labels now also appear on
      // the lockdown cards, so each word is expected twice.
      expect(find.text('Temperature'), findsNWidgets(2));
      expect(find.text('Humidity'), findsNWidgets(2));
      expect(find.text(species.temperature), findsOneWidget);
      expect(find.text('${species.targetHumidity}% RH'), findsOneWidget);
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

    testWidgets('${species.name} lockdown cards stack at 320px / 2.0x text', (
      tester,
    ) async {
      final errors = await pumpDetailsCapturingErrors(
        tester,
        species,
        width: 320,
        textScale: 2,
      );
      expect(errors, isEmpty, reason: '320 px at 2.0x must not overflow');

      final rects = {
        for (final key in lockdownCardKeys)
          key: tester.getRect(find.byKey(key)),
      };
      for (final entry in rects.entries) {
        expect(entry.value.left, greaterThanOrEqualTo(0));
        expect(entry.value.right, lessThanOrEqualTo(320));
      }
      final temperature =
          rects[SpeciesDetailsScreen.lockdownTemperatureCardKey]!;
      final humidity = rects[SpeciesDetailsScreen.lockdownHumidityCardKey]!;
      final turning = rects[SpeciesDetailsScreen.lockdownTurningCardKey]!;
      // Narrow screens stack the three cards instead of squeezing columns.
      expect(humidity.top, greaterThanOrEqualTo(temperature.bottom));
      expect(turning.top, greaterThanOrEqualTo(humidity.bottom));
      expect(humidity.width, closeTo(temperature.width, 0.5));
      expect(turning.width, closeTo(temperature.width, 0.5));

      // Values stay complete (wrapped, never clipped) at the large scale.
      expect(find.text('LOCKDOWN'), findsOneWidget);
      expect(find.text(expected.start), findsOneWidget);
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownTemperatureCardKey,
          species.lockdownTemperature,
        ),
        findsOneWidget,
      );
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownHumidityCardKey,
          species.lockdownHumidity,
        ),
        findsOneWidget,
      );
      expect(
        inLockdownCard(
          SpeciesDetailsScreen.lockdownTurningCardKey,
          'Stop turning eggs',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('each lockdown card carries its own small icon', (tester) async {
    await pumpDetails(tester, defaultSpeciesList.first);
    final expectedIcons = {
      SpeciesDetailsScreen.lockdownTemperatureCardKey: Icons.thermostat,
      SpeciesDetailsScreen.lockdownHumidityCardKey: Icons.water_drop_outlined,
      SpeciesDetailsScreen.lockdownTurningCardKey: Icons.pan_tool_alt_outlined,
    };
    for (final entry in expectedIcons.entries) {
      expect(
        find.descendant(
          of: find.byKey(entry.key),
          matching: find.byIcon(entry.value),
        ),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'phone widths stack the cards instead of squeezing three columns',
    (tester) async {
      await pumpDetails(tester, defaultSpeciesList.first, width: 450);
      final temperature = tester.getRect(
        find.byKey(SpeciesDetailsScreen.lockdownTemperatureCardKey),
      );
      final humidity = tester.getRect(
        find.byKey(SpeciesDetailsScreen.lockdownHumidityCardKey),
      );
      expect(humidity.top, greaterThanOrEqualTo(temperature.bottom));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('lockdown cards share one row when the width allows it', (
    tester,
  ) async {
    // 700 px is tablet width: each of the three columns can hold its icon and
    // label on one line there.
    await pumpDetails(tester, defaultSpeciesList.first, width: 700);
    final temperature = tester.getRect(
      find.byKey(SpeciesDetailsScreen.lockdownTemperatureCardKey),
    );
    final humidity = tester.getRect(
      find.byKey(SpeciesDetailsScreen.lockdownHumidityCardKey),
    );
    final turning = tester.getRect(
      find.byKey(SpeciesDetailsScreen.lockdownTurningCardKey),
    );
    // Side by side, in order, without squeezing into each other.
    expect(humidity.top, closeTo(temperature.top, 0.5));
    expect(turning.top, closeTo(temperature.top, 0.5));
    expect(temperature.right, lessThanOrEqualTo(humidity.left));
    expect(humidity.right, lessThanOrEqualTo(turning.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('lockdown card values are read from the species model', (
    tester,
  ) async {
    // Sentinel values prove the cards render the model fields instead of
    // repeating the shipped Chicken/Duck/Quail constants.
    const sentinel = SpeciesData(
      name: 'Chicken',
      emoji: 'x',
      incubationDays: 21,
      temperature: '37.5\u00B0C',
      targetHumidity: 55,
      description: '',
      lockdownStartLabel: 'Day SENTINEL of SENTINEL',
      lockdownTemperature: 'TEMP-SENTINEL',
      lockdownHumidity: 'HUMIDITY-SENTINEL',
    );
    await pumpDetails(tester, sentinel);
    expect(find.text('Day SENTINEL of SENTINEL'), findsOneWidget);
    expect(
      inLockdownCard(
        SpeciesDetailsScreen.lockdownTemperatureCardKey,
        'TEMP-SENTINEL',
      ),
      findsOneWidget,
    );
    expect(
      inLockdownCard(
        SpeciesDetailsScreen.lockdownHumidityCardKey,
        'HUMIDITY-SENTINEL',
      ),
      findsOneWidget,
    );
    expect(find.text(chickenLockdownTemperature), findsNothing);
    expect(find.text(chickenLockdownHumidity), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unknown species shows no lockdown block', (tester) async {
    final unknown = SpeciesData.fromPreset({'egg_type': 'Unknown fixture'});
    expect(unknown.hasLockdownGuidance, isFalse);
    await pumpDetails(tester, unknown);
    expect(find.text('LOCKDOWN'), findsNothing);
    expect(find.text('Stop turning eggs'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
