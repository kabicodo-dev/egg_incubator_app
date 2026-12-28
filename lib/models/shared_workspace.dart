import 'incubation_settings.dart';
import 'shared_session_id.dart';

/// Exact local-v1 read contract shared with the website. Not an authority grant.
class SharedWorkspace {
  const SharedWorkspace({
    required this.accountId,
    required this.canManageOwned,
    required this.sessions,
    this.invitations = const [],
  });

  final String accountId;
  final bool canManageOwned;
  final List<SharedWorkspaceSession> sessions;
  final List<SharedWorkspaceInvitation> invitations;

  factory SharedWorkspace.parse(Object? value, {required String accountId}) {
    final data = _object(value);
    final account = _object(data['account']);
    final caps = _object(data['capabilities']);
    if (data['api_version'] is! int ||
        data['api_version'] != 1 ||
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
      invitations: List.unmodifiable(
        (data['invitations'] as List).map(SharedWorkspaceInvitation.parse),
      ),
    );
  }
}

class SharedWorkspaceInvitation {
  const SharedWorkspaceInvitation({
    required this.id,
    required this.sessionId,
    required this.email,
    required this.status,
    required this.canAccept,
    required this.invitedAt,
    required this.expiresAt,
    this.acceptedAt,
  });
  final String id;
  final SharedSessionId sessionId;
  final String email;
  final String status;
  final bool canAccept;
  final DateTime invitedAt;
  final DateTime expiresAt;
  final DateTime? acceptedAt;

  factory SharedWorkspaceInvitation.parse(Object? raw) {
    final data = _object(raw);
    if (data['id'] is! String ||
        data['invitee_email'] is! String ||
        data['status'] is! String ||
        data['can_accept'] is! bool ||
        data['invited_at'] is! String ||
        data['expires_at'] is! String) {
      throw const FormatException('Invalid workspace invitation.');
    }
    return SharedWorkspaceInvitation(
      id: data['id'] as String,
      sessionId: SharedSessionId.parse(data['session_id']),
      email: data['invitee_email'] as String,
      status: data['status'] as String,
      canAccept: data['can_accept'] as bool,
      invitedAt: DateTime.parse(data['invited_at'] as String),
      expiresAt: DateTime.parse(data['expires_at'] as String),
      acceptedAt: data['accepted_at'] == null
          ? null
          : DateTime.parse(data['accepted_at'] as String),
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
    this.quantity = 0,
    this.hatched,
    this.storedStart,
    this.endDate,
    this.canSubmitResult = false,
    this.canReviewResult = false,
    this.canEditSettings = false,
    this.results = const [],
    this.settings,
  });
  final SharedSessionId id;
  final String species;
  final String status;
  final String role;
  final bool canManageAccess;
  final int quantity;
  final int? hatched;

  /// Original timezone-less legacy value, never a confirmed instant.
  final String? storedStart;
  final String? endDate;
  final bool canSubmitResult;
  final bool canReviewResult;

  /// Server-derived hint: this account may edit targets while the batch is
  /// Active. It is not authority; every save rechecks on the server.
  final bool canEditSettings;
  final List<SharedWorkspaceResult> results;
  final Map<String, dynamic>? settings;

  bool get waitingForOwner =>
      results.any((r) => r.status == 'pending_owner_confirmation');

  /// The complete five-field saved targets, or null when the row is absent or
  /// still uses the older three-field shape. Never filled with invented values.
  IncubationSettings? get incubationSettings {
    final row = settings;
    if (row == null) return null;
    try {
      return IncubationSettings.fromMap(row);
    } on FormatException {
      return null;
    }
  }

