import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/incubation_settings.dart';
import '../models/shared_workspace.dart';
import '../models/shared_session_id.dart';
import '../models/access_history.dart';
import 'account_auth_service.dart';
import 'incubation_settings_port.dart';
import 'shared_workspace_request_guard.dart';

abstract interface class SharedWorkspaceReader {
  SupabaseClient get client;
  Future<SharedWorkspace> load();
  Future<SharedWorkspaceSession> session(SharedSessionId id);
  void dispose();
}

abstract interface class SharedSessionActions {
  Future<String> submit(SharedSessionId id, int count);
  Future<void> review(String resultId, {required bool approve, String? note});

  /// Saves the five targets for this exact batch. The server rechecks owner
  /// access and Active state; [reason] is mandatory and stored with the audit
  /// entry. The caller must verify the readback itself.
  Future<void> saveSettings(
    SharedSessionId id,
    IncubationSettings settings,
    String reason,
  );
}

abstract interface class SharedWorkspaceIdentity {
  String? get accountId;
  Object get sessionToken;
}

abstract interface class AccessHistoryReader {
  Future<List<AccessHistoryEvent>> accessHistory(SharedSessionId id);
}

/// Adapter that gives the owner settings editor the same guarded reads and
/// server-authorized writes the shared session already uses.
class SharedSessionSettingsPort implements IncubationSettingsPort {
  SharedSessionSettingsPort({required this.reader, required this.actions});

  final SharedWorkspaceReader reader;
  final SharedSessionActions actions;

  SharedSessionId? _exactId(Object sessionId) {
    if (sessionId is SharedSessionId) return sessionId;
    if (sessionId is int && sessionId > 0) {
      return SharedSessionId.parse('$sessionId');
    }
    if (sessionId is String && RegExp(r'^[0-9]+$').hasMatch(sessionId.trim())) {
      return SharedSessionId.parse(sessionId.trim());
    }
    return null;
  }

  @override
  Future<IncubationSettings?> getBatchSettings(Object sessionId) async {
    final id = _exactId(sessionId);
    if (id == null) return null;
    final session = await reader.session(id);
    return session.incubationSettings;
  }

  @override
  Future<void> saveBatchSettings({
    required Object sessionId,
    required IncubationSettings settings,
    required String reason,
  }) async {
    final id = _exactId(sessionId);
    if (id == null) {
      throw ArgumentError.value(sessionId, 'sessionId', 'Invalid batch');
    }
    await actions.saveSettings(id, settings, reason);
  }
}

/// Reads on the same client/session used by Auth. Never creates another client.
class SharedWorkspaceService
    implements
        SharedWorkspaceReader,
        SharedSessionActions,
        SharedWorkspaceIdentity,
        AccessHistoryReader {
  SharedWorkspaceService(this.client, this.auth)
    : _guard = SharedWorkspaceRequestGuard(auth);

  @override
  final SupabaseClient client;
  final AccountAuthenticator auth;
  final SharedWorkspaceRequestGuard _guard;
  @override
  String? get accountId => auth is AccountSessionIdentity
      ? (auth as AccountSessionIdentity).accountIdentity
      : null;
  @override
  Object get sessionToken => _guard.sessionToken;

  @override
  Future<List<AccessHistoryEvent>> accessHistory(SharedSessionId id) =>
      _guard.read(
        () async => parseAccessHistory(
          await client.rpc(
            'shared_list_access_history',
            params: {'p_session_id': id.value},
          ),
          id,
        ),
      );

  @override
  Future<String> submit(SharedSessionId id, int count) => _guard.read(() async {
    if (count < 0) throw const SharedWorkspaceUnavailable();
    final raw = await client.rpc(
      'shared_submit_result',
      params: {'p_session_id': id.value, 'p_eggs_hatched': count},
    );
    // Older mutations may return numeric session IDs. Never use those as an
    // identity source. The caller verifies this UUID/count using exact reads.
    if (raw is! Map ||
        raw['result'] is! Map ||
        raw['result']['id'] is! String) {
      throw const SharedWorkspaceUnavailable();
    }
    return raw['result']['id'] as String;
  });

  @override
  Future<void> review(String resultId, {required bool approve, String? note}) =>
      _guard.read(() async {
        await client.rpc(
          'shared_review_result',
          params: {
            'p_result_id': resultId,
            'p_approve': approve,
            'p_note': note,
          },
        );
      });

  @override
  Future<void> saveSettings(
    SharedSessionId id,
    IncubationSettings settings,
    String reason,
  ) async {
    final problem = settings.validate();
    if (problem != null) throw ArgumentError(problem);
    final note = reason.trim();
    if (note.length < IncubationSettings.minReasonLength ||
        note.length > IncubationSettings.maxReasonLength) {
      throw ArgumentError(
        'Enter a reason from ${IncubationSettings.minReasonLength} to '
        '${IncubationSettings.maxReasonLength} characters.',
      );
    }
    await _guard.read(() async {
      await client.rpc(
        'shared_save_batch_settings',
        params: {
          'p_session_id': id.value,
          ...settings.toSaveParams(),
          'p_reason': note,
        },
      );
    });
  }

  @override
  Future<SharedWorkspace> load() => _guard.read(() async {
    final identity = auth is AccountSessionIdentity
        ? (auth as AccountSessionIdentity).accountIdentity
        : null;
    if (identity == null) throw const SharedWorkspaceUnavailable();
    final data = await client.rpc('shared_get_workspace');
    return SharedWorkspace.parse(data, accountId: identity);
  });

  @override
  Future<SharedWorkspaceSession> session(SharedSessionId id) =>
      _guard.read(() async {
        final raw = await client.rpc(
          'shared_get_session',
          params: {'p_session_id': id.value},
        );
        if (raw is! Map ||
            raw['api_version'] is! int ||
            raw['api_version'] != 1) {
          throw const SharedWorkspaceUnavailable();
        }
        final result = SharedWorkspaceSession.parse(raw['session']);
        if (result.id != id) throw const SharedWorkspaceUnavailable();
        return result;
      });

  @override
  void dispose() => _guard.dispose();
}
