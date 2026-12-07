import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/shared_workspace.dart';
import '../models/shared_session_id.dart';
import '../models/access_history.dart';
import 'account_auth_service.dart';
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
}

abstract interface class SharedWorkspaceIdentity {
  String? get accountId;
  Object get sessionToken;
}

abstract interface class AccessHistoryReader {
  Future<List<AccessHistoryEvent>> accessHistory(SharedSessionId id);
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
