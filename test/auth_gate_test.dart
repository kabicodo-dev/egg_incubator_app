import 'dart:async';

import 'package:egg_incubator_app/screens/auth/account_access_screen.dart';
import 'package:egg_incubator_app/screens/startup/auth_gate.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:egg_incubator_app/app.dart';
import 'package:egg_incubator_app/screens/auth/account_sign_out_button.dart';

/// Local fake of the account port. No provider, token or network use.
class _FakeAuthenticator
    implements AccountAuthenticator, AccountSessionIdentity {
  _FakeAuthenticator(this._status);

  AccountAuthStatus _status;
  final _controller = StreamController<AccountAuthStatus>.broadcast();
  final List<String> calls = [];
  String identity = 'farmer-one';

  @override
  String? get accountIdentity =>
      _status == AccountAuthStatus.signedIn ? identity : null;

  void emit(AccountAuthStatus status) {
    _status = status;
    _controller.add(status);
  }

  @override
  AccountAuthStatus get status => _status;

  @override
  Stream<AccountAuthStatus> get statusChanges => _controller.stream;

  @override
  Future<AccountAuthStatus> signIn({
    required String email,
    required String password,
  }) async {
    calls.add('signIn');
    emit(AccountAuthStatus.signedIn);
    return _status;
  }

  @override
  Future<AccountAuthStatus> signUp({
    required String email,
    required String password,
  }) async {
    calls.add('signUp');
    emit(AccountAuthStatus.verificationRequired);
    return _status;
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    emit(AccountAuthStatus.signedOut);
  }

  Future<void> close() => _controller.close();
}

Widget _wrap(_FakeAuthenticator auth) => MaterialApp(
  home: AuthGate(
    authenticator: auth,
    child: const Scaffold(body: Text('APP WORKSPACE')),
  ),
);

void main() {
  testWidgets('public landing Skip reaches the production gate', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedOut);
    addTearDown(auth.close);
    await tester.pumpWidget(SmartHatchApp(authenticator: auth));
    await tester.pumpAndSettle();
    expect(find.byType(AccountAccessScreen), findsNothing);
    expect(auth.calls, isEmpty);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountAccessScreen), findsOneWidget);
    expect(auth.calls, isEmpty);
  });

  testWidgets('Get Started also reaches the gate, not workspace', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedOut);
    addTearDown(auth.close);
    await tester.pumpWidget(SmartHatchApp(authenticator: auth));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountAccessScreen), findsOneWidget);
  });

  testWidgets('missing authenticator cannot bypass account access', (
    tester,
  ) async {
    await tester.pumpWidget(const SmartHatchApp());
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Account service unavailable.'), findsOneWidget);
  });

  testWidgets('session loss destroys private routes and root dialogs', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedIn);
    addTearDown(auth.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          authenticator: auth,
          child: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (context) => Scaffold(
                      body: TextButton(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => const AlertDialog(
                            content: Text('PRIVATE DIALOG'),
                          ),
                        ),
                        child: const Text('PRIVATE DETAIL'),
                      ),
                    ),
                  ),
                ),
                child: const Text('Open detail'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open detail'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PRIVATE DETAIL'));
    await tester.pumpAndSettle();
    auth.emit(AccountAuthStatus.signedOut);
    await tester.pumpAndSettle();
    expect(find.text('PRIVATE DIALOG'), findsNothing);
    expect(find.text('PRIVATE DETAIL'), findsNothing);
    expect(find.byType(AccountAccessScreen), findsOneWidget);
    auth.emit(AccountAuthStatus.signedIn);
    await tester.pumpAndSettle();
    expect(find.text('Open detail'), findsOneWidget);
    expect(find.text('PRIVATE DETAIL'), findsNothing);
  });

  testWidgets('direct account switch discards the previous route stack', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedIn);
    addTearDown(auth.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          authenticator: auth,
          child: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        const Scaffold(body: Text('FIRST ACCOUNT RECORD')),
                  ),
                ),
                child: const Text('Workspace'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Workspace'));
    await tester.pumpAndSettle();
    auth.identity = 'farmer-two';
    auth.emit(AccountAuthStatus.signedIn);
    await tester.pumpAndSettle();
    expect(find.text('FIRST ACCOUNT RECORD'), findsNothing);
    expect(find.text('Workspace'), findsOneWidget);
  });

  testWidgets('session stream errors fail closed without raw errors', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedIn);
    addTearDown(auth.close);
    await tester.pumpWidget(_wrap(auth));
    auth._controller.addError(Exception('sensitive provider details'));
    await tester.pumpAndSettle();
    expect(find.text('APP WORKSPACE'), findsNothing);
    expect(find.textContaining('sensitive'), findsNothing);
    expect(
      find.text('Account service unavailable. Reopen the app.'),
      findsOneWidget,
    );
  });

  testWidgets('logout requires confirmation and returns to account screen', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedIn);
    addTearDown(auth.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          authenticator: auth,
          child: const Scaffold(body: AccountSignOutButton()),
        ),
      ),
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.calls, isEmpty);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(auth.calls, ['signOut']);
    expect(find.byType(AccountAccessScreen), findsOneWidget);
  });

  testWidgets('a signed-out session sees the account screen, not the app', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedOut);
    addTearDown(auth.close);

    await tester.pumpWidget(_wrap(auth));
    await tester.pumpAndSettle();

    expect(find.byType(AccountAccessScreen), findsOneWidget);
    expect(find.text('APP WORKSPACE'), findsNothing);
    expect(auth.calls, isEmpty);
  });

  testWidgets('an already verified session opens the app directly', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedIn);
    addTearDown(auth.close);

    await tester.pumpWidget(_wrap(auth));
    await tester.pumpAndSettle();

    expect(find.text('APP WORKSPACE'), findsOneWidget);
    expect(find.byType(AccountAccessScreen), findsNothing);
  });

  testWidgets('signing in moves from the gate into the app', (tester) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedOut);
    addTearDown(auth.close);

    await tester.pumpWidget(_wrap(auth));
    await tester.pumpAndSettle();
    expect(find.byType(AccountAccessScreen), findsOneWidget);

    auth.emit(AccountAuthStatus.signedIn);
    await tester.pumpAndSettle();

    expect(find.text('APP WORKSPACE'), findsOneWidget);
    expect(find.byType(AccountAccessScreen), findsNothing);
  });

  testWidgets('an unverified account stays at the gate', (tester) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.verificationRequired);
    addTearDown(auth.close);

    await tester.pumpWidget(_wrap(auth));
    await tester.pumpAndSettle();

    expect(find.byType(AccountAccessScreen), findsOneWidget);
    expect(find.text('APP WORKSPACE'), findsNothing);
  });

  testWidgets('signing out returns to the gate', (tester) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedIn);
    addTearDown(auth.close);

    await tester.pumpWidget(_wrap(auth));
    await tester.pumpAndSettle();
    expect(find.text('APP WORKSPACE'), findsOneWidget);

    await auth.signOut();
    await tester.pumpAndSettle();

    expect(find.byType(AccountAccessScreen), findsOneWidget);
    expect(find.text('APP WORKSPACE'), findsNothing);
  });

  testWidgets('disposing the gate cancels its session subscription', (
    tester,
  ) async {
    final auth = _FakeAuthenticator(AccountAuthStatus.signedOut);

    await tester.pumpWidget(_wrap(auth));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));

    // Emitting after disposal must not throw or rebuild a dead tree.
    auth.emit(AccountAuthStatus.signedIn);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await auth.close();
  });
}
