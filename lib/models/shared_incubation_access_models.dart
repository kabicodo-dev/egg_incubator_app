/// Shared incubator access: roles, membership, results and notifications.
///
/// These are local presentation models for the approved v0.2 shared-access
/// agreement. They carry no credentials and grant no access by themselves;
/// ownership, role and result authority remain server-enforced.
library;

import 'shared_session_id.dart';

/// Who may act on an incubator batch.
enum AccessRole {
  owner,
  monitor;

  /// Wire value used by the shared-access RPCs.
  String get wireValue => switch (this) {
    AccessRole.owner => 'owner',
    AccessRole.monitor => 'monitor',
  };

  /// Unknown roles fall back to the least-privileged role, never owner.
  static AccessRole fromWire(Object? value) {
    return switch (_normalizeToken(value)) {
      'owner' => AccessRole.owner,
      _ => AccessRole.monitor,
    };
  }
}

/// Lifecycle of an invitation/membership row.
enum MembershipStatus {
  pending,
  active,
  revoked,
  declined,
  expired;

  String get wireValue => switch (this) {
    MembershipStatus.pending => 'pending',
    MembershipStatus.active => 'active',
    MembershipStatus.revoked => 'revoked',
    MembershipStatus.declined => 'declined',
    MembershipStatus.expired => 'expired',
  };

  /// Unknown or missing statuses are treated as expired: no new access.
  static MembershipStatus fromWire(Object? value) {
    return switch (_normalizeToken(value)) {
      'pending' => MembershipStatus.pending,
      'active' || 'accepted' => MembershipStatus.active,
      'revoked' || 'cancelled' => MembershipStatus.revoked,
      'declined' || 'rejected' => MembershipStatus.declined,
      _ => MembershipStatus.expired,
    };
  }
}

/// Owner-confirmation lifecycle of a hatch result.
enum ResultStatus {
  pendingOwnerConfirmation,
  approved,
  returned;

  String get wireValue => switch (this) {
    ResultStatus.pendingOwnerConfirmation => 'pending_owner_confirmation',
    ResultStatus.approved => 'approved',
    ResultStatus.returned => 'returned',
  };

  /// Unknown or missing statuses are never treated as approved.
  static ResultStatus fromWire(Object? value) {
    return switch (_normalizeToken(value)) {
      'approved' => ResultStatus.approved,
      'returned' || 'rejected' => ResultStatus.returned,
      _ => ResultStatus.pendingOwnerConfirmation,
    };
  }
}

/// Persistent notification action state.
enum NotificationState {
  unread,
  read,
  actioned,
  dismissed;

  String get wireValue => switch (this) {
    NotificationState.unread => 'unread',
    NotificationState.read => 'read',
    NotificationState.actioned => 'actioned',
    NotificationState.dismissed => 'dismissed',
  };

  /// Unknown states stay unread so an actionable item is never hidden.
  static NotificationState fromWire(Object? value) {
    return switch (_normalizeToken(value)) {
      'read' => NotificationState.read,
      'actioned' => NotificationState.actioned,
      'dismissed' => NotificationState.dismissed,
      _ => NotificationState.unread,
    };
  }
}

/// The notification events defined by the shared-access agreement.
enum NotificationType {
  resultPending,
  resultApproved,
  resultReturned,
  invitation,
  invitationAccepted,
  accessRevoked,
  invitationExpired,
  unknown;

  String get wireValue => switch (this) {
    NotificationType.resultPending => 'result_pending',
    NotificationType.resultApproved => 'result_approved',
    NotificationType.resultReturned => 'result_returned',
    NotificationType.invitation => 'invitation',
    NotificationType.invitationAccepted => 'invitation_accepted',
    NotificationType.accessRevoked => 'access_revoked',
    NotificationType.invitationExpired => 'invitation_expired',
    NotificationType.unknown => 'unknown',
  };

