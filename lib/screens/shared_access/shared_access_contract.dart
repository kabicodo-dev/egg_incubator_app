import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';

/// Owner-facing port for the shared-incubator-access feature.
///
/// The screens depend on this narrow interface so widget tests can use a
/// hand-written fake without a Supabase client, credentials or network access.
/// Authorization, the five-monitor limit and result approval authority remain
/// server-enforced; this interface does not grant anything by itself.
abstract interface class SharedAccessApi {
  Future<AccessList> listAccess(int sessionId);

  Future<IncubationMember> inviteMonitor(int sessionId, String email);

  /// Monitor (or owner) submits a provisional hatch count. Server decides
  /// whether the submission is final (owner) or pending owner confirmation.
  Future<IncubationResultSummary> submitResult({
    required int sessionId,
    required int eggsHatched,
  });

  Future<void> revokeMonitor(String membershipId);

  Future<List<IncubationNotification>> listNotifications({int limit = 20});

  Future<IncubationResultSummary> reviewResult({
    required String resultId,
    required bool approve,
    String? note,
  });

  Future<void> markNotification(String id, NotificationState state);
}

/// Separate discovery port so existing result/owner fakes stay narrowly scoped.
abstract interface class SharedInvitationsApi {
  Future<List<IncubationMember>> listMyInvitations();
  Future<IncubationMember> acceptInvitation(String membershipId);
}

abstract interface class SharedResultReadApi {
  Future<IncubationResultSummary?> latestResult(int sessionId);
}

/// Maximum number of active monitors when the server does not send a limit.
const int sharedAccessDefaultMonitorLimit = 5;

/// Safe, farmer-facing text for any failure the owner UI can receive.
///
/// [SharedAccessException] already carries safe wording. Unknown errors are
/// collapsed to the unavailable-service message so raw provider text, SQL or
/// JSON is never shown in a notice card.
String sharedAccessDisplayMessage(Object error) {
  if (error is SharedAccessException) return error.message;
  return const SharedAccessException(SharedAccessFailure.unavailable).message;
}

/// The classified failure, or null for an unclassified error.
///
/// Screens use this to distinguish "the service is not available yet" from a
/// request that was refused, without inspecting provider text themselves.
SharedAccessFailure? sharedAccessFailureOf(Object error) {
  if (error is SharedAccessException) return error.failure;
  return null;
}

/// True when the shared-access endpoint/RPC cannot serve this app version yet.
bool sharedAccessIsUnavailable(Object error) {
  final failure = sharedAccessFailureOf(error);
  return failure == null || failure == SharedAccessFailure.unavailable;
}
