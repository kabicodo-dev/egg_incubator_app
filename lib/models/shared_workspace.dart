import 'shared_session_id.dart';

/// Exact local-v1 read contract shared with the website. Not an authority grant.
class SharedWorkspace {
  const SharedWorkspace({
    required this.accountId,
    required this.canManageOwned,
    required this.sessions,
  });

  final String accountId;
  final bool canManageOwned;
  final List<SharedWorkspaceSession> sessions;

  factory SharedWorkspace.parse(Object? value, {required String accountId}) {
    final data = _object(value);
    final account = _object(data['account']);
    final caps = _object(data['capabilities']);
    if (data['api_version'] != 1 ||
        account['user_id'] != accountId ||
        account['email_verified'] != true ||
        caps['application_admin'] != false ||
        caps['can_manage_all_farmers'] != false) {
      throw const FormatException('Invalid workspace account or capabilities.');
    }
    final raw = data['sessions'];
    if (raw is! List || data['invitations'] is! List) {
      throw const FormatException('Invalid workspace collections.');
    }
    final sessions = raw.map(SharedWorkspaceSession.parse).toList();
    final manage = caps['can_manage_owned_incubations'];
    if (manage is! bool ||
        caps['administration_available'] != manage ||
        manage != sessions.any((s) => s.role == 'owner') ||
        sessions.map((s) => s.id.value).toSet().length != sessions.length) {
      throw const FormatException('Invalid owned-incubation scope.');
    }
    return SharedWorkspace(
      accountId: accountId,
      canManageOwned: manage,
      sessions: List.unmodifiable(sessions),
    );
  }
}

class SharedWorkspaceSession {
  const SharedWorkspaceSession({
    required this.id,
    required this.species,
    required this.status,
    required this.role,
    required this.canManageAccess,
  });
  final SharedSessionId id;
  final String species;
  final String status;
  final String role;
  final bool canManageAccess;

  factory SharedWorkspaceSession.parse(Object? value) {
    final data = _object(value);
    final caps = _object(data['capabilities']);
    final role = data['role'];
    final manage = caps['can_manage_access'];
    if ((role != 'owner' && role != 'monitor') ||
        manage is! bool ||
        manage != (role == 'owner')) {
      throw const FormatException('Invalid session scope.');
    }
    return SharedWorkspaceSession(
      id: SharedSessionId.parse(data['id']),
      species: data['egg_type'] is String ? data['egg_type'] as String : 'Eggs',
      status: data['status'] is String
          ? data['status'] as String
          : 'Status unavailable',
      role: role as String,
      canManageAccess: manage,
    );
  }
}

Map<String, dynamic> _object(Object? value) {
  if (value is! Map) throw const FormatException('Expected workspace object.');
  return Map<String, dynamic>.from(value);
}
