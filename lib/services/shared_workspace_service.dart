import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/shared_workspace.dart';
import '../models/shared_session_id.dart';
import 'account_auth_service.dart';
import 'shared_workspace_request_guard.dart';

abstract interface class SharedWorkspaceReader {
  SupabaseClient get client;
  Future<SharedWorkspace> load();
  Future<SharedWorkspaceSession> session(SharedSessionId id);
  void dispose();
}

/// Reads on the same client/session used by Auth. Never creates another client.
class SharedWorkspaceService implements SharedWorkspaceReader {
  SharedWorkspaceService(this.client, this.auth)
    : _guard = SharedWorkspaceRequestGuard(auth);

  @override
  final SupabaseClient client;
  final AccountAuthenticator auth;
  final SharedWorkspaceRequestGuard _guard;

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
        if (raw is! Map || raw['api_version'] != 1) {
          throw const SharedWorkspaceUnavailable();
        }
        final result = SharedWorkspaceSession.parse(raw['session']);
        if (result.id != id) throw const SharedWorkspaceUnavailable();
        return result;
      });

  @override
  void dispose() => _guard.dispose();
}
