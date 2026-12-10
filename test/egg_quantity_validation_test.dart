import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:egg_incubator_app/main.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';

void main() {
  // Match the phone-sized viewport the app is designed for.
  void usePhoneScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(450, 836);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  // Preset loading fails without Supabase in this isolated test. Its persistent
  // notice stays visible; scroll each control into view rather than hiding it.
  Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  const chicken = SpeciesData(
    name: 'Chicken',
    emoji: '\uD83D\uDC14',
    incubationDays: 21,
    temperature: '37.5\u00B0C',
    targetHumidity: 55,
    description: 'Chicken eggs typically require 21 days of incubation.',
  );

  Finder continueButton() => find.widgetWithText(ElevatedButton, 'Continue');

  Future<void> tapVisible(WidgetTester tester, Finder control) async {
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
  }

  bool canContinue(WidgetTester tester) =>
      tester.widget<ElevatedButton>(continueButton()).onPressed != null;

  Future<void> openQuantityScreen(WidgetTester tester) async {
    usePhoneScreen(tester);
    await pumpScreen(
      tester,
      const IncubationSetupScreen(selectedSpecies: chicken),
    );
  }

  Future<void> openCustomChoice(WidgetTester tester) async {
    await tapVisible(tester, find.text('Custom'));
    await tester.pump();
  }

  /// Every rejected amount must show this exact farmer-friendly message.
  const rangeMessage = 'Please enter a whole number from 1 to 24 eggs.';

  // ── The rule itself ──────────────────────────────────────────────────────
  //
  // Owner decision (2026-12-09): the SmartHatch incubator holds 24 eggs, and a
  // batch needs at least one egg, so the accepted range is 1 to 24.

  group('egg quantity rule - below one egg is rejected', () {
    for (final value in [-1, 0]) {
      test('$value eggs is rejected', () {
        final error = SupabaseService.eggQuantityError(value);

        expect(error, isNotNull, reason: '$value eggs must not be allowed');
        expect(error, rangeMessage, reason: 'names the allowed range');
        expect(error, isNot(contains('Exception')), reason: 'no jargon');
      });
    }
  });

  group('egg quantity rule - 1 to 24 eggs is accepted', () {
    for (final value in [1, 2, 6, 12, 18, 23, 24]) {
      test('$value eggs is accepted', () {
        expect(
          SupabaseService.eggQuantityError(value),
          isNull,
          reason: '$value eggs fits the incubator',
        );
      });
    }
  });

  group('egg quantity rule - above capacity is rejected', () {
    for (final value in [25, 999]) {
      test('$value eggs is rejected', () {
        final error = SupabaseService.eggQuantityError(value);

        expect(error, isNotNull, reason: '$value eggs exceeds 24 eggs');
        expect(error, rangeMessage, reason: 'names the allowed range');
      });
    }
  });

  test('the public constants match the 24-egg capacity', () {
    expect(SupabaseService.minBatchSize, 1);
    expect(SupabaseService.maxCapacity, 24);
  });

  test('a saved session keeps its egg quantity for history', () {
    final batch = BatchData.fromSession({
      'id': 24,
      'egg_type': 'Chicken',
      'start_date': '2026-09-19T10:00:00',
      'egg_quantity': 24,
      'status': 'Active',
    });

    expect(batch.eggsTotal, 24);
  });

  // ── The two choices ──────────────────────────────────────────────────────

  group('quick choices', () {
    testWidgets('only Maximum and Custom are offered', (tester) async {
      await openQuantityScreen(tester);

      expect(find.text('How many eggs?'), findsOneWidget);
      expect(find.text('Maximum (24 eggs)'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      // The old 6/12 presets are gone.
      expect(find.text('6 eggs'), findsNothing);
      expect(find.text('12 eggs'), findsNothing);
      // Maximum is pre-selected and the typed field stays hidden.
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, 'Maximum (24 eggs)'),
            )
            .selected,
        isTrue,
      );
      expect(find.byType(TextField), findsNothing);
      expect(canContinue(tester), isTrue);
    });

    testWidgets('Maximum sets the count to 24', (tester) async {
      await openQuantityScreen(tester);

      // Move away to a custom amount first, then choose Maximum again.
      await openCustomChoice(tester);
      await tester.enterText(find.byType(TextField), '12');
      await tester.pump();
      expect(canContinue(tester), isTrue);

      await tapVisible(tester, find.text('Maximum (24 eggs)'));
      await tester.pump();

      expect(find.byType(TextField), findsNothing);
      expect(canContinue(tester), isTrue);

      await tapVisible(tester, continueButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Incubation Checklist'), findsOneWidget);
      expect(find.text('24 eggs \u2022 21 days'), findsOneWidget);
    });
  });

  // ── Custom choice ────────────────────────────────────────────────────────

  group('custom quantity', () {
    testWidgets('the field only appears for Custom', (tester) async {
      await openQuantityScreen(tester);
      expect(find.byType(TextField), findsNothing);

      await openCustomChoice(tester);
      expect(find.byType(TextField), findsOneWidget);

      // The typed entry starts at the 24-egg maximum and names the range.
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller?.text, '24');
      expect(field.decoration?.hintText, 'Type 1 to 24');

      await tapVisible(tester, find.text('Maximum (24 eggs)'));
      await tester.pump();
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('custom 1 egg is accepted', (tester) async {
      await openQuantityScreen(tester);
      await openCustomChoice(tester);

      await tester.enterText(find.byType(TextField), '1');
      await tester.pump();

      expect(find.text(rangeMessage), findsNothing);
      expect(canContinue(tester), isTrue);

      await tapVisible(tester, continueButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Incubation Checklist'), findsOneWidget);
      expect(find.textContaining('1 eggs \u2022 21 days'), findsOneWidget);
    });

    testWidgets('custom 24 eggs is accepted', (tester) async {
      await openQuantityScreen(tester);
      await openCustomChoice(tester);

      await tester.enterText(find.byType(TextField), '24');
      await tester.pump();

      expect(find.text(rangeMessage), findsNothing);
      expect(canContinue(tester), isTrue);

      await tapVisible(tester, continueButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('24 eggs \u2022 21 days'), findsOneWidget);
    });

    testWidgets('custom amounts inside 1 to 24 work', (tester) async {
      await openQuantityScreen(tester);
      await openCustomChoice(tester);

      for (final value in ['2', '12', '23']) {
        await tester.enterText(find.byType(TextField), value);
        await tester.pump();

        expect(
          find.text(rangeMessage),
          findsNothing,
          reason: '$value eggs is a valid amount',
        );
        expect(canContinue(tester), isTrue, reason: '$value eggs can continue');
      }
    });

    testWidgets('custom 0 eggs is rejected with the range message', (
      tester,
    ) async {
      await openQuantityScreen(tester);
      await openCustomChoice(tester);

      await tester.enterText(find.byType(TextField), '0');
      await tester.pump();

      expect(find.text(rangeMessage), findsOneWidget);
      expect(canContinue(tester), isFalse);
    });

    testWidgets('custom 25 eggs is rejected with the range message', (
      tester,
    ) async {
      await openQuantityScreen(tester);
      await openCustomChoice(tester);

      await tester.enterText(find.byType(TextField), '25');
      await tester.pump();

      expect(find.text(rangeMessage), findsOneWidget);
      expect(canContinue(tester), isFalse);
    });

    testWidgets('the form cannot be submitted with an invalid count', (
      tester,
    ) async {
      await openQuantityScreen(tester);
      await openCustomChoice(tester);

      await tester.enterText(find.byType(TextField), '25');
      await tester.pump();

      expect(canContinue(tester), isFalse);

      // Tapping the disabled Continue must not reach the checklist.
      await tapVisible(tester, continueButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('How many eggs?'), findsOneWidget);
      expect(find.text('Incubation Checklist'), findsNothing);
      expect(find.text(rangeMessage), findsOneWidget);
    });

    testWidgets('an emptied custom field is rejected', (tester) async {
      await openQuantityScreen(tester);
      await openCustomChoice(tester);

      await tester.enterText(find.byType(TextField), '');
      await tester.pump();

      expect(find.text('Please enter the number of eggs.'), findsOneWidget);
      expect(canContinue(tester), isFalse);
    });

    testWidgets('a typed value is not silently clamped on save', (
      tester,
    ) async {
      await openQuantityScreen(tester);
      await openCustomChoice(tester);

      await tester.enterText(find.byType(TextField), '25');
      await tester.pump();

      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      expect(controller.text, '25', reason: 'the entry is kept for correction');
      expect(canContinue(tester), isFalse);
    });
  });

  // ── Species selection is untouched ───────────────────────────────────────

  testWidgets('Chicken, Duck and Quail are still selectable', (tester) async {
    usePhoneScreen(tester);
    await pumpScreen(tester, const IncubationSetupScreen());

    expect(find.text('Select Species'), findsOneWidget);
    expect(find.text('Chicken'), findsOneWidget);
    expect(find.text('Duck'), findsOneWidget);
    expect(find.text('Quail'), findsOneWidget);

    await tester.tap(find.text('Chicken'));
    await tester.pump();

    expect(
      tester.widget<ElevatedButton>(continueButton()).onPressed,
      isNotNull,
    );

    await tester.ensureVisible(continueButton());
    await tester.tap(continueButton());
    await tester.pump();

    expect(find.text('How many eggs?'), findsOneWidget);
    expect(find.text('Maximum (24 eggs)'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    expect(canContinue(tester), isTrue);
  });
}
