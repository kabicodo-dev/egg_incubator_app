import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Authentication only: this never grants record, admin or controller access.
enum AccountAuthStatus { signedOut, verificationRequired, signedIn }

enum AccountAuthFailure {
  invalidInput,
  verificationRequired,
  rejected,
  unavailable,
}

/// Safe UI feedback without exposing provider responses, passwords or tokens.
class AccountAuthException implements Exception {
  const AccountAuthException(this.failure);

  final AccountAuthFailure failure;

  String get message => switch (failure) {
    AccountAuthFailure.invalidInput =>
      'Enter a valid email address and your password.',
    AccountAuthFailure.verificationRequired =>
      'Verify your email before signing in.',
    AccountAuthFailure.rejected =>
      'We could not complete that request. Check your details and try again.',
    AccountAuthFailure.unavailable =>
      'The account service is unavailable. Please try again later.',
  };

  @override
  String toString() => message;
}

/// The account operations the sign-in UI may call.
///
/// Screens depend on this narrow port so widget tests can exercise the flow
/// without a provider client, tokens or network access. It grants no record,
/// admin or controller access.
abstract interface class AccountAuthenticator {
  AccountAuthStatus get status;

  /// Emits whenever the local session changes, including sign-out.
  Stream<AccountAuthStatus> get statusChanges;

  Future<AccountAuthStatus> signUp({
    required String email,
    required String password,
  });

  Future<AccountAuthStatus> signIn({
    required String email,
    required String password,
  });

  /// Ends the local session. This is not a hardware or batch action.
  Future<void> signOut();
}

/// Optional identity evidence lets the gate discard state on account changes,
/// even if both consecutive sessions are verified.
abstract interface class AccountSessionIdentity {
  String? get accountIdentity;
}

/// Optional explicit binding for record readers. A bare GoTrue client used by
/// isolated account forms does not silently borrow the global Supabase client.
abstract interface class AccountBackendClient {
  SupabaseClient? get accountClient;
}

