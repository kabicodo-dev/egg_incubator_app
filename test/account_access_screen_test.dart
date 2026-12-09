import 'dart:async';

import 'package:egg_incubator_app/screens/auth/account_access_screen.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:egg_incubator_app/widgets/common/warm_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Local fake of the narrow account port. No provider, token or network use.
class _FakeAuthenticator implements AccountAuthenticator {
  _FakeAuthenticator({this.failure, this.pendingSignUp});

  final AccountAuthException? failure;
  final Completer<AccountAuthStatus>? pendingSignUp;

  final List<String> calls = [];
  final List<String> emails = [];

  @override
  AccountAuthStatus get status => AccountAuthStatus.signedOut;

  @override
  Stream<AccountAuthStatus> get statusChanges => const Stream.empty();

  @override
  Future<void> signOut() async {}

  @override
  Future<AccountAuthStatus> signIn({
    required String email,
    required String password,
  }) async {
    calls.add('signIn');
    emails.add(email);
    if (failure != null) throw failure!;
    return AccountAuthStatus.signedIn;
  }

  @override
  Future<AccountAuthStatus> signUp({
    required String email,
    required String password,
  }) async {
    calls.add('signUp');
    emails.add(email);
    if (failure != null) throw failure!;
    if (pendingSignUp != null) return pendingSignUp!.future;
    return AccountAuthStatus.verificationRequired;
  }
}

