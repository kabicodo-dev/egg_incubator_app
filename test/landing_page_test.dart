import 'package:egg_incubator_app/screens/onboarding/landing_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The public onboarding flow must not expose a second, admin-only sign-in
/// entry: every account entry goes through the one account area.
void main() {
  testWidgets('onboarding keeps one account entry and no Admin sign in link', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    var adminOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LandingPage(
          workspaceBuilder: (_) => const Text('Account area'),
          adminWorkspaceBuilder: (_) {
            adminOpened++;
            return const Text('Admin area');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Admin sign in'), findsNothing);
    expect(find.text('Skip'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.text('Account area'), findsOneWidget);
    expect(find.text('Admin area'), findsNothing);
    expect(adminOpened, 0);
  });
}