/// UI-independent implementation of the approved email/password account flow.
///
/// Inject `Supabase.instance.client.auth` after approved environment setup.
/// The caller owns the client, persistence and subscription lifecycle. This
/// service neither signs in anonymously nor assigns records.
/// Hosted email confirmation, redirect configuration, RLS and Android callbacks
/// still require separate environment/integration verification.
class AccountAuthService
    implements
        AccountAuthenticator,
        AccountSessionIdentity,
        AccountBackendClient {
  AccountAuthService(this._auth) : accountClient = null;
  AccountAuthService.forClient(SupabaseClient client)
    : _auth = client.auth,
      accountClient = client;

  @override
  final SupabaseClient? accountClient;

  final GoTrueClient _auth;
  bool _requestPending = false;
  final _sessionObservers = <void Function()>{};

  /// Local session changes only; never a server authorization signal.
  @override
  Stream<AccountAuthStatus> get statusChanges => Stream.multi((controller) {
    Timer? expiry;
    void emit() {
      expiry?.cancel();
      controller.add(status);
      final expiresAt = _auth.currentSession?.expiresAt;
      if (expiresAt != null && status == AccountAuthStatus.signedIn) {
        final remaining = DateTime.fromMillisecondsSinceEpoch(
          expiresAt * 1000,
        ).difference(DateTime.now());
        expiry = Timer(
          remaining.isNegative ? Duration.zero : remaining,
          () => controller.add(status),
        );
      }
    }

    _sessionObservers.add(emit);
    final subscription = _auth.onAuthStateChange.listen(
      (_) => emit(),
      onError: (Object error, StackTrace stack) {
        expiry?.cancel();
        controller.addError(
          const AccountAuthException(AccountAuthFailure.unavailable),
        );
      },
    );
    emit();
    controller.onCancel = () {
      _sessionObservers.remove(emit);
      expiry?.cancel();
      return subscription.cancel();
    };
  });

  @override
  String? get accountIdentity => status == AccountAuthStatus.signedIn
      ? _auth.currentSession?.user.id
      : null;

  @override
  Future<void> signOut() async {
    if (_requestPending) {
      throw const AccountAuthException(AccountAuthFailure.rejected);
    }
    _requestPending = true;
    try {
      // Local scope does not revoke other devices. The SDK removes local
      // credentials before attempting remote token revocation.
      await _auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      throw const AccountAuthException(AccountAuthFailure.unavailable);
    } finally {
      _requestPending = false;
      // The SDK clears its in-memory session before deleting persisted PKCE
      // state. If storage fails before its signedOut event, still close the
      // workspace rather than retaining private screens with no valid session.
      for (final observer in _sessionObservers.toList()) {
        observer();
      }
    }
  }

  /// Local session evidence only, not a server authorization or hardware gate.
  @override
  AccountAuthStatus get status {
    final session = _auth.currentSession;
    final user = session?.user;
    if (session == null ||
        session.expiresAt == null ||
        session.isExpired ||
        user == null ||
        user.isAnonymous) {
      return AccountAuthStatus.signedOut;
    }
    if (user.email == null || user.email!.trim().isEmpty) {
      return AccountAuthStatus.signedOut;
    }
    return user.emailConfirmedAt?.isNotEmpty == true
        ? AccountAuthStatus.signedIn
        : AccountAuthStatus.verificationRequired;
  }

  /// No client-selected role, incubator assignment or account conversion.
  /// An existing session must be explicitly handled before creating an account.
  @override
  Future<AccountAuthStatus> signUp({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = _validate(email, password);
    if (_requestPending || _auth.currentSession != null) {
      throw const AccountAuthException(AccountAuthFailure.rejected);
    }
    _requestPending = true;
    try {
      final response = await _auth.signUp(
        email: normalizedEmail,
        password: password,
      );
      if (response.user == null) {
        throw const AccountAuthException(AccountAuthFailure.unavailable);
      }
      // A signup response alone is never a verified signed-in session. The
      // provider may return an obfuscated user for an existing email address.
      return status == AccountAuthStatus.signedIn
          ? AccountAuthStatus.signedIn
          : AccountAuthStatus.verificationRequired;
    } on AuthException catch (error) {
      throw _safeFailure(error);
    } on AccountAuthException {
      rethrow;
    } catch (_) {
      throw const AccountAuthException(AccountAuthFailure.unavailable);
    } finally {
      _requestPending = false;
    }
  }

  @override
  Future<AccountAuthStatus> signIn({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = _validate(email, password);
    // Account switches need an explicit protected-logout flow first. Do not
    // silently replace an anonymous or another user's existing session.
    if (_requestPending || _auth.currentSession != null) {
      throw const AccountAuthException(AccountAuthFailure.rejected);
    }
    _requestPending = true;
    try {
      await _auth.signInWithPassword(
        email: normalizedEmail,
        password: password,
      );
      final result = status;
      if (result == AccountAuthStatus.verificationRequired) {
        throw const AccountAuthException(
          AccountAuthFailure.verificationRequired,
        );
      }
      if (result != AccountAuthStatus.signedIn) {
        throw const AccountAuthException(AccountAuthFailure.unavailable);
      }
      return result;
    } on AuthException catch (error) {
      throw _safeFailure(error);
    } on AccountAuthException {
      rethrow;
    } catch (_) {
      throw const AccountAuthException(AccountAuthFailure.unavailable);
    } finally {
      _requestPending = false;
    }
  }

  static String _validate(String email, String password) {
    final normalizedEmail = email.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(normalizedEmail) ||
        password.isEmpty) {
      throw const AccountAuthException(AccountAuthFailure.invalidInput);
    }
    // Passwords are not trimmed, logged, retained or assigned a guessed policy.
    // Actual strength/rate limits are enforced by the configured provider.
    return normalizedEmail;
  }

  static AccountAuthException _safeFailure(AuthException error) {
    if (error.code == 'email_not_confirmed') {
      return const AccountAuthException(
        AccountAuthFailure.verificationRequired,
      );
    }
    final statusCode = int.tryParse(error.statusCode ?? '');
    if (error is AuthRetryableFetchException ||
        statusCode == null ||
        statusCode >= 500) {
      return const AccountAuthException(AccountAuthFailure.unavailable);
    }
    return const AccountAuthException(AccountAuthFailure.rejected);
  }
}