Future<void> _pump(
  WidgetTester tester,
  AccountAuthenticator authenticator, {
  VoidCallback? onSignedIn,
  double width = 390,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    MaterialApp(
      home: AccountAccessScreen(
        authenticator: authenticator,
        onSignedIn: onSignedIn,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fillAndSubmit(
  WidgetTester tester, {
  String email = 'farmer@example.invalid',
  String password = 'correct horse battery',
  String? confirm,
}) async {
  await tester.enterText(find.byKey(const Key('account-email')), email);
  await tester.enterText(find.byKey(const Key('account-password')), password);
  if (confirm != null) {
    await tester.enterText(find.byKey(const Key('account-confirm')), confirm);
  }
  await tester.tap(find.byKey(const Key('account-submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('root auth fills the screen without a reserved toolbar', (
    tester,
  ) async {
    await _pump(tester, _FakeAuthenticator());
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(
      tester.getRect(find.byType(WarmBackground)),
      const Rect.fromLTWH(0, 0, 390, 900),
    );
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).appBar, isNull);
  });

  testWidgets(
    'admin entry shares the one full-bleed account area, no separate title',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: AccountAccessScreen(
            authenticator: _FakeAuthenticator(),
            adminEntry: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // No toolbar strip and no "Admin sign in" heading: one account area.
      expect(find.byType(AppBar), findsNothing);
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).appBar, isNull);
      expect(find.text('Admin sign in'), findsNothing);
      expect(
        tester.getRect(find.byType(WarmBackground)),
        const Rect.fromLTWH(0, 0, 390, 900),
      );
      expect(find.text('Welcome back'), findsOneWidget);
      // The owner-assignment limit stays as body copy, not a heading.
      expect(
        find.textContaining(
          'Administration is limited to incubations assigned to you as owner',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('account-switch-mode')), findsNothing);
      // Same form, plus a small way back to the ordinary wording.
      expect(find.text('Not an admin? Sign in normally'), findsOneWidget);
      expect(find.byKey(const Key('account-submit')), findsOneWidget);
    },
  );

  testWidgets('small Admin link swaps this one form into admin wording', (
    tester,
  ) async {
    await _pump(tester, _FakeAuthenticator());
    final adminLink = find.byKey(const Key('account-admin-toggle'));
    final switchMode = find.byKey(const Key('account-switch-mode'));
    // Ordinary mode: one login column, no toolbar, no admin copy yet.
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Not an admin? Sign in normally'), findsNothing);
    expect(find.textContaining('Administration is limited'), findsNothing);
    expect(find.byKey(const Key('account-submit')), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    // The link sits below the account actions and above the reset action.
    expect(
      tester.getTopLeft(adminLink).dy,
      greaterThan(tester.getTopLeft(switchMode).dy),
    );
    expect(
      tester.getTopLeft(adminLink).dy,
      lessThan(
        tester
            .getTopLeft(
              find.widgetWithText(
                TextButton,
                'Reset sign-in on this device',
              ),
            )
            .dy,
      ),
    );

    await tester.ensureVisible(adminLink);
    await tester.pumpAndSettle();
    await tester.tap(adminLink);
    await tester.pumpAndSettle();

    // Admin wording in the same form: same screen, same submit, one form.
    expect(find.byType(AccountAccessScreen), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Admin sign in'), findsNothing);
    expect(
      find.textContaining(
        'Administration is limited to incubations assigned to you as owner',
      ),
      findsOneWidget,
    );
    expect(find.text('Not an admin? Sign in normally'), findsOneWidget);
    expect(find.byKey(const Key('account-switch-mode')), findsNothing);
    expect(find.byKey(const Key('account-submit')), findsOneWidget);
    expect(find.byKey(const Key('account-email')), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));

    await tester.ensureVisible(find.byKey(const Key('account-admin-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-admin-toggle')));
    await tester.pumpAndSettle();

    // Back to the ordinary wording, still one form.
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Not an admin? Sign in normally'), findsNothing);
    expect(find.textContaining('Administration is limited'), findsNothing);
    expect(find.byKey(const Key('account-switch-mode')), findsOneWidget);
    expect(find.byKey(const Key('account-email')), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets(
    'compact back stays safe and usable at 320px / 2x with keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final auth = _FakeAuthenticator();
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => AccountAccessScreen(authenticator: auth),
                  ),
                ),
                child: const Text('Landing'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Landing'));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(WarmBackground)),
        const Rect.fromLTWH(0, 0, 320, 640),
      );
      final back = find.byTooltip('Back');
      expect(tester.getTopLeft(back).dy, greaterThanOrEqualTo(24));
      expect(
        tester
            .getRect(back)
            .overlaps(tester.getRect(find.bySemanticsLabel('SmartHatch logo'))),
        isFalse,
      );
      for (var mode = 0; mode < 2; mode++) {
        expect(find.byType(AppBar), findsNothing);
        expect(back.hitTestable(), findsOneWidget);
        expect(find.bySemanticsLabel('Back'), findsOneWidget);
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('account-submit')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('account-submit')).hitTestable(),
          findsOneWidget,
        );
        expect(back.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Content scrolls in its own viewport below the fixed back row, so a
        // scrolled field can never end up underneath the control.
        expect(
          tester
              .getRect(back)
              .overlaps(tester.getRect(find.byType(SingleChildScrollView))),
          isFalse,
        );
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        if (mode == 0) {
          await tester.ensureVisible(
            find.byKey(const Key('account-switch-mode')),
          );
          await tester.tap(find.byKey(const Key('account-switch-mode')));
          await tester.pumpAndSettle();
        }
      }
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('Landing'), findsOneWidget);
      expect(auth.calls, isEmpty);
      semantics.dispose();
    },
  );

  testWidgets(
    'signs in with trimmed email and confirms without claiming access',
    (tester) async {
      final auth = _FakeAuthenticator();
      var signedInCalls = 0;
      await _pump(tester, auth, onSignedIn: () => signedInCalls++);

      await _fillAndSubmit(tester, email: '  farmer@example.invalid  ');

      expect(auth.calls, ['signIn']);
      expect(auth.emails.single, '  farmer@example.invalid  ');
      expect(signedInCalls, 1);
      expect(find.text('Signed in'), findsOneWidget);
      expect(find.textContaining('team assigns them'), findsOneWidget);
      // Signing in must not imply a running or connected incubator.
      final notice = tester
          .widget<FarmerNoticeCard>(find.byType(FarmerNoticeCard))
          .notice;
      expect(notice.message, isNot(contains('running')));
      expect(notice.message, isNot(contains('connected')));
      expect(
        find.textContaining('Signing in does not start incubation'),
        findsNothing,
      );
    },
  );

  testWidgets('ordinary auth hides Account title and footer but keeps back', (
    tester,
  ) async {
    final auth = _FakeAuthenticator();
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => AccountAccessScreen(authenticator: auth),
                ),
              ),
              child: const Text('Landing'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Landing'));
    await tester.pumpAndSettle();
    for (var mode = 0; mode < 2; mode++) {
      expect(find.byType(AppBar), findsNothing);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).last).appBar,
        isNull,
      );
      expect(find.text('Account'), findsNothing);
      expect(find.textContaining('Signing in does not'), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      if (mode == 0) {
        await tester.ensureVisible(
          find.byKey(const Key('account-switch-mode')),
        );
        await tester.tap(find.byKey(const Key('account-switch-mode')));
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Landing'), findsOneWidget);
    expect(auth.calls, isEmpty);
    semantics.dispose();
  });

  testWidgets('signup eyes are independent with accessible action labels', (
    tester,
  ) async {
    final auth = _FakeAuthenticator();
    await _pump(tester, auth);
    final semantics = tester.ensureSemantics();
    await tester.tap(find.byKey(const Key('account-switch-mode')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Show confirm password'));
    await tester.pumpAndSettle();
    bool obscured(String key) =>
        tester.widget<TextField>(find.byKey(Key(key))).obscureText;
    expect(obscured('account-password'), isTrue);
    expect(obscured('account-confirm'), isTrue);
    expect(
      tester
          .getSemantics(find.byTooltip('Show confirm password'))
          .getSemanticsData()
          .tooltip,
      'Show confirm password',
    );
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(obscured('account-password'), isFalse);
    expect(obscured('account-confirm'), isTrue);
    await tester.tap(find.byTooltip('Show confirm password'));
    await tester.pump();
    expect(obscured('account-password'), isFalse);
    expect(obscured('account-confirm'), isFalse);
    expect(
      tester
          .getSemantics(find.byTooltip('Hide confirm password'))
          .getSemanticsData()
          .tooltip,
      'Hide confirm password',
    );
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(obscured('account-password'), isTrue);
    expect(obscured('account-confirm'), isFalse);
    await tester.tap(find.byTooltip('Hide confirm password'));
    await tester.pump();
    expect(obscured('account-confirm'), isTrue);
    expect(auth.calls, isEmpty);
    semantics.dispose();
  });

  testWidgets('both eyes are disabled during signup submission', (
    tester,
  ) async {
    final pending = Completer<AccountAuthStatus>();
    final auth = _FakeAuthenticator(pendingSignUp: pending);
    await _pump(tester, auth);
    await tester.tap(find.byKey(const Key('account-switch-mode')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('account-password')),
      'correct horse battery',
    );
    await tester.enterText(
      find.byKey(const Key('account-confirm')),
      'correct horse battery',
    );
    await tester.ensureVisible(find.byKey(const Key('account-submit')));
    await tester.tap(find.byKey(const Key('account-submit')));
    await tester.pump();
    for (final key in ['account-password', 'account-confirm']) {
      final field = tester.widget<TextField>(find.byKey(Key(key)));
      final button = field.decoration!.suffixIcon! as IconButton;
      expect(button.onPressed, isNull);
      expect(field.enabled, isFalse);
      expect(field.obscureText, isTrue);
    }
    expect(auth.calls, ['signUp']);
    pending.complete(AccountAuthStatus.verificationRequired);
    await tester.pumpAndSettle();
    expect(find.text('Verify your email'), findsOneWidget);
    for (final key in ['account-password', 'account-confirm']) {
      final field = tester.widget<TextField>(find.byKey(Key(key)));
      expect(field.enabled, isTrue);
      expect(field.obscureText, isTrue);
      expect(
        (field.decoration!.suffixIcon! as IconButton).onPressed,
        isNotNull,
      );
    }
  });

  testWidgets('sign-up requires matching confirmation before any request', (
    tester,
  ) async {
    final auth = _FakeAuthenticator();
    await _pump(tester, auth);
    await tester.tap(find.byKey(const Key('account-switch-mode')));
    await tester.pumpAndSettle();

    await _fillAndSubmit(
      tester,
      password: 'correct horse battery',
      confirm: 'different password',
    );

    expect(auth.calls, isEmpty);
    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('sign-up shows the verification step and does not sign in', (
    tester,
  ) async {
    final auth = _FakeAuthenticator();
    var signedInCalls = 0;
    await _pump(tester, auth, onSignedIn: () => signedInCalls++);
    await tester.tap(find.byKey(const Key('account-switch-mode')));
    await tester.pumpAndSettle();

    await _fillAndSubmit(tester, confirm: 'correct horse battery');

    expect(auth.calls, ['signUp']);
    expect(signedInCalls, 0);
    expect(find.text('Verify your email'), findsOneWidget);
  });

  testWidgets(
    'provider failure shows safe wording and never echoes the password',
    (tester) async {
      final auth = _FakeAuthenticator(
        failure: const AccountAuthException(AccountAuthFailure.rejected),
      );
      await _pump(tester, auth);

      await _fillAndSubmit(tester, password: 'secret-value-123');

      expect(find.text('Sign-in was not completed'), findsOneWidget);
      expect(
        find.text(
          'We could not complete that request. Check your details and try again.',
        ),
        findsOneWidget,
      );
      // The typed value stays in its own obscured field; no notice repeats it.
      expect(
        find.descendant(
          of: find.byType(FarmerNoticeCard),
          matching: find.textContaining('secret-value-123'),
        ),
        findsNothing,
      );
    },
  );
  testWidgets('unavailable service keeps the farmer informed', (tester) async {
    final auth = _FakeAuthenticator(
      failure: const AccountAuthException(AccountAuthFailure.unavailable),
    );
    await _pump(tester, auth);

    await _fillAndSubmit(tester);

    expect(
      find.text('The account service is unavailable. Please try again later.'),
      findsOneWidget,
    );
  });

  for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (390.0, 1.0)]) {
    testWidgets('sign-up form renders without overflow at $width / $scale x', (
      tester,
    ) async {
      final auth = _FakeAuthenticator();
      await _pump(tester, auth, width: width, scale: scale);
      await tester.ensureVisible(find.byKey(const Key('account-switch-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-switch-mode')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Create account'), findsOneWidget);
      expect(find.byKey(const Key('account-confirm')), findsOneWidget);
    });
  }
}
