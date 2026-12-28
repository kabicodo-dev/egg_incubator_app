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

  Finder quantityField() => find.byType(TextField);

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

  Future<void> enterEggs(WidgetTester tester, String value) async {
    await tester.enterText(quantityField(), value);
    await tester.pump();
  }

  Future<void> openChecklist(WidgetTester tester) async {
    await tapVisible(tester, continueButton());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  /// Every rejected amount must show this exact farmer-friendly message.
  const rangeMessage = 'Enter a number from 1 to 24 eggs.';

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

  // ── The single quantity field ────────────────────────────────────────────

  group('quantity field', () {
    testWidgets('offers only one empty field and no choice chips', (
      tester,
    ) async {
      await openQuantityScreen(tester);

      expect(find.text('How many eggs?'), findsOneWidget);

      // The old Maximum/Custom choices and the 6/12 presets are gone.
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('Maximum (24 eggs)'), findsNothing);
      expect(find.text('Custom'), findsNothing);
      expect(find.text('6 eggs'), findsNothing);
      expect(find.text('12 eggs'), findsNothing);

      // One labelled numeric field starts empty; nothing is pre-filled.
      expect(quantityField(), findsOneWidget);
      final field = tester.widget<TextField>(quantityField());
      expect(field.controller?.text, isEmpty);
      expect(field.decoration?.labelText, 'Number of eggs');
      expect(field.decoration?.hintText, '1 to 24');
      expect(field.decoration?.suffixText, 'eggs');

      // No amount has been chosen, so Continue stays disabled and there is no
      // error message before the farmer types anything.
      expect(canContinue(tester), isFalse);
      expect(find.text(rangeMessage), findsNothing);
    });

    testWidgets('an emptied field is blocked with the range message', (
      tester,
    ) async {
      await openQuantityScreen(tester);
      await enterEggs(tester, '12');
      expect(canContinue(tester), isTrue);

      await enterEggs(tester, '');

      expect(find.text(rangeMessage), findsOneWidget);
      expect(canContinue(tester), isFalse);
    });

    testWidgets('0 eggs is blocked with the range message', (tester) async {
      await openQuantityScreen(tester);

      await enterEggs(tester, '0');

      expect(find.text(rangeMessage), findsOneWidget);
      expect(canContinue(tester), isFalse);
    });

    testWidgets('a negative amount is blocked with the range message', (
      tester,
    ) async {
      await openQuantityScreen(tester);

      await enterEggs(tester, '-1');

      expect(find.text(rangeMessage), findsOneWidget);
      expect(canContinue(tester), isFalse);
    });

    testWidgets('a decimal amount is blocked with the range message', (
      tester,
    ) async {
      await openQuantityScreen(tester);

      await enterEggs(tester, '1.5');

      expect(find.text(rangeMessage), findsOneWidget);
      expect(canContinue(tester), isFalse);
    });

    testWidgets('25 eggs is blocked with the range message', (tester) async {
      await openQuantityScreen(tester);

      await enterEggs(tester, '25');

      expect(find.text(rangeMessage), findsOneWidget);
      expect(canContinue(tester), isFalse);
    });

    testWidgets('1 egg is accepted', (tester) async {
      await openQuantityScreen(tester);

      await enterEggs(tester, '1');

      expect(find.text(rangeMessage), findsNothing);
      expect(canContinue(tester), isTrue);

      await openChecklist(tester);

      expect(find.text('Incubation Checklist'), findsOneWidget);
      expect(find.textContaining('1 eggs \u2022 21 days'), findsOneWidget);
    });

    testWidgets('24 eggs is accepted', (tester) async {
      await openQuantityScreen(tester);

      await enterEggs(tester, '24');

      expect(find.text(rangeMessage), findsNothing);
      expect(canContinue(tester), isTrue);

      await openChecklist(tester);

      expect(find.text('Incubation Checklist'), findsOneWidget);
      expect(find.text('24 eggs \u2022 21 days'), findsOneWidget);
    });

    testWidgets('12 eggs is accepted', (tester) async {
      await openQuantityScreen(tester);

      await enterEggs(tester, '12');

      expect(find.text(rangeMessage), findsNothing);
      expect(canContinue(tester), isTrue);

      await openChecklist(tester);

      expect(find.text('Incubation Checklist'), findsOneWidget);
      expect(find.text('12 eggs \u2022 21 days'), findsOneWidget);
    });

    testWidgets('the form cannot be submitted with an invalid count', (
      tester,
    ) async {
      await openQuantityScreen(tester);
      await enterEggs(tester, '25');

      expect(canContinue(tester), isFalse);

      // Tapping the disabled Continue must not reach the checklist.
      await openChecklist(tester);

      expect(find.text('How many eggs?'), findsOneWidget);
      expect(find.text('Incubation Checklist'), findsNothing);
      expect(find.text(rangeMessage), findsOneWidget);
    });

    testWidgets('a typed value is not silently clamped on save', (
      tester,
    ) async {
      await openQuantityScreen(tester);

      await enterEggs(tester, '25');

      final controller = tester.widget<TextField>(quantityField()).controller!;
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
    expect(quantityField(), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    // Still empty, so the farmer must type a valid number first.
    expect(canContinue(tester), isFalse);

    await enterEggs(tester, '24');
    expect(canContinue(tester), isTrue);
  });
}