  /// Unknown notification types are surfaced as [NotificationType.unknown].
  static NotificationType fromWire(Object? value) {
    return switch (_normalizeToken(value)) {
      'result_pending' ||
      'pending_owner_confirmation' ||
      'result_pending_confirmation' => NotificationType.resultPending,
      'result_approved' || 'approved' => NotificationType.resultApproved,
      'result_returned' || 'returned' => NotificationType.resultReturned,
      'invitation' || 'invite' => NotificationType.invitation,
      'invitation_accepted' ||
      'invite_accepted' => NotificationType.invitationAccepted,
      'access_revoked' || 'revoked' => NotificationType.accessRevoked,
      'invitation_expired' || 'expired' => NotificationType.invitationExpired,
      _ => NotificationType.unknown,
    };
  }
}

/// One membership row of an incubator, as returned by the access RPCs.
class IncubationMember {
  const IncubationMember({
    required this.membershipId,
    required this.email,
    required this.role,
    required this.status,
    this.userId,
    this.invitedAt,
    this.acceptedAt,
    this.expiresAt,
    this.sessionId,
    this.exactSessionId,
    this.canAccept,
    this.inviterRole,
    this.batchSpecies,
    this.batchEggQuantity,
  });

  final String membershipId;
  final String email;
  final String? userId;
  final AccessRole role;
  final MembershipStatus status;
  final DateTime? invitedAt;
  final DateTime? acceptedAt;
  final DateTime? expiresAt;
  final int? sessionId;
  final SharedSessionId? exactSessionId;
  final bool? canAccept;

  /// Role held by the account that created the invitation, when the server
  /// includes it. Null means unknown: the UI never invents an inviter.
  final AccessRole? inviterRole;

  /// Optional batch summary carried by discovery payloads. Pending invitations
  /// deliberately grant no session read, so these stay null in that case.
  final String? batchSpecies;
  final int? batchEggQuantity;

  bool get isExpired {
    if (status == MembershipStatus.expired) return true;
    if (status != MembershipStatus.pending) return false;
    // The server's `can_accept` is authoritative when it is present: it already
    // accounts for expiry. The local date is only a fallback.
    final serverAllows = canAccept;
    if (serverAllows != null) return !serverAllows;
    final expiry = expiresAt;
    return expiry != null && !expiry.isAfter(DateTime.now());
  }

  /// A pending invitation that the recipient may still accept.
  bool get isOpenInvitation => status == MembershipStatus.pending && !isExpired;

  factory IncubationMember.fromJson(Map<String, dynamic> json) {
    final inviterToken =
        json['inviter_role'] ?? json['invited_by_role'] ?? json['owner_role'];
    return IncubationMember(
      membershipId: _requiredString(json, const [
        'membership_id',
        'id',
      ], 'Membership'),
      email:
          _stringValue(json['email']) ??
          _stringValue(json['invitee_email']) ??
          '',
      userId: _stringValue(json['user_id']),
      role: AccessRole.fromWire(json['role']),
      status: MembershipStatus.fromWire(json['status']),
      invitedAt: _dateValue(json['invited_at']),
      acceptedAt: _dateValue(json['accepted_at']),
      expiresAt: _dateValue(json['expires_at']),
      exactSessionId: json['session_id'] is String
          ? SharedSessionId.parse(json['session_id'])
          : null,
      sessionId: json['session_id'] is String
          ? SharedSessionId.parse(json['session_id']).exactLegacyInt
          : json['session_id'] is int &&
                (json['session_id'] as int) > 0 &&
                (json['session_id'] as int) <= 9007199254740991
          ? json['session_id'] as int
          : null,
      canAccept: json['can_accept'] is bool ? json['can_accept'] as bool : null,
      inviterRole: _declaredRole(inviterToken),
      batchSpecies: _stringValue(json['egg_type']),
      batchEggQuantity: _intValue(json['egg_quantity']),
    );
  }
}

