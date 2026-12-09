// Equal-size guarantee for the three species stat tiles.
//
// Owner feedback (2026-12-08): in a species card the Temperature, Humidity and
// Incubation Duration tiles rendered at different sizes because the two-line
// "Incubation Duration" label stretched only its own tile. This locks in one
// shared width and height for all three tiles at the widths and text scales
// the app must support, plus the absence of any layout overflow.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/screens/species/species_screen.dart';
import 'package:egg_incubator_app/widgets/species_profile_summary.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final chicken = defaultSpeciesList.firstWhere(
    (s) => s.name == 'Chicken',
    orElse: () => defaultSpeciesList.first,
  );

  // Mirrors the real nesting: Species screen padding (16 each side) + species
  // card padding (16 each side) leaves the summary this much narrower than
  // the screen.
  Future<void> pumpSummary(
    WidgetTester tester, {
    required double screenWidth,
    required double textScale,
    double screenHeight = 900,
  }) async {
    tester.view.physicalSize = Size(screenWidth, screenHeight);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.white,
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: SpeciesProfileSummary(species: chicken),
          ),
        ),
      ),
    );
  }

  List<Size> tileSizes(WidgetTester tester) => <Size>[
    for (final key in SpeciesProfileSummary.tileKeys)
      tester.getSize(find.byKey(key)),
  ];

  for (final config in <({String name, double width, double scale})>[
    (name: '320 px wide at 1.0x text scale', width: 320, scale: 1.0),
    (name: '320 px wide at 2.0x text scale', width: 320, scale: 2.0),
    (name: '450 px wide at 1.0x text scale', width: 450, scale: 1.0),
    (name: '450 px wide at 2.0x text scale', width: 450, scale: 2.0),
  ]) {
    testWidgets('the three stat tiles are pixel-equal at ${config.name}', (
      tester,
    ) async {
      await pumpSummary(
        tester,
        screenWidth: config.width,
        textScale: config.scale,
      );

      final sizes = tileSizes(tester);
      expect(sizes, hasLength(3));
      for (var i = 1; i < sizes.length; i++) {
        expect(
          sizes[i].width,
          moreOrLessEquals(sizes.first.width, epsilon: 0.01),
          reason: 'tile $i width differs from tile 0: $sizes',
        );
        expect(
          sizes[i].height,
          moreOrLessEquals(sizes.first.height, epsilon: 0.01),
          reason: 'tile $i height differs from tile 0: $sizes',
        );
      }
      expect(sizes.first.width, greaterThan(0));
      expect(sizes.first.height, greaterThan(0));

      // No overflow (or any other layout error) was raised during the pump.
      expect(tester.takeException(), isNull);

      // Same data points, same order, labels intact (nothing ellipsised away).
      for (final label in <String>[
        'Temperature',
        'Humidity',
        'Incubation Duration',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text(chicken.temperature), findsOneWidget);
      expect(find.text('${chicken.targetHumidity}% RH'), findsOneWidget);
      expect(find.text('${chicken.incubationDays} days'), findsOneWidget);
    });
  }

  testWidgets('the duration label keeps two lines of reserved height', (
    tester,
  ) async {
    // At a wide card the label wraps to two lines; all tiles must still match
    // the taller label's tile, not shrink back to a single line.
    await pumpSummary(tester, screenWidth: 450, textScale: 1.0);
    final sizes = tileSizes(tester);
    final labelHeight = tester.getSize(find.text('Incubation Duration')).height;
    // The label is taller than a single line, so it wrapped.
    expect(labelHeight, greaterThan(14));
    for (final size in sizes) {
      expect(size.height, greaterThan(labelHeight));
    }
  });

  testWidgets('narrow card stacks tiles at full width and equal height', (
    tester,
  ) async {
    await pumpSummary(tester, screenWidth: 320, textScale: 2.0);
    final sizes = tileSizes(tester);
    final summaryWidth = tester
        .getSize(find.byType(SpeciesProfileSummary))
        .width;
    for (final size in sizes) {
      expect(size.width, moreOrLessEquals(summaryWidth, epsilon: 0.01));
      expect(size.height, moreOrLessEquals(sizes.first.height, epsilon: 0.01));
    }
    expect(tester.takeException(), isNull);
  });

  // Whole-screen check through the real species list: every card in the list
  // must use the same three tile sizes, with no overflow anywhere on the page.
  for (final config in <({String name, double width, double scale})>[
    (name: '320 px wide at 1.0x text scale', width: 320, scale: 1.0),
    (name: '320 px wide at 2.0x text scale', width: 320, scale: 2.0),
    (name: '450 px wide at 1.0x text scale', width: 450, scale: 1.0),
    (name: '450 px wide at 2.0x text scale', width: 450, scale: 2.0),
  ]) {
    testWidgets('the species list shows equal tiles at ${config.name}', (
      tester,
    ) async {
      tester.view.physicalSize = Size(config.width, 1600);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = config.scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      await tester.pumpWidget(const MaterialApp(home: SpeciesScreen()));
      await tester.pump();

      expect(tester.takeException(), isNull);
      final cards = defaultSpeciesList.length;
      final allTiles = <Size>[
        for (final key in SpeciesProfileSummary.tileKeys)
          for (var card = 0; card < cards; card++)
            tester.getSize(find.byKey(key).at(card)),
      ];
      expect(allTiles, hasLength(cards * 3));
      for (final size in allTiles) {
        expect(
          size.width,
          moreOrLessEquals(allTiles.first.width, epsilon: 0.01),
          reason: 'tile widths differ across the list: $allTiles',
        );
        expect(
          size.height,
          moreOrLessEquals(allTiles.first.height, epsilon: 0.01),
          reason: 'tile heights differ across the list: $allTiles',
        );
      }
    });
  }
}
