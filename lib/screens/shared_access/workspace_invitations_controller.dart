import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/shared_incubation_access_models.dart';
import '../../models/shared_session_id.dart';
import '../../services/shared_incubation_access_service.dart';
import '../../services/shared_workspace_service.dart';
import 'shared_access_contract.dart';

/// Exact workspace discovery and post-acceptance readback.
///
/// Discovery calls the reviewed `shared_list_my_invitations` RPC on the same
/// authenticated client used by Auth. It does not read `shared_get_workspace`:
/// that function is absent on the deployed backend, so relying on it left the
/// invitation screen permanently unloaded. The RPC payload is the only source
/// of invitation fields here; nothing (inviter name, batch title, counts) is
/// invented when the payload omits it.
class WorkspaceInvitationsController implements SharedInvitationsApi {
  WorkspaceInvitationsController({
    required this.reader,
    required this.accept,
    Future<Object?> Function()? fetchInvitations,
  }) : _injectedFetch = fetchInvitations;

  final SharedWorkspaceReader reader;
  final Future<void> Function(String) accept;

  /// Test seam for the transport. Production leaves this null and reads
  /// `shared_list_my_invitations` on [reader]'s client.
  final Future<Object?> Function()? _injectedFetch;

  Future<Object?> _fetchInvitations() async {
    final identity = reader is SharedWorkspaceIdentity
        ? reader as SharedWorkspaceIdentity
        : null;
    // Bound the asynchronous read to the session it was issued for, without
    // exposing a stale response after an account change. This mirrors the
    // request guard the workspace service applies to its own reads.
    final token = identity?.sessionToken;
    try {
      final response = await (_injectedFetch?.call() ?? _readRpc());
      if (identity != null && identity.sessionToken != token) {
        throw const SharedAccessException(SharedAccessFailure.notAuthenticated);
      }
      return response;
    } on SharedAccessException {
      rethrow;
    } on PostgrestException catch (error) {
      // A missing function/route (PGRST202, 404 or "could not find the
      // function") becomes [SharedAccessFailure.unavailable] so the screen can
      // show its "not available yet" state. Every other provider failure stays
      // a retryable error instead of being called unavailable.
      throw SharedAccessResponseParser.exceptionForError(error);
    }
  }

  Future<Object?> _readRpc() async =>
      await reader.client.rpc('shared_list_my_invitations');

  @override
  Future<List<IncubationMember>> listMyInvitations() async =>
      parseSharedInvitationsPayload(await _fetchInvitations());

  @override
  Future<IncubationMember> acceptInvitation(String membershipId) async {
    await accept(membershipId);
    // Reload through the discovery RPC: the legacy workspace read is absent on
    // the deployed backend, so the post-acceptance readback uses the same
    // contract that produced the invitation.
    final invitations = await listMyInvitations();
    final matches = invitations
        .where(
          (invitation) =>
              invitation.membershipId == membershipId &&
              invitation.status == MembershipStatus.active &&
              invitation.acceptedAt != null,
        )
        .toList(growable: false);
    if (matches.length != 1) {
      throw const SharedAccessException(SharedAccessFailure.unavailable);
    }
    return matches.single;
  }
}

/// Parse the jsonb envelope returned by `shared_list_my_invitations`:
///
/// ```json
/// { "api_version": 1,
///   "invitations": [ { "id": "<uuid>", "session_id": "<text>",
///                      "invitee_email": "...", "role": "monitor",
///                      "status": "pending|active|expired",
///                      "invited_at": "...", "expires_at": "...",
///                      "accepted_at": null, "can_accept": true,
///                      "session": { "id": "<text>", ... } | null } ] }
/// ```
///
/// Session identity is kept as text end-to-end: [SharedSessionId.parse] rejects
/// JSON numbers, so an oversized bigint is never rounded into another batch.
/// The payload carries no inviter identity, so [IncubationMember.inviterRole]
/// stays null rather than being guessed. A null `session` summary leaves the
/// batch fields null; the UI reports that instead of inventing them.
List<IncubationMember> parseSharedInvitationsPayload(Object? response) {
  final data = _object(response);
  if (data['api_version'] != 1 || data['invitations'] is! List) {
    throw const FormatException('Invalid invitation response envelope.');
  }
  final items = (data['invitations'] as List)
      .map((raw) => _memberFromInvitationRow(_object(raw)))
      .toList(growable: false);
  if (items.map((item) => item.membershipId).toSet().length != items.length) {
    throw const FormatException('Duplicate invitation row.');
  }
  return List<IncubationMember>.unmodifiable(items);
}

IncubationMember _memberFromInvitationRow(Map<String, dynamic> row) {
  final id = row['id'];
  final email = row['invitee_email'];
  final rawSessionId = row['session_id'];
  final invitedAt = row['invited_at'];
  final expiresAt = row['expires_at'];
  final acceptedAt = row['accepted_at'];
  final canAccept = row['can_accept'];
  if (id is! String ||
      id.trim().isEmpty ||
      email is! String ||
      rawSessionId is! String ||
      row['role'] is! String ||
      row['status'] is! String ||
      invitedAt is! String ||
      expiresAt is! String ||
      (acceptedAt != null && acceptedAt is! String) ||
      canAccept is! bool) {
    throw const FormatException('Invalid invitation row.');
  }
  // Decimal strings only: never an int, never a float.
  final exactSessionId = SharedSessionId.parse(rawSessionId);
  final summary = row['session'] == null ? null : _object(row['session']);
  if (summary != null &&
      SharedSessionId.parse(summary['id']) != exactSessionId) {
    throw const FormatException('Invitation session summary mismatch.');
  }
  final species = summary?['egg_type'];
  final quantity = summary?['egg_quantity'];
  if ((species != null && species is! String) ||
      (quantity != null && (quantity is! int || quantity < 0))) {
    throw const FormatException('Invalid invitation session summary.');
  }
  return IncubationMember(
    membershipId: id,
    email: email,
    role: AccessRole.fromWire(row['role']),
    status: MembershipStatus.fromWire(row['status']),
    invitedAt: DateTime.parse(invitedAt),
    expiresAt: DateTime.parse(expiresAt),
    acceptedAt: acceptedAt == null ? null : DateTime.parse(acceptedAt),
    exactSessionId: exactSessionId,
    sessionId: exactSessionId.exactLegacyInt,
    canAccept: canAccept,
    batchSpecies: species as String?,
    batchEggQuantity: quantity as int?,
  );
}

Map<String, dynamic> _object(Object? value) {
  if (value is! Map) {
    throw const FormatException('Expected an invitation object.');
  }
  return Map<String, dynamic>.from(value);
}
