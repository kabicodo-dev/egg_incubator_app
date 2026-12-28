import '../models/incubation_settings.dart';

/// The read/write port one batch's saved targets need.
///
/// Implemented by `SupabaseService` and by the shared-workspace adapter, so a
/// screen can be driven by a fake in tests without a Supabase client.
abstract interface class IncubationSettingsPort {
  /// The complete saved targets for [sessionId], or null when nothing complete
  /// is stored. Never substitutes live readings or invented defaults.
  Future<IncubationSettings?> getBatchSettings(Object sessionId);

  /// Saves all five targets for one Active batch. The server rechecks owner
  /// access and state; [reason] is mandatory and stored with the change.
  Future<void> saveBatchSettings({
    required Object sessionId,
    required IncubationSettings settings,
    required String reason,
  });
}
