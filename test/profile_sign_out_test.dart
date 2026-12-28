import 'dart:async';

import 'package:egg_incubator_app/screens/auth/account_access_screen.dart';
import 'package:egg_incubator_app/screens/auth/account_sign_out_button.dart';
import 'package:egg_incubator_app/screens/profile/profile_screen.dart';
import 'package:egg_incubator_app/screens/startup/auth_gate.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/common/profile_option.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ProfileService extends SupabaseService {
  @override
  String? getDisplayName() => 'Kath';
}

/// Local session port only; no provider, network, records or hardware.
class _Authenticator implements AccountAuthenticator {
  final changes = StreamController<AccountAuthStatus>.broadcast();
  AccountAuthStatus _status = AccountAuthStatus.signedIn;
  int signOutCalls = 0;
  bool failSignOut = false;

  @override
  AccountAuthStatus get status => _status;

  @override
  Stream<AccountAuthStatus> get statusChanges => changes.stream;

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (failSignOut) throw StateError('private provider details');
    _status = AccountAuthStatus.signedOut;
    changes.add(_status);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _openProfile(
  WidgetTester tester,
  _Authenticator auth, {
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: AuthGate(
        authenticator: auth,
        child: ProfileScreen(service: _ProfileService()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollToSignOut(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(AccountSignOutButton));
  await tester.pumpAndSettle();
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('Sign out is last and reachable at 320px, text scale $scale', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final auth = _Authenticator();
      addTearDown(auth.changes.close);
      await _openProfile(tester, auth, textScale: scale);

      expect(find.byType(AccountSignOutButton), findsOneWidget);
      expect(find.text('Sign out').hitTestable(), findsNothing);
      final options = find.byType(ProfileOption);
      // Edit Profile, Account, Invitations, Shared access, Invite a monitor,
      // Notifications and App Version.
      expect(options, findsNWidgets(7));
      for (final option in options.evaluate()) {
        expect(
          tester.getBottomLeft(find.byWidget(option.widget)).dy,
          lessThan(tester.getTopLeft(find.byType(AccountSignOutButton)).dy),
        );
      }
      expect(tester.takeException(), isNull);

      await _scrollToSignOut(tester);
      expect(find.text('Sign out').hitTestable(), findsOneWidget);
      final button = find.widgetWithText(OutlinedButton, 'Sign out');
      final style = tester.widget<OutlinedButton>(button).style!;
      expect(style.foregroundColor!.resolve({}), AppColors.danger);
      expect(style.side!.resolve({})!.color, AppColors.danger);
      // Check rendered inheritance too: both icon and label must be red.
      final icon = find.descendant(
        of: button,
        matching: find.byIcon(Icons.logout),
      );
      expect(IconTheme.of(tester.element(icon)).color, AppColors.danger);
      expect(
        DefaultTextStyle.of(tester.element(find.text('Sign out'))).style.color,
        AppColors.danger,
      );
      expect(tester.takeException(), isNull);
      expect(auth.signOutCalls, 0);
    });
  }

  testWidgets(
    'bottom Sign out retains confirmation and clears private routes',
    (tester) async {
      final auth = _Authenticator();
      addTearDown(auth.changes.close);
      await _openProfile(tester, auth);
      await _scrollToSignOut(tester);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Saved records are kept.'), findsOneWidget);
      expect(
        find.textContaining('does not stop incubation or send commands.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(auth.signOutCalls, 0);
      expect(find.byType(ProfileScreen), findsOneWidget);

      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign out'));
      await tester.pumpAndSettle();
      expect(auth.signOutCalls, 1);
      expect(find.byType(AccountAccessScreen), findsOneWidget);
      expect(find.byType(ProfileScreen), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsNothing);
    },
  );

  testWidgets('failed bottom Sign out keeps the session and safe retry', (
    tester,
  ) async {
    final auth = _Authenticator()..failSignOut = true;
    addTearDown(auth.changes.close);
    await _openProfile(tester, auth);
    await _scrollToSignOut(tester);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign out'));
    await tester.pumpAndSettle();
    await _scrollToSignOut(tester);
    expect(find.text('Sign-out was not completed'), findsOneWidget);
    expect(find.textContaining('private provider details'), findsNothing);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(auth.status, AccountAuthStatus.signedIn);
    expect(find.text('Sign out').hitTestable(), findsOneWidget);
  });
}
