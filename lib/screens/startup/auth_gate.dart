import 'dart:async';

import 'package:flutter/material.dart';
import 'package:egg_incubator_app/screens/auth/account_access_screen.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';

/// Requires a verified account before the app's records are reachable.
///
/// The public landing page stays outside this gate. Signing in is a local
/// session change only: it never starts incubation, assigns records or connects
/// to hardware, and a role or assignment is still enforced by the server.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.authenticator,
    required this.child,
    this.adminEntry = false,
  });

  final AccountAuthenticator authenticator;
  final bool adminEntry;

  /// Shown only when the local session is a verified, non-anonymous account.
  final Widget child;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  AccountAuthStatus _status = AccountAuthStatus.signedOut;
  StreamSubscription<AccountAuthStatus>? _subscription;
  String? _identity;
  int _generation = 0;
  bool _failed = false;

  void _refresh({bool failed = false}) {
    if (!mounted) return;
    final status = failed
        ? AccountAuthStatus.signedOut
        : widget.authenticator.status;
    final auth = widget.authenticator;
    final identity = auth is AccountSessionIdentity
        ? (auth as AccountSessionIdentity).accountIdentity
        : null;
    final changed = status != _status || identity != _identity || failed;
    if (changed) {
      // Flutter dialogs default to the root navigator. Remove those overlays
      // too, so an account change cannot leave private content above the gate.
      final gateRoute = ModalRoute.of(context);
      final root = Navigator.of(context, rootNavigator: true);
      if (gateRoute != null &&
          identical(gateRoute.navigator, root) &&
          !gateRoute.isCurrent) {
        root.popUntil((route) => route == gateRoute);
      }
    }
    setState(() {
      if (changed) _generation++;
      _status = status;
      _identity = identity;
      _failed = failed;
    });
  }

  void _subscribe() {
    _status = widget.authenticator.status;
    final auth = widget.authenticator;
    _identity = auth is AccountSessionIdentity
        ? (auth as AccountSessionIdentity).accountIdentity
        : null;
    _failed = false;
    _subscription = widget.authenticator.statusChanges.listen(
      (_) => _refresh(),
      onError: (Object error, StackTrace stack) => _refresh(failed: true),
      onDone: () => _refresh(failed: true),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscribe();
  }

  @override
  void didUpdateWidget(AuthGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.authenticator, widget.authenticator)) {
      _subscription?.cancel();
      _generation++;
      _subscribe();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_failed) _refresh();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Scaffold(
        body: Center(
          child: Text('Account service unavailable. Reopen the app.'),
        ),
      );
    }
    if (_status == AccountAuthStatus.signedIn) {
      // Every private pushed route lives below this gate. Losing the session or
      // changing account destroys the entire stack, not just its first screen.
      return AccountSessionScope(
        authenticator: widget.authenticator,
        child: _AccountNavigator(
          key: ValueKey(_generation),
          child: widget.child,
        ),
      );
    }
    return AccountAccessScreen(
      authenticator: widget.authenticator,
      adminEntry: widget.adminEntry,
    );
  }
}

class AccountSessionScope extends InheritedWidget {
  const AccountSessionScope({
    super.key,
    required this.authenticator,
    required super.child,
  });

  final AccountAuthenticator authenticator;

  static AccountAuthenticator? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AccountSessionScope>()
      ?.authenticator;

  @override
  bool updateShouldNotify(AccountSessionScope oldWidget) =>
      !identical(authenticator, oldWidget.authenticator);
}

class _AccountNavigator extends StatefulWidget {
  const _AccountNavigator({super.key, required this.child});
  final Widget child;

  @override
  State<_AccountNavigator> createState() => _AccountNavigatorState();
}

class _AccountNavigatorState extends State<_AccountNavigator> {
  final _key = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => NavigatorPopHandler<Object?>(
    onPopWithResult: (result) => _key.currentState?.pop(result),
    child: Navigator(
      key: _key,
      onGenerateRoute: (_) =>
          MaterialPageRoute<void>(builder: (_) => widget.child),
    ),
  );
}
