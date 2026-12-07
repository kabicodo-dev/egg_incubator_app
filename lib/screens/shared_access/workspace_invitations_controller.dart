import '../../models/shared_incubation_access_models.dart';
import '../../models/shared_workspace.dart';
import '../../services/shared_workspace_service.dart';
import 'shared_access_contract.dart';

/// Exact workspace discovery and post-acceptance readback. Older mutation
/// envelopes never supply the session identity used for navigation.
class WorkspaceInvitationsController implements SharedInvitationsApi {
  WorkspaceInvitationsController({required this.reader, required this.accept});
  final SharedWorkspaceReader reader;
  final Future<void> Function(String) accept;

  IncubationMember _member(SharedWorkspaceInvitation invitation) => IncubationMember(
    membershipId: invitation.id, email: invitation.email,
    role: AccessRole.monitor, status: MembershipStatus.fromWire(invitation.status),
    exactSessionId: invitation.sessionId,
    sessionId: invitation.sessionId.exactLegacyInt,
    canAccept: invitation.canAccept,
    invitedAt: invitation.invitedAt, expiresAt: invitation.expiresAt,
    acceptedAt: invitation.acceptedAt,
  );

  @override
  Future<List<IncubationMember>> listMyInvitations() async =>
      (await reader.load()).invitations.map(_member).toList(growable: false);

  @override
  Future<IncubationMember> acceptInvitation(String membershipId) async {
    await accept(membershipId);
    final workspace = await reader.load();
    final matches = workspace.invitations.where((i) => i.id == membershipId &&
      i.status == 'active' && i.acceptedAt != null &&
      workspace.sessions.any((s) => s.id == i.sessionId));
    if (matches.length != 1) {
      throw const SharedAccessException(SharedAccessFailure.unavailable);
    }
    return _member(matches.single);
  }
}
