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

/// What a shared-access *read* failure most likely is, as far as the app can
/// tell from the error alone.
///
/// Every label is a limitation statement, never an invented server cause, and
/// raw provider text is never shown to the farmer.
enum SharedAccessReadFailure {
  /// The device could not reach the network at all.
  offline,

  /// The server answered, but the payload could not be parsed.
  malformedPayload,

  /// The endpoint/RPC is genuinely absent or not deployed for this build.
  unavailable,

  /// Any other failure: retryable, with no invented cause.
  other,
}

/// Classify a failed shared-access read without inspecting provider text in the
/// UI. Missing RPC/endpoint errors arrive already mapped to
/// [SharedAccessFailure.unavailable] by the response parser, so that mapping is
/// preserved rather than re-derived here.
SharedAccessReadFailure sharedAccessReadFailureOf(Object error) {
  if (error is SharedAccessException) {
    return error.failure == SharedAccessFailure.unavailable
        ? SharedAccessReadFailure.unavailable
        : SharedAccessReadFailure.other;
  }
  if (error is FormatException || error is TypeError) {
    return SharedAccessReadFailure.malformedPayload;
  }
  if (_looksLikeNetworkFailure(error)) {
    return SharedAccessReadFailure.offline;
  }
  return SharedAccessReadFailure.other;
}

/// Safe, farmer-facing text for a classified read failure.
String sharedAccessReadFailureMessage(SharedAccessReadFailure failure) {
  return switch (failure) {
    SharedAccessReadFailure.offline =>
      'The app could not reach the network. Check your connection and try '
          'again. Nothing has been accepted or changed.',
    SharedAccessReadFailure.malformedPayload =>
      'The shared access response could not be read. Nothing has been '
          'accepted or changed.',
    SharedAccessReadFailure.unavailable =>
      'The shared access service is unavailable. Please try again later.',
    SharedAccessReadFailure.other =>
      'Shared invitations could not be loaded. Nothing has been accepted or '
          'changed.',
  };
}

/// True only when the shared-access endpoint/RPC cannot serve this app version.
///
/// Offline, malformed and unclassified failures are not "not available yet":
/// they go to the retryable error path instead.
bool sharedAccessIsUnavailable(Object error) {
  return sharedAccessReadFailureOf(error) ==
      SharedAccessReadFailure.unavailable;
}

/// Transport failures surface as provider-specific exception types with no
/// shared base class. Recognition is used only to pick a safe message; the
/// provider text itself is never rendered.
bool _looksLikeNetworkFailure(Object error) {
  final name = error.runtimeType.toString().toLowerCase();
  final text = error.toString().toLowerCase();
  const markers = [
    'socketexception',
    'clientexception',
    'handshakeexception',
    'failed host lookup',
    'connection refused',
    'connection reset',
    'connection closed',
    'network is unreachable',
    'network unreachable',
    'no internet',
    'network',
    'timed out',
    'timeout',
    'offline',
  ];
  return markers.any(
    (marker) => name.contains(marker) || text.contains(marker),
  );
}