/// Owner plus the monitor memberships currently known for one batch.
class AccessList {
  const AccessList({
    this.ownerUserId,
    this.ownerUserIdRedacted = false,
    required this.members,
    required this.activeMonitorCount,
    this.monitorCount,
    this.monitorLimit = 5,
  });

  /// Owner account id, or null when the server withheld it.
  ///
  /// Null is a distinct "not provided" value, never an empty string or a
  /// guessed account. [ownerUserIdRedacted] records that the omission was
  /// deliberate (monitor view), so consumers must not treat it as a match.
  final String? ownerUserId;

  /// True when the payload deliberately withheld [ownerUserId].
  final bool ownerUserIdRedacted;

  final List<IncubationMember> members;

  /// True only when this payload carries a usable owner id and [userId] is that
  /// owner. A redacted or absent owner id is never a match and is never guessed.
  bool isOwnedBy(String? userId) {
    final owner = ownerUserId;
    if (ownerUserIdRedacted || owner == null) return false;
    final candidate = userId?.trim();
    if (candidate == null || candidate.isEmpty) return false;
    return owner == candidate;
  }

  /// Count of accepted/active monitor rows when the server or caller declares
  /// it. Used only as a fallback for [slotsUsed].
  final int activeMonitorCount;

  /// Server-declared monitor slots in use (`monitor_count`), which SHARE-01
  /// defines as unexpired pending invitations plus accepted active monitors.
  final int? monitorCount;

  final int monitorLimit;

  /// Slots the server enforces. Prefers the explicit combined count, then the
  /// member rows, then a declared active count. Never silently reports fewer
  /// occupied slots than the rows that are visible.
  int get slotsUsed {
    final declared = monitorCount;
    if (declared != null && declared >= 0) return declared;
    final openRows = members
        .where(
          (member) =>
              member.role == AccessRole.monitor &&
              (member.status == MembershipStatus.pending ||
                  member.status == MembershipStatus.active),
        )
        .length;
    if (openRows > 0) return openRows;
    return activeMonitorCount < 0 ? 0 : activeMonitorCount;
  }

  factory AccessList.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'] ?? json['items'] ?? const <dynamic>[];
    if (rawMembers is! List) {
      throw const FormatException('Access list members must be a list.');
    }

    final members = <IncubationMember>[];
    for (final raw in rawMembers) {
      final map = _asMap(raw);
      if (map == null) {
        throw const FormatException('Access list member must be an object.');
      }
      members.add(IncubationMember.fromJson(map));
    }

    final ownerRedacted =
        _flagValue(json['owner_user_id_redacted']) ||
        _flagValue(json['ownerUserIdRedacted']);
    // An explicit redaction always wins: a leaked id is never resurrected and a
    // withheld one is never guessed from member rows.
    var ownerUserId = ownerRedacted
        ? null
        : _stringValue(json['owner_user_id']) ??
              _stringValue(json['ownerUserId']);
    if (!ownerRedacted && ownerUserId == null) {
      // Legacy payloads may omit the top-level id but include an owner row.
      for (final member in members) {
        if (member.role == AccessRole.owner && member.userId != null) {
          ownerUserId = member.userId;
          break;
        }
      }
    }
    if (!ownerRedacted && ownerUserId == null) {
      throw const FormatException('Access list is missing owner_user_id.');
    }

    final computedActive = members
        .where(
          (member) =>
              member.role == AccessRole.monitor &&
              member.status == MembershipStatus.active,
        )
        .length;
    final declaredActive = _intValue(json['active_monitor_count']);
    final declaredOpen = _intValue(json['monitor_count']);
    final activeCount = declaredActive ?? computedActive;
    final declaredLimit = _intValue(json['monitor_limit']);

