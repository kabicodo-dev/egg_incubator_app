/// How a [FarmerNotice] should read to the farmer.
///
/// The tone is the only thing that drives the card's colour; screens must not
/// pick colours themselves.
enum FarmerNoticeTone {
  /// Neutral explanation, placeholder or "not available yet" information.
  /// It is never an error and must not be presented as a failure.
  information,

  /// Something needs attention but no action has failed yet.
  warning,

  /// An action failed, was rejected or could not be confirmed.
  error,

  /// A saved or completed outcome that the app can actually substantiate.
  success,
}

/// An already-classified presentation notice, not a fault detector or protocol.
class FarmerNotice {
  const FarmerNotice({
    required this.title,
    required this.message,
    required this.tone,
  });
  final String title;
  final String message;
  final FarmerNoticeTone tone;
}
