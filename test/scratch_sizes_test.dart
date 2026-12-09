import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/screens/species/species_screen.dart';
import 'package:egg_incubator_app/widgets/species_profile_summary.dart';

void main() {
  final chicken = defaultSpeciesList.firstWhere((s) => s.name == 'Chicken');
  for (final c in <(double, double)>[
    (320, 1.0),
    (320, 2.0),
    (450, 1.0),
    (450, 2.0),
  ]) {
    testWidgets('sizes ${c.$1}@${c.$2}', (tester) async {
      tester.view.physicalSize = Size(c.$1, 1600);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = c.$2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: SpeciesProfileSummary(species: chicken),
            ),
          ),
        ),
      );
      final sizes = [
        for (final k in SpeciesProfileSummary.tileKeys)
          tester.getSize(find.byKey(k)),
      ];
      final labels = [
        for (final t in ['Temperature', 'Humidity', 'Incubation Duration'])
          tester.getSize(find.text(t)).height,
      ];
      // ignore: avoid_print
      print(
        'WIDGET ${c.$1}@${c.$2}x  tiles=${sizes.map((s) => '${s.width.toStringAsFixed(2)}x${s.height.toStringAsFixed(2)}').join('/')}  labelH=${labels.map((h) => h.toStringAsFixed(1)).join('/')}',
      );
      await tester.pumpWidget(const MaterialApp(home: SpeciesScreen()));
      await tester.pump();
      // ignore: avoid_print
      print(
        'SCREEN ${c.$1}@${c.$2}x exception=${tester.takeException()} tiles=${[
          for (var i = 0; i < 3; i++)
            '${tester.getSize(find.byKey(SpeciesProfileSummary.tileKeys[i]).first).toString()}',
        ].join('/')}',
      );
    });
  }
}
