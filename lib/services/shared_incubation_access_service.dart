import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/shared_incubation_access_models.dart';
import 'account_auth_service.dart';
import 'shared_workspace_request_guard.dart';

/// Transport wrapper for the approved shared-incubator-access RPCs.
///
/// The service never decides authorization locally: it only maps provider
/// errors to safe failures and parses the jsonb payloads. Ownership, the
/// five-monitor limit and result approval authority stay server-enforced.
class SharedIncubationAccessService {
  SharedIncubationAccessService(this._client, {AccountAuthenticator? auth})
    : _guard = auth == null ? null : SharedWorkspaceRequestGuard(auth);

  final SupabaseClient _client;
  final SharedWorkspaceRequestGuard? _guard;

  void dispose() => _guard?.dispose();

  /// Read from the already-defined, session-scoped result table and its RLS.
  /// No global result/telemetry fallback when the read is unavailable.
  Future<IncubationResultSummary?> latestResult(int sessionId) async {
    try {
      final rows = await _client
          .from('incubation_results')
          .select()
          .eq('session_id', sessionId)
          .order('submitted_at', ascending: false)
          .limit(1);
      return rows.isEmpty
          ? null
          : _read<IncubationResultSummary>(
              rows.first,
              SharedAccessResponseParser.parseResult,
            );
    } catch (error) {
      throw SharedAccessResponseParser.exceptionForError(error);
    }
  }

  /// Existing membership table, protected by recipient/owner RLS. No guessed
  /// discovery RPC: if that schema is unavailable the caller gets a safe error.
  Future<List<IncubationMember>> listMyInvitations() async {
    try {
      final user = _client.auth.currentUser;
      final email = user?.email?.trim().toLowerCase();
      if (user == null || user.isAnonymous) {
        throw const SharedAccessException(SharedAccessFailure.notAuthenticated);
      }
      if (user.emailConfirmedAt == null || email == null || email.isEmpty) {
        throw const SharedAccessException(SharedAccessFailure.emailNotVerified);
      }
      final rows = await _client
          .from('incubation_memberships')
          .select()
          .eq('invitee_email', email)
          .eq('role', 'monitor')
          .inFilter('status', ['pending', 'active'])
          .order('invited_at', ascending: false);
      if (_client.auth.currentUser?.id != user.id) {
        throw const SharedAccessException(SharedAccessFailure.notAuthenticated);
      }
      return _read<List<IncubationMember>>(
        rows,
        SharedAccessResponseParser.parseMembers,
      );
    } catch (error) {
      throw SharedAccessResponseParser.exceptionForError(error);
    }
  }

  /// Owner-only: invite [email] to monitor [sessionId].
  Future<IncubationMember> inviteMonitor({
    required int sessionId,
    required String email,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isValidEmail(normalizedEmail)) {
      throw const SharedAccessException(SharedAccessFailure.invalidEmail);
    }
    final response = await _invoke('shared_invite_monitor', {
      'p_session_id': sessionId,
      'p_email': normalizedEmail,
    });
    return _read(response, SharedAccessResponseParser.parseMember);
  }

  /// Owner or active monitor: owner plus monitor memberships for a batch.
  Future<AccessList> listAccess({required int sessionId}) async {
    final response = await _invoke('shared_list_access', {
      'p_session_id': sessionId,
    });
    return _read(response, SharedAccessResponseParser.parseAccessList);
  }

  /// Owner-only: revoke a monitor membership immediately.
  ///
  /// Returns the updated membership when the server includes it; a successful
  /// revocation without a member payload still returns null rather than
  /// fabricating a record.
  Future<IncubationMember?> revokeMonitor({
    required String membershipId,
  }) async {
    final response = await _invoke('shared_revoke_monitor', {
      'p_membership_id': membershipId,
    });
    return _read(response, SharedAccessResponseParser.tryParseMember);
  }

  /// Invitee-only: accept a pending invitation and activate the membership.
  Future<IncubationMember> acceptInvitation({
    required String membershipId,
  }) async {
    final response = await _invoke('shared_accept_invitation', {
      'p_membership_id': membershipId,
    });
    return _read(response, SharedAccessResponseParser.parseMember);
  }