    return AccessList(
      ownerUserId: ownerUserId,
      ownerUserIdRedacted: ownerRedacted,
      members: List<IncubationMember>.unmodifiable(members),
      activeMonitorCount: activeCount < 0 ? 0 : activeCount,
      monitorCount: declaredOpen != null && declaredOpen >= 0
          ? declaredOpen
          : null,
      monitorLimit: declaredLimit != null && declaredLimit > 0
          ? declaredLimit
          : 5,
    );
  }
}

/// One hatch result submitted by the owner or a monitor.
class IncubationResultSummary {
  const IncubationResultSummary({
    required this.resultId,
    required this.sessionId,
    required this.submittedBy,
    required this.eggsHatched,
    required this.status,
    this.submittedAt,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote,
  });

  final String resultId;
  final int sessionId;
  final String submittedBy;
  final DateTime? submittedAt;
  final int eggsHatched;
  final ResultStatus status;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? reviewNote;

  factory IncubationResultSummary.fromJson(Map<String, dynamic> json) {
    final eggsHatched = _intValue(json['eggs_hatched']);
    if (eggsHatched == null) {
      throw const FormatException('Result is missing eggs_hatched.');
    }

    return IncubationResultSummary(
      resultId: _requiredString(json, const ['result_id', 'id'], 'Result'),
      sessionId: _requiredInt(json, const [
        'session_id',
        'incubator_session_id',
        'batch_id',
      ], 'Result'),
      submittedBy: _stringValue(json['submitted_by']) ?? '',
      submittedAt: _dateValue(json['submitted_at']),
      eggsHatched: eggsHatched,
      status: ResultStatus.fromWire(json['status']),
      reviewedBy: _stringValue(json['reviewed_by']),
      reviewedAt: _dateValue(json['reviewed_at']),
      reviewNote: _stringValue(json['review_note']),
    );
  }
}

/// One persistent, attributable notification.
class IncubationNotification {
  const IncubationNotification({
    required this.id,
    required this.type,
    required this.actionState,
    this.sessionId,
    this.exactSessionId,
    this.createdAt,
    this.payload = const <String, Object?>{},
  });

  final String id;
  final NotificationType type;
  final int? sessionId;
  final SharedSessionId? exactSessionId;
  final NotificationState actionState;
  final DateTime? createdAt;
  final Map<String, Object?> payload;
  bool get isResultNotification => const {
    NotificationType.resultPending,
    NotificationType.resultApproved,
    NotificationType.resultReturned,
  }.contains(type);
  String? get matchingResultId {
    final value = payload['result_id'];
    return value is String &&
            RegExp(
              r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$',
            ).hasMatch(value)
        ? value
        : null;
  }

  /// Membership the invitation notification refers to, when well formed.
  String? get matchingMembershipId {
    final value = payload['membership_id'];
    return value is String &&
            RegExp(
              r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$',
            ).hasMatch(value)
        ? value
        : null;
  }

  factory IncubationNotification.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    final payload = rawPayload is Map
        ? Map<String, Object?>.unmodifiable(
            rawPayload.map((key, value) => MapEntry(key.toString(), value)),
          )
        : const <String, Object?>{};

    return IncubationNotification(
      id: _requiredString(json, const [
        'notification_id',
        'id',
      ], 'Notification'),
      type: NotificationType.fromWire(json['type']),
      exactSessionId: json['session_id'] == null
          ? null
          : SharedSessionId.parse(json['session_id']),
      sessionId: json['session_id'] == null
          ? null
          : SharedSessionId.parse(json['session_id']).exactLegacyInt,
      actionState: NotificationState.fromWire(
        json['action_state'] ?? json['state'],
      ),
      createdAt: _dateValue(json['created_at']),
      payload: payload,
    );
  }
}

/// Why a shared-access operation could not be completed.
///
/// Callers show [SharedAccessException.message]; server payloads, SQL text and
/// provider messages are deliberately not carried into the error.
enum SharedAccessFailure {
  notAuthenticated,
  notAuthorized,
  monitorLimitReached,
  invitationExpired,
  emailNotVerified,
  openResultExists,
  invalidQuantity,
  invalidEmail,
  unavailable,
  rejected,
}

