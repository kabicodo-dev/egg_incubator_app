import 'dart:async';

import 'account_auth_service.dart';

/// A safe failure with no provider response, account identity or credentials.
class SharedWorkspaceUnavailable implements Exception {
  const SharedWorkspaceUnavailable();

  @override
  String toString() =>
      'Your incubation workspace is unavailable. Sign in again.';
}

/// Binds asynchronous shared reads to one verified local account session.
///
/// Server authorization is still required for every RPC. No role, ownership or
/// admin capability is derived from local Auth metadata. A session event
/// invalidates pending responses even when the same account signs back in.
final class SharedWorkspaceRequestGuard {
  SharedWorkspaceRequestGuard(this._auth) {
    final initialStatus = _auth.status;
    final initialAccount = _account;
    var firstEvent = true;
    _subscription = _auth.statusChanges.listen(
      (status) {
        // AccountAuthService starts each subscription with a current snapshot,
        // not a new session. Do not reject the first read for that snapshot.
        final initialSnapshot =
            firstEvent && status == initialStatus && _account == initialAccount;
        firstEvent = false;
        if (!initialSnapshot) _generation++;
      },
      onError: (Object error, StackTrace stack) => _invalidate(),
      onDone: _invalidate,
    );
  }

  final AccountAuthenticator _auth;
  StreamSubscription<AccountAuthStatus>? _subscription;
  int _generation = 0;
  bool _closed = false;
  Object get sessionToken => (_generation, _account, _closed);

  String? get _account {
    final auth = _auth;
    if (_closed ||
        auth.status != AccountAuthStatus.signedIn ||
        auth is! AccountSessionIdentity) {
      return null;
    }
    final identity = (auth as AccountSessionIdentity).accountIdentity;
    return identity == null || identity.isEmpty ? null : identity;
  }

  /// Check before calling the server and again before exposing/parsing its
  /// response. Callers must not cache a rejected response or fall back globally.
  Future<T> read<T>(Future<T> Function() request) async {
    final account = _account;
    final generation = _generation;
    if (account == null) throw const SharedWorkspaceUnavailable();
    try {
      final response = await request();
      if (_account != account || _generation != generation) {
        throw const SharedWorkspaceUnavailable();
      }
      return response;
    } catch (_) {
      // Never surface stale-account/provider payloads through error messages.
      throw const SharedWorkspaceUnavailable();
    }
  }

  void _invalidate() {
    _generation++;
    _closed = true;
  }

  void dispose() {
    _invalidate();
    _subscription?.cancel();
    _subscription = null;
  }
}