  /// Record a provisional hatch result. Only the owner's later review makes it
  /// final; a negative count is refused before any request is sent.
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) async {
    if (eggsHatched < 0) {
      throw const SharedAccessException(SharedAccessFailure.invalidQuantity);
    }
    final response = await _invoke('shared_submit_result', {
      'p_session_id': sessionId,
      'p_eggs_hatched': eggsHatched,
    });
    return _read(response, SharedAccessResponseParser.parseResult);
  }

  /// Owner-only: approve or return a monitor-submitted result.
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    final response = await _invoke('shared_review_result', {
      'p_result_id': resultId,
      'p_approve': approve,
      'p_note': (trimmedNote == null || trimmedNote.isEmpty)
          ? null
          : trimmedNote,
    });
    return _read(response, SharedAccessResponseParser.parseResult);
  }

  /// Notifications addressed to the signed-in recipient.
  Future<List<IncubationNotification>> listNotifications({
    int limit = 20,
  }) async {
    final response = await _invoke('shared_list_notifications', {
      'p_limit': limit,
    });
    return _read(response, SharedAccessResponseParser.parseNotifications);
  }

  /// Change one notification's persistent action state.
  Future<IncubationNotification?> markNotification({
    required String notificationId,
    required NotificationState state,
  }) async {
    final response = await _invoke('shared_mark_notification', {
      'p_notification_id': notificationId,
      'p_state': state.wireValue,
    });
    return _read(response, SharedAccessResponseParser.tryParseNotification);
  }

  Future<Object?> _invoke(
    String function,
    Map<String, Object?> parameters,
  ) async {
    try {
      Future<Object?> request() async =>
          await _client.rpc(function, params: parameters);
      final result = _guard == null
          ? await request()
          : await _guard.read(request);
      return result;
    } on SharedAccessException {
      rethrow;
    } catch (error) {
      throw SharedAccessResponseParser.exceptionForError(error);
    }
  }

  T _read<T>(Object? response, T Function(Object?) parser) {
    try {
      return parser(response);
    } on SharedAccessException {
      rethrow;
    } on FormatException {
      // A malformed server payload must not crash the UI or leak SQL text.
      throw const SharedAccessException(SharedAccessFailure.unavailable);
    } catch (_) {
      throw const SharedAccessException(SharedAccessFailure.unavailable);
    }
  }
}

/// Defensive parsers for the jsonb envelopes returned by the shared-access
/// RPCs. Kept static and client-free so tests can exercise them without a
/// network connection.
abstract final class SharedAccessResponseParser {
  /// Parse one membership, unwrapping `member`, `membership` or `data`.
  static IncubationMember parseMember(Object? response) {
    throwIfFailure(response);
    final map = _asMap(response);
    if (map == null) {
      throw const FormatException('Member response must be an object.');
    }
    final nested =
        _asMap(map['member']) ??
        _asMap(map['membership']) ??
        _asMap(map['data']);
    return IncubationMember.fromJson(nested ?? map);
  }

  /// Parse a membership when present, or null for a payload-less success.
  static IncubationMember? tryParseMember(Object? response) {
    throwIfFailure(response);
    final map = _asMap(response);
    if (map == null) return null;
    final nested =
        _asMap(map['member']) ??
        _asMap(map['membership']) ??
        _asMap(map['data']);
    final candidate = nested ?? map;
    final hasId =
        candidate.containsKey('membership_id') || candidate.containsKey('id');
    return hasId ? IncubationMember.fromJson(candidate) : null;
  }

  /// Parse a list of memberships from a list or an `access`/`members` wrapper.
  static List<IncubationMember> parseMembers(Object? response) {
    throwIfFailure(response);
    if (response is List) {
      return List<IncubationMember>.unmodifiable(
        response.map((raw) => IncubationMember.fromJson(_requireMap(raw))),
      );
    }
    final map = _asMap(response);
    if (map == null) {
      throw const FormatException(
        'Members response must be an object or list.',
      );
    }
    final nestedAccess = _asMap(map['access']);
    if (nestedAccess != null) return parseMembers(nestedAccess);
    for (final key in const ['members', 'items']) {
      final raw = map[key];
      if (raw is List) {
        return List<IncubationMember>.unmodifiable(
          raw.map((item) => IncubationMember.fromJson(_requireMap(item))),
        );
      }
    }
    final data = map['data'];
    if (data is List) {
      return List<IncubationMember>.unmodifiable(
        data.map((item) => IncubationMember.fromJson(_requireMap(item))),
      );
    }
    if (data is Map) return parseMembers(data);
    return List<IncubationMember>.unmodifiable([
      IncubationMember.fromJson(map),
    ]);
  }