/// Safe, farmer-facing feedback for a failed shared-access operation.
class SharedAccessException implements Exception {
  const SharedAccessException(this.failure);

  final SharedAccessFailure failure;

  String get message => switch (failure) {
    SharedAccessFailure.notAuthenticated => 'Sign in to continue.',
    SharedAccessFailure.notAuthorized =>
      'You do not have permission to do that.',
    SharedAccessFailure.monitorLimitReached =>
      'This incubator already has the maximum of 5 monitor slots in use '
          '(active and pending). Remove a monitor or wait for a pending '
          'invitation to expire.',
    SharedAccessFailure.invitationExpired =>
      'That invitation has expired. Ask the owner to send a new one.',
    SharedAccessFailure.emailNotVerified =>
      'Verify your email address before using shared incubator access.',
    SharedAccessFailure.openResultExists =>
      'A result is already waiting for the owner to review. '
          'Wait for that review before submitting another.',
    SharedAccessFailure.invalidQuantity =>
      'Enter a hatch count between 0 and the number of eggs in this batch.',
    SharedAccessFailure.invalidEmail => 'Enter a valid email address.',
    SharedAccessFailure.unavailable =>
      'The shared access service is unavailable. Please try again later.',
    SharedAccessFailure.rejected =>
      'We could not complete that request. Please try again.',
  };

  @override
  String toString() => message;
}

/// Validates an email address the same way the account flow does.
///
/// Surrounding whitespace is ignored. This is a simple format check, not proof
/// that an address exists or is verified.
bool isValidEmail(String value) {
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());
}

/// A hatch count must be zero or more and cannot exceed the batch quantity.
bool isValidEggCount(int count, int originalQuantity) {
  if (originalQuantity < 0 || count < 0) return false;
  return count <= originalQuantity;
}

/// Neutral label for showing an owner to a monitor.
///
/// A blank value or a raw account id (UUID) becomes "Owner"; the id is never
/// rendered. A caller-supplied display name such as "Kath" is kept.
String sharedOwnerDisplayLabel(String? value) {
  final label = value?.trim() ?? '';
  if (label.isEmpty || _looksLikeAccountId(label)) return 'Owner';
  return label;
}

// ── Defensive JSON helpers ──

String _normalizeToken(Object? value) {
  if (value is String) return value.trim().toLowerCase();
  return '';
}

bool _flagValue(Object? value) {
  if (value is bool) return value;
  if (value is String) return value.trim().toLowerCase() == 'true';
  return false;
}

bool _looksLikeAccountId(String value) {
  return RegExp(
    r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$',
  ).hasMatch(value);
}

/// A role declared by the server, or null when the value is unknown. Unknown
/// tokens are never guessed into a privileged role.
AccessRole? _declaredRole(Object? value) {
  return switch (_normalizeToken(value)) {
    'owner' || 'admin' => AccessRole.owner,
    'monitor' => AccessRole.monitor,
    _ => null,
  };
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, child) => MapEntry(key.toString(), child));
  }
  return null;
}

String? _stringValue(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  if (value is num) return value.toString();
  return null;
}

int? _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

DateTime? _dateValue(Object? value) {
  final text = _stringValue(value);
  if (text == null) return null;
  return DateTime.tryParse(text);
}

String _requiredString(
  Map<String, dynamic> json,
  List<String> keys,
  String owner,
) {
  for (final key in keys) {
    final value = _stringValue(json[key]);
    if (value != null) return value;
  }
  throw FormatException('$owner is missing a required id.');
}

int _requiredInt(Map<String, dynamic> json, List<String> keys, String owner) {
  for (final key in keys) {
    final value = _intValue(json[key]);
    if (value != null) return value;
  }
  throw FormatException('$owner is missing a required id.');
}
