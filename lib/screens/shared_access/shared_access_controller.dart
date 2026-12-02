import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/services/shared_incubation_access_service.dart';

import 'shared_access_contract.dart';

/// Adapter from [SharedIncubationAccessService] to the fake-friendly
/// [SharedAccessApi] used by the owner screens.
///
/// The service already maps provider errors to safe [SharedAccessException]
/// values. This adapter keeps that behaviour and also converts any unexpected
/// error into an unavailable-service failure, so the widgets can always show a
/// safe [SharedAccessException.message] without leaking server text.
class SharedAccessController
    implements SharedAccessApi, SharedInvitationsApi, SharedResultReadApi {
  const SharedAccessController(this._service);

  final SharedIncubationAccessService _service;

  @override
  Future<IncubationResultSummary?> latestResult(int sessionId) =>
      _guard(() => _service.latestResult(sessionId));

  @override
  Future<List<IncubationMember>> listMyInvitations() =>
      _guard(_service.listMyInvitations);

  @override
  Future<IncubationMember> acceptInvitation(String membershipId) =>
      _guard(() => _service.acceptInvitation(membershipId: membershipId));

  @override
  Future<AccessList> listAccess(int sessionId) {
    return _guard(() => _service.listAccess(sessionId: sessionId));
  }

  @override
  Future<IncubationMember> inviteMonitor(int sessionId, String email) {
    return _guard(
      () => _service.inviteMonitor(sessionId: sessionId, email: email),
    );
  }

  @override
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  }) {
    return _guard(
      () =>
          _service.submitResult(sessionId: sessionId, eggsHatched: eggsHatched),
    );
  }

  @override
  Future<void> revokeMonitor(String membershipId) async {
    await _guard(() => _service.revokeMonitor(membershipId: membershipId));
  }

  @override
  Future<List<IncubationNotification>> listNotifications({int limit = 20}) {
    return _guard(() => _service.listNotifications(limit: limit));
  }

  @override
  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  }) {
    return _guard(
      () => _service.reviewResult(
        resultId: resultId,
        approve: approve,
        note: note,
      ),
    );
  }

  @override
  Future<void> markNotification(String id, NotificationState state) async {
    await _guard(
      () => _service.markNotification(notificationId: id, state: state),
    );
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on SharedAccessException {
      rethrow;
    } catch (error) {
      throw SharedAccessResponseParser.exceptionForError(error);
    }
  }
}