  /// Parse the owner/member list returned by `shared_list_access`.
  static AccessList parseAccessList(Object? response) {
    throwIfFailure(response);
    if (response is List) {
      return _accessListFromMembers(response, null);
    }
    final map = _asMap(response);
    if (map == null) {
      throw const FormatException(
        'Access list response must be an object or list.',
      );
    }
    final nestedAccess = _asMap(map['access']);
    if (nestedAccess != null) {
      return _accessListFromMembers(
        _membersFromEnvelope(nestedAccess),
        nestedAccess,
      );
    }
    final data = map['data'];
    if (data is Map &&
        !map.containsKey('members') &&
        !map.containsKey('owner_user_id')) {
      return parseAccessList(data);
    }
    return _accessListFromMembers(_membersFromEnvelope(map), map);
  }

  /// Parse one hatch result, unwrapping `result` or `data`.
  static IncubationResultSummary parseResult(Object? response) {
    throwIfFailure(response);
    final map = _asMap(response);
    if (map == null) {
      throw const FormatException('Result response must be an object.');
    }
    final nested =
        _asMap(map['result']) ??
        _asMap(map['incubation_result']) ??
        _asMap(map['data']);
    return IncubationResultSummary.fromJson(nested ?? map);
  }

  /// Parse a result list from a list or a `results`/`data` wrapper.
  static List<IncubationResultSummary> parseResults(Object? response) {
    throwIfFailure(response);
    if (response is List) {
      return List<IncubationResultSummary>.unmodifiable(
        response.map(
          (raw) => IncubationResultSummary.fromJson(_requireMap(raw)),
        ),
      );
    }
    final map = _asMap(response);
    if (map == null) {
      throw const FormatException(
        'Results response must be an object or list.',
      );
    }
    for (final key in const ['results', 'items']) {
      final raw = map[key];
      if (raw is List) {
        return List<IncubationResultSummary>.unmodifiable(
          raw.map(
            (item) => IncubationResultSummary.fromJson(_requireMap(item)),
          ),
        );
      }
    }
    final data = map['data'];
    if (data is List) {
      return List<IncubationResultSummary>.unmodifiable(
        data.map((item) => IncubationResultSummary.fromJson(_requireMap(item))),
      );
    }
    if (data is Map) return parseResults(data);
    return List<IncubationResultSummary>.unmodifiable([
      IncubationResultSummary.fromJson(map),
    ]);
  }

  /// Parse one notification, unwrapping `notification` or `data`.
  static IncubationNotification parseNotification(Object? response) {
    throwIfFailure(response);
    final map = _asMap(response);
    if (map == null) {
      throw const FormatException('Notification response must be an object.');
    }
    final nested = _asMap(map['notification']) ?? _asMap(map['data']);
    return IncubationNotification.fromJson(nested ?? map);
  }

  /// Parse a notification when present, or null for a payload-less success.
  static IncubationNotification? tryParseNotification(Object? response) {
    throwIfFailure(response);
    final map = _asMap(response);
    if (map == null) return null;
    final nested = _asMap(map['notification']) ?? _asMap(map['data']);
    final candidate = nested ?? map;
    final hasId =
        candidate.containsKey('notification_id') || candidate.containsKey('id');
    return hasId ? IncubationNotification.fromJson(candidate) : null;
  }

