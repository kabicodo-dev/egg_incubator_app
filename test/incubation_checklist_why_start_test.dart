import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/screens/incubation/incubation_checklist_screen.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeService extends SupabaseService {
  _FakeService({this.activeSession});

  final Map<String, dynamic>? activeSession;

  @override
  Future<Map<String, dynamic>?> getActiveSession() async => activeSession;
}

Future<void> _pumpChecklist(
  WidgetTester tester, {
  required SupabaseService service,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: IncubationChecklistScreen(
        species: defaultSpeciesList.first,
        eggCount: 8,
        service: service,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _expectStartDisabled(WidgetTester tester) {
  final start = tester.widget<ElevatedButton>(
    find.widgetWithText(ElevatedButton, 'Start Incubation'),
  );
  expect(start.onPressed, isNull);
}

Future<void> _openWhy(WidgetTester tester) async {
  final why = find.byKey(const ValueKey('why-cant-i-start'));
  expect(why, findsOneWidget);
  await tester.ensureVisible(why);
  await tester.pumpAndSettle();
  await tester.tap(why);
  await tester.pumpAndSettle();
}

Finder _inDialog(Finder matching) =>
    find.descendant(of: find.byType(AlertDialog), matching: matching);

void main() {
  testWidgets(
    'no active batch: generic reason is repeated in the Why sheet',
    (tester) async {
      await _pumpChecklist(tester, service: _FakeService());

      expect(
        find.text('Incubation cannot start from this app yet'),
        findsOneWidget,
      );
      _expectStartDisabled(tester);

      await _openWhy(tester);

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        _inDialog(find.text('Incubation cannot start from this app yet')),
        findsOneWidget,
      );
      expect(
        _inDialog(find.textContaining('cannot send a Start command')),
        findsOneWidget,
      );
      expect(_inDialog(find.textContaining('No incubator device')), findsNothing);
      expect(_inDialog(find.textContaining('Hardware readiness')), findsNothing);
    },
  );

  testWidgets(
    'active batch: names Finish your current batch first and the caveat',
    (tester) async {
      await _pumpChecklist(
        tester,
        service: _FakeService(
          activeSession: {'id': 5, 'egg_type': 'Chicken', 'status': 'Active'},
        ),
      );

      expect(find.text('Finish your current batch first'), findsOneWidget);
      expect(
        find.textContaining(
          'Finishing it will not make Start work in this version',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Incubation cannot start from this app yet'),
        findsNothing,
      );
      _expectStartDisabled(tester);

      await _openWhy(tester);

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        _inDialog(find.text('Finish your current batch first')),
        findsOneWidget,
      );
      expect(
        _inDialog(
          find.textContaining(
            'Finishing it will not make Start work in this version',
          ),
        ),
        findsOneWidget,
      );
      expect(_inDialog(find.textContaining('No incubator device')), findsNothing);
      expect(_inDialog(find.textContaining('Hardware readiness')), findsNothing);
    },
  );
}