  factory SharedWorkspaceSession.parse(Object? value) {
    final data = _object(value);
    final caps = _object(data['capabilities']);
    final role = data['role'];
    final manage = caps['can_manage_access'];
    final id = SharedSessionId.parse(data['id']);
    final start = _object(data['start']);
    final telemetry = _object(data['telemetry']);
    final rawResults = data['results'];
    if ((role != 'owner' && role != 'monitor') ||
        manage is! bool ||
        manage != (role == 'owner') ||
        data['egg_quantity'] is! int ||
        (data['egg_quantity'] as int) < 0 ||
        (caps['can_review_result'] == true && role != 'owner') ||
        (data['eggs_hatched'] != null && data['eggs_hatched'] is! int) ||
        caps['can_submit_result'] is! bool ||
        caps['can_review_result'] is! bool ||
        start['storage_type'] != 'timestamp_without_time_zone' ||
        start['timezone'] != null ||
        start['provenance'] != 'legacy_session_start_date' ||
        start['confirmed_instant'] != null ||
        (start['value'] != null && start['value'] is! String) ||
        telemetry['available'] != false ||
        telemetry['reason'] != 'trusted_source_contract_unavailable' ||
        [
          'temperature',
          'humidity',
          'acquired_at',
          'turning',
        ].any((key) => telemetry[key] != null) ||
        rawResults is! List) {
      throw const FormatException('Invalid session scope.');
    }
    final results = rawResults.map((raw) {
      final result = _object(raw);
      if (SharedSessionId.parse(result['session_id']) != id ||
          !_uuid(result['id']) ||
          result['eggs_hatched'] is! int ||
          ![
            'pending_owner_confirmation',
            'approved',
            'returned',
          ].contains(result['status']) ||
          (result['eggs_hatched'] as int) < 0 ||
          (result['eggs_hatched'] as int) > (data['egg_quantity'] as int) ||
          !_uuid(result['submitted_by']) ||
          (result['reviewed_by'] != null && !_uuid(result['reviewed_by']))) {
        throw const FormatException('Invalid scoped result.');
      }
      return SharedWorkspaceResult(
        id: result['id'] as String,
        count: result['eggs_hatched'] as int,
        status: result['status'] as String,
        note: result['review_note'] as String?,
        submittedBy: result['submitted_by'] as String,
        submittedAt: _timestamp(result['submitted_at']),
        reviewedBy: result['reviewed_by'] as String?,
        reviewedAt: result['reviewed_at'] == null
            ? null
            : _timestamp(result['reviewed_at']),
      );
    }).toList();
    if (results.map((r) => r.id).toSet().length != results.length) {
      throw const FormatException('Duplicate scoped result.');
    }
    final settings = data['settings'] == null
        ? null
        : _object(data['settings']);
    if (settings != null &&
        SharedSessionId.parse(settings['session_id']) != id) {
      throw const FormatException('Invalid scoped settings.');
    }
    final editSettings = caps['can_edit_settings'];
    if (editSettings != null && editSettings is! bool) {
      throw const FormatException('Invalid settings capability.');
    }
    return SharedWorkspaceSession(
      id: id,
      species: data['egg_type'] is String ? data['egg_type'] as String : 'Eggs',
      status: data['status'] is String
          ? data['status'] as String
          : 'Status unavailable',
      role: role as String,
      canManageAccess: manage,
      quantity: data['egg_quantity'] as int,
      hatched: data['eggs_hatched'] as int?,
      storedStart: start['value'] as String?,
      endDate: data['end_date'] as String?,
      canSubmitResult: caps['can_submit_result'] as bool,
      canReviewResult: caps['can_review_result'] as bool,
      canEditSettings: editSettings == true,
      results: List.unmodifiable(results),
      settings: settings == null ? null : Map.unmodifiable(settings),
    );
  }
}

class SharedWorkspaceResult {
  const SharedWorkspaceResult({
    required this.id,
    required this.count,
    required this.status,
    this.note,
    required this.submittedBy,
    required this.submittedAt,
    this.reviewedBy,
    this.reviewedAt,
  });
  final String id;
  final int count;
  final String status;
  final String? note;
  final String submittedBy;
  final DateTime submittedAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;

  String get displayStatus => switch (status) {
    'pending_owner_confirmation' => 'Waiting for owner confirmation',
    'approved' => 'Approved',
    'returned' => 'Returned for correction',
    _ => 'Status unavailable',
  };
}

Map<String, dynamic> _object(Object? value) {
  if (value is! Map) throw const FormatException('Expected workspace object.');
  return Map<String, dynamic>.from(value);
}

bool _uuid(Object? value) =>
    value is String &&
    RegExp(
      r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);
DateTime _timestamp(Object? value) {
  if (value is! String || !RegExp(r'(?:Z|[+-]\d{2}:\d{2})$').hasMatch(value)) {
    throw const FormatException('Invalid result record time.');
  }
  return DateTime.parse(value);
}