  /// Parse a notification list from a list or a `notifications`/`data` wrapper.
  static List<IncubationNotification> parseNotifications(Object? response) {
    throwIfFailure(response);
    if (response is List) {
      return List<IncubationNotification>.unmodifiable(
        response.map(
          (raw) => IncubationNotification.fromJson(_requireMap(raw)),
        ),
      );
    }
    final map = _asMap(response);
    if (map == null) {
      throw const FormatException(
        'Notifications response must be an object or list.',
      );
    }
    for (final key in const ['notifications', 'items']) {
      final raw = map[key];
      if (raw is List) {
        return List<IncubationNotification>.unmodifiable(
          raw.map((item) => IncubationNotification.fromJson(_requireMap(item))),
        );
      }
    }
    final data = map['data'];
    if (data is List) {
      return List<IncubationNotification>.unmodifiable(
        data.map((item) => IncubationNotification.fromJson(_requireMap(item))),
      );
    }
    if (data is Map) return parseNotifications(data);
    return List<IncubationNotification>.unmodifiable([
      IncubationNotification.fromJson(map),
    ]);
  }

  /// True when the envelope explicitly reports a failure.
  static bool isFailure(Object? response) {
    final map = _asMap(response);
    if (map == null) return false;
    if (_asBool(map['ok']) == true) return false;
    if (_asBool(map['ok']) == false) return true;
    if (_asBool(map['success']) == false) return true;

    final status = _asString(map['status'])?.toLowerCase();
    if (status == 'error' || status == 'failed' || status == 'failure') {
      return true;
    }

    final error = map['error'];
    if (error != null && error != false) return true;

    final code = failureCode(map);
    return code != null && _failureForText(code) != null;
  }

  /// The server error code carried by a failure envelope, when available.
  static String? failureCode(Object? response) {
    final map = _asMap(response);
    if (map == null) return null;
    final direct = _asString(map['code']) ?? _asString(map['error_code']);
    if (direct != null) return direct;

    final error = map['error'];
    if (error is Map) {
      final nested = _asMap(error);
      final nestedCode =
          _asString(nested?['code']) ??
          _asString(nested?['error_code']) ??
          _asString(nested?['message']);
      if (nestedCode != null) return nestedCode;
    }
    if (error is String) return error;

    if (_asBool(map['ok']) == false) {
      return _asString(map['message']);
    }
    return null;
  }

  /// Throw a safe [SharedAccessException] for a failure envelope.
  static void throwIfFailure(Object? response) {
    if (!isFailure(response)) return;
    throw exceptionForCode(failureCode(response));
  }

  /// Map a server error code (or a message containing one) to a safe failure.
  static SharedAccessException exceptionForCode(String? code) {
    return SharedAccessException(
      _failureForText(code ?? '') ?? SharedAccessFailure.rejected,
    );
  }

  /// Map any provider/network error to a safe failure without leaking text.
  static SharedAccessException exceptionForError(Object error) {
    if (error is SharedAccessException) return error;
    if (error is PostgrestException) {
      if (_isMissingEndpoint(error)) {
        return const SharedAccessException(SharedAccessFailure.unavailable);
      }
      final failure = _failureForText('${error.code ?? ''} ${error.message}');
      return SharedAccessException(failure ?? SharedAccessFailure.rejected);
    }
    if (error is AuthRetryableFetchException) {
      return const SharedAccessException(SharedAccessFailure.unavailable);
    }
    if (error is AuthException) {
      final failure = _failureForText(
        '${error.code ?? ''} ${error.statusCode ?? ''} ${error.message}',
      );
      if (failure != null) return SharedAccessException(failure);
      return switch (error.statusCode) {
        '401' => const SharedAccessException(
          SharedAccessFailure.notAuthenticated,
        ),
        '403' => const SharedAccessException(SharedAccessFailure.notAuthorized),
        '500' ||
        '502' ||
        '503' ||
        '504' => const SharedAccessException(SharedAccessFailure.unavailable),
        _ => const SharedAccessException(SharedAccessFailure.rejected),
      };
    }
    // Socket, timeout and other transport failures are retryable/unavailable.
    return const SharedAccessException(SharedAccessFailure.unavailable);
  }

  static Map<String, dynamic> _requireMap(Object? value) {
    final map = _asMap(value);
    if (map == null) {
      throw const FormatException('Expected a JSON object.');
    }
    return map;
  }

