import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_auth_service.dart';

/// A safe failure with no provider response, account identity or credentials.
class SharedWorkspaceUnavailable implements Exception {
  const SharedWorkspaceUnavailable({this.transient = false});

  /// True only for a short-lived auth/transport condition that is worth one
  /// automatic retry. A real account change is never transient.
  final bool transient;

  @override
  String toString() =>
      'Your incubation workspace is unavailable. Sign in again.';
}

/// The shared-workspace RPC is absent from this backend deployment.
///
/// [code] keeps the PostgREST reason classifiable without exposing any provider
/// payload. Home/History may read the same account-scoped rows through the
/// legacy service after any failed workspace read, but that fallback never
/// widens access: the same client and the server's RLS still apply.
class WorkspaceRpcMissing implements Exception {
  const WorkspaceRpcMissing([this.code]);

  final String? code;

  @override
  String toString() => 'The shared workspace is not available on this server.';
}

/// Binds asynchronous shared reads to one verified local account session.
///
/// Server authorization is still required for every RPC. No role, ownership or
/// admin capability is derived from local Auth metadata. Only a real account
/// change (a different user id or a sign-out) invalidates pending responses;
/// a token refresh for the same account does not.
final class SharedWorkspaceRequestGuard {
  SharedWorkspaceRequestGuard(this._auth) {
    // Bind to the account present now. A duplicate current-status snapshot or
    // a TOKEN_REFRESHED event keeps this identity, so it must not invalidate an
    // in-flight read.
    _lastAccount = _account;
    _subscription = _auth.statusChanges.listen(
      (status) {
        final account = status == AccountAuthStatus.signedIn ? _account : null;
        if (account == _lastAccount) return;
        _lastAccount = account;
        _generation++;
      },
      onError: (Object error, StackTrace stack) => _invalidate(),
      onDone: _invalidate,
    );
  }

  final AccountAuthenticator _auth;
  StreamSubscription<AccountAuthStatus>? _subscription;
  String? _lastAccount;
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
        throw _staleRead(account);
      }
      return response;
    } catch (error) {
      // A session change always wins over any provider/transport detail.
      if (_account != account || _generation != generation) {
        throw _staleRead(account);
      }
      if (error is PostgrestException && _isMissingRpc(error)) {
        throw WorkspaceRpcMissing(error.code);
      }
      // Never surface stale-account/provider payloads through error messages.
      throw SharedWorkspaceUnavailable(
        transient: isTransientWorkspaceFailure(error),
      );
    }
  }

  /// The response is discarded either way. A same-account re-bind (for example
  /// an expiry event followed by a token refresh) is worth one retry; a
  /// different user or a signed-out session is not.
  SharedWorkspaceUnavailable _staleRead(String? account) {
    final current = _account;
    return SharedWorkspaceUnavailable(
      transient: current != null && current == account,
    );
  }

  /// Only a genuinely absent RPC is classified as missing. Every other
  /// provider failure stays unavailable so the caller cannot mistake it for a
  /// supported fallback.
  static bool _isMissingRpc(PostgrestException error) {
    final code = error.code?.trim();
    if (code == 'PGRST202' || code == '404') return true;
    return error.message.toLowerCase().contains('could not find the function');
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

/// Classifies a provider/transport failure as a short-lived condition worth
/// one automatic retry. It never changes authorization: the retry still uses
/// the same session and server policy. No provider payload is retained.
bool isTransientWorkspaceFailure(Object? error) {
  if (error is SharedWorkspaceUnavailable) return error.transient;
  if (error is WorkspaceRpcMissing) return false;
  if (error is AuthRetryableFetchException) return true;
  if (error is TimeoutException) return true;
  if (error is AuthException) {
    final status = int.tryParse(error.statusCode ?? '');
    return status == null || status >= 500;
  }
  if (error is PostgrestException) {
    // Permission/ownership and missing-function responses carry a code. A
    // code-less PostgREST failure is a transport/server availability
    // transition, so one short retry is safe.
    final code = error.code?.trim();
    return code == null || code.isEmpty;
  }
  return false;
}