  static List<dynamic> _membersFromEnvelope(Map<String, dynamic> map) {
    final raw = map['members'] ?? map['items'] ?? map['data'];
    if (raw is List) return raw;
    return const <dynamic>[];
  }

  static AccessList _accessListFromMembers(
    List<dynamic> rawMembers,
    Map<String, dynamic>? envelope,
  ) {
    final ownerUserId =
        _asString(envelope?['owner_user_id']) ??
        _asString(envelope?['ownerUserId']);
    final ownerRedacted =
        _asBool(envelope?['owner_user_id_redacted']) == true ||
        _asBool(envelope?['ownerUserIdRedacted']) == true;

    // Reuse one parsing rule for declared counts. `monitor_count` is the
    // active-plus-pending slot count the server enforces (D37). AccessList
    // decides whether an absent owner id is a deliberate redaction or a
    // malformed payload.
    return AccessList.fromJson({
      'owner_user_id': ?ownerUserId,
      if (ownerRedacted) 'owner_user_id_redacted': true,
      'members': rawMembers,
      for (final key in const [
        'monitor_count',
        'active_monitor_count',
        'monitor_limit',
      ])
        if (envelope != null && envelope[key] != null) key: envelope[key],
    });
  }

  /// True when the provider reports that the called function/route is absent,
  /// which the UI must present as "not available yet" rather than a retryable
  /// rejection. This is a transport fact, not a client-side permission check.
  static bool _isMissingEndpoint(PostgrestException error) {
    final code = error.code?.trim();
    if (code == 'PGRST202' || code == '404') return true;
    final text = error.message.toLowerCase();
    return text.contains('could not find the function') ||
        text.contains('schema cache') ||
        text.contains('function not found') ||
        (text.contains('function') &&
            (text.contains('does not exist') || text.contains('not found')));
  }

  static SharedAccessFailure? _failureForText(String raw) {
    final text = raw.trim().toLowerCase();
    if (text.isEmpty) return null;

    if (text.contains('not_authenticated') ||
        text.contains('not authenticated') ||
        text.contains('unauthenticated') ||
        text.contains('pgrst301') ||
        text.contains('jwt expired') ||
        text.contains('session_not_found')) {
      return SharedAccessFailure.notAuthenticated;
    }
    if (text.contains('not_authorized') ||
        text.contains('not authorized') ||
        text.contains('permission denied') ||
        text.contains('insufficient_privilege') ||
        text.contains('42501')) {
      return SharedAccessFailure.notAuthorized;
    }
    if (text.contains('monitor_limit_reached') ||
        text.contains('monitor limit') ||
        text.contains('maximum of 5') ||
        text.contains('too many monitors')) {
      return SharedAccessFailure.monitorLimitReached;
    }
    if (text.contains('invitation_expired') ||
        text.contains('invitation expired') ||
        text.contains('invite expired')) {
      return SharedAccessFailure.invitationExpired;
    }
    if (text.contains('email_not_verified') ||
        text.contains('email not verified') ||
        text.contains('email_not_confirmed') ||
        text.contains('email not confirmed') ||
        text.contains('unverified')) {
      return SharedAccessFailure.emailNotVerified;
    }
    if (text.contains('open_result_exists') ||
        text.contains('open result') ||
        text.contains('already pending') ||
        text.contains('result already')) {
      return SharedAccessFailure.openResultExists;
    }
    if (text.contains('invalid_quantity') ||
        text.contains('invalid quantity') ||
        (text.contains('eggs_hatched') &&
            (text.contains('check') ||
                text.contains('range') ||
                text.contains('out of')))) {
      return SharedAccessFailure.invalidQuantity;
    }
    if (text.contains('invalid_email') || text.contains('invalid email')) {
      return SharedAccessFailure.invalidEmail;
    }
    return null;
  }
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, child) => MapEntry(key.toString(), child));
  }
  return null;
}

String? _asString(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return null;
}

bool? _asBool(Object? value) {
  if (value is bool) return value;
  if (value is String) {
    return switch (value.trim().toLowerCase()) {
      'true' => true,
      'false' => false,
      _ => null,
    };
  }
  return null;
}
