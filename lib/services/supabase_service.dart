import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/incubation_settings.dart';
import '../models/shared_incubation_access_models.dart';
import '../models/shared_session_id.dart';
import '../models/species_data.dart';
import 'shared_incubation_access_service.dart';
import 'incubation_settings_port.dart';

class SupabaseService implements IncubationSettingsPort {
  SupabaseService({SupabaseClient? client}) : _injectedClient = client;
  final SupabaseClient? _injectedClient;
  // Lazy so the service can be constructed even when Supabase has not been
  // initialised yet (e.g. widget tests); only calls that touch the client fail.
  SupabaseClient get _client => _injectedClient ?? Supabase.instance.client;

  String? get currentAccountId {
    try {
      final user = _client.auth.currentUser;
      return user == null || user.isAnonymous || user.emailConfirmedAt == null
          ? null
          : user.id;
    } catch (_) {
      return null;
    }
  }

  String _requireAccount() {
    final id = currentAccountId;
    if (id == null) throw StateError('Sign in to view your incubations.');
    return id;
  }

  // ── Profile ──

  String? _displayNameCache;
  String? _displayNameAccount;

  /// Saved display name: in-memory cache first, then the signed-in user's
  /// auth metadata. Returns null when nothing has been saved yet.
  String? getDisplayName() {
    final account = currentAccountId;
    if (account != _displayNameAccount) {
      _displayNameCache = null;
      _displayNameAccount = account;
    }
    if (account == null) return null;
    final cached = _displayNameCache;
    if (cached != null && cached.trim().isNotEmpty) return cached.trim();

    try {
      final name = _displayNameFromMetadata(
        _client.auth.currentUser?.userMetadata,
      );
      if (name != null) _displayNameCache = name;
      return name;
    } catch (_) {
      // Supabase unavailable - caller falls back to its default label.
      return null;
    }
  }

  String? _displayNameFromMetadata(Map<String, dynamic>? metadata) {
    if (metadata == null) return null;
    for (final key in ['display_name', 'name']) {
      final value = metadata[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  /// Persists [name] to the signed-in user's auth metadata and returns the
  /// value that was actually stored. Throws when the update fails so the UI
  /// can report the error instead of claiming a save that never happened.
  Future<String> updateDisplayName(String name) async {
    final account = _requireAccount();
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Display name cannot be empty');
    }

    final response = await _client.auth.updateUser(
      UserAttributes(data: {'display_name': trimmed}),
    );
    final saved =
        _displayNameFromMetadata(response.user?.userMetadata) ?? trimmed;
    if (currentAccountId != account) throw StateError('Account changed.');
    _displayNameAccount = account;
    _displayNameCache = saved;
    return saved;
  }

  // ── Species Presets ──

  Future<List<Map<String, dynamic>>> getPresets() async {
    final response = await _client
        .from('incubator_presets')
        .select()
        .order('id');
    return response;
  }

  /// True only when the server confirms catalog administration for this
  /// account. A missing/failed response is never treated as an admin grant;
  /// callers render the admin entry only for an explicit `true`.
  Future<bool> isIncubationAdmin({String scope = 'catalog'}) async {
    final account = _requireAccount();
    final response = await _client.rpc(
      'incubation_is_admin',
      params: {'p_scope': scope},
    );
    if (currentAccountId != account) throw StateError('Account changed.');
    return response == true;
  }

  /// Saves one species preset through the server-owned catalog RPC.
  ///
  /// Quail keeps its approved 18-day duration: any other incoming value is
  /// ignored here and on the server. No preset table row is written directly.
  Future<void> upsertIncubatorPreset({
    required String eggType,
    required IncubationSettings settings,
    String? deviceCode,
    required String reason,
  }) async {
    final type = eggType.trim();
    if (type.isEmpty) {
      throw ArgumentError.value(eggType, 'eggType', 'A species is required');
    }
    final effective = type == 'Quail'
        ? settings.copyWith(incubationDays: approvedQuailIncubationDays)
        : settings;
    final problem = effective.validate();
    if (problem != null) throw ArgumentError(problem);
    final code = deviceCode?.trim() ?? '';
    final note = _validatedReason(reason);
    final account = _requireAccount();
    await _client.rpc(
      'admin_upsert_incubator_preset',
      params: {
        'p_egg_type': type,
        ...effective.toSaveParams(),
        'p_device_code': code.isEmpty ? null : code,
        'p_reason': note,
      },
    );
    if (currentAccountId != account) throw StateError('Account changed.');
  }

  // ── Saved batch targets ──

  /// The saved target settings for one batch, or null when none are stored (or
  /// a pre-settings database has not received the read RPC yet).
  ///
  /// The RPC is batch-scoped and server-authorized; this read never falls back
  /// to a global settings row or to a live reading.
  @override
  Future<IncubationSettings?> getBatchSettings(Object sessionId) async {
    final id = _settingsSessionParam(sessionId);
    if (id == null) return null;
    final account = _requireAccount();
    final dynamic response;
    try {
      response = await _client.rpc(
        'shared_get_batch_settings',
        params: {'p_session_id': id},
      );
    } on PostgrestException catch (e) {
      if (_isMissingBatchSettingsRpc(e)) return null;
      rethrow;
    }
    if (currentAccountId != account) throw StateError('Account changed.');
    final row = _settingsRow(response);
    if (row == null) return null;
    final storedId = row['session_id'];
    if (storedId != null && '$storedId' != id) {
      throw StateError('Saved settings belong to another batch.');
    }
    try {
      return IncubationSettings.fromMap(row);
    } on FormatException {
      // A legacy three-field row is not a complete saved target set. Showing
      // the species default is honest; no value is invented.
      return null;
    }
  }

  /// Saves all five targets for one Active batch through the owner RPC.
  ///
  /// The server rechecks owner access and Active state. This method never
  /// writes the settings table directly.
  @override
  Future<void> saveBatchSettings({
    required Object sessionId,
    required IncubationSettings settings,
    required String reason,
  }) async {
    final id = _settingsSessionParam(sessionId);
    if (id == null) {
      throw ArgumentError.value(sessionId, 'sessionId', 'Invalid batch');
    }
    final problem = settings.validate();
    if (problem != null) throw ArgumentError(problem);
    final note = _validatedReason(reason);
    final account = _requireAccount();
    await _client.rpc(
      'shared_save_batch_settings',
      params: {
        'p_session_id': id,
        ...settings.toSaveParams(),
        'p_reason': note,
      },
    );
    if (currentAccountId != account) throw StateError('Account changed.');
  }

  /// The backend stores mandatory 10-500 character audit reasons.
  String _validatedReason(String reason) {
    final note = reason.trim();
    if (note.length < IncubationSettings.minReasonLength ||
        note.length > IncubationSettings.maxReasonLength) {
      throw ArgumentError(
        'Enter a reason from ${IncubationSettings.minReasonLength} to '
        '${IncubationSettings.maxReasonLength} characters.',
      );
    }
    return note;
  }

  bool _isMissingBatchSettingsRpc(PostgrestException error) {
    final message = error.message.toLowerCase();
    return error.code == 'PGRST202' ||
        error.code == '404' ||
        message.contains('could not find the function');
  }

  /// Accepts a legacy int or an exact decimal string for the bigint parameter.
  String? _settingsSessionParam(Object? sessionId) {
    final value = sessionId is SharedSessionId ? sessionId.value : sessionId;
    if (value is int) return value > 0 ? '$value' : null;
    if (value is String) {
      final text = value.trim();
      if (RegExp(r'^[0-9]+$').hasMatch(text) && int.tryParse(text) != 0) {
        return text;
      }
    }
    return null;
  }

  /// Extracts the settings object from the RPC's accepted response shapes.
  Map<String, dynamic>? _settingsRow(Object? response) {
    if (response is Map) {
      final nested = response['settings'];
      if (nested is Map) return Map<String, dynamic>.from(nested);
      return Map<String, dynamic>.from(response);
    }
    if (response is List) {
      for (final entry in response) {
        if (entry is Map) {
          final nested = entry['settings'];
          if (nested is Map) return Map<String, dynamic>.from(nested);
          return Map<String, dynamic>.from(entry);
        }
      }
    }
    return null;
  }

  // ── Active Settings ──

  Future<void> updateActiveSettings({
    required String eggType,
    required double temperature,
    required int humidity,
    required int incubationDays,
  }) async {
    final session = await getActiveSession();
    if (session?['_access_role'] != 'owner') {
      throw StateError(
        'Owner access is required to change incubation settings.',
      );
    }
    // The legacy singleton has no approved session/account association.
    // Do not select or overwrite another incubator's global settings row.
    throw UnsupportedError(
      'Session-linked settings are unavailable in this app version.',
    );
  }

  // ── Incubation Sessions ──

  /// Smallest batch the SmartHatch incubator accepts: one egg.
  static const int minBatchSize = 1;

  /// Maximum number of eggs the SmartHatch incubator can hold (owner-set
  /// capacity, 2026-12-09: 24 eggs).
  static const int maxCapacity = 24;

  /// The one farmer-facing quantity message, naming the allowed range.
  static String get eggQuantityMessage =>
      'Enter a number from $minBatchSize to $maxCapacity eggs.';

  /// Egg quantity rule shared by the setup screen and [createSession].
  ///
  /// Returns a farmer-friendly message when [quantity] cannot be used to
  /// start an incubation, or `null` when it is valid.
  ///
  /// SmartHatch holds 1 to 24 eggs, so zero, negative amounts and anything
  /// above [maxCapacity] are rejected. The message always names the allowed
  /// range.
  static String? eggQuantityError(int quantity) {
    if (quantity < minBatchSize || quantity > maxCapacity) {
      return eggQuantityMessage;
    }
    return null;
  }

  Future<IncubationStartResult> createSession({
    required String eggType,
    required DateTime startDate,
    required int eggQuantity,
    required IncubationSettings settings,
  }) async {
    // Never store an unusable quantity (outside 1-24 eggs) in
    // incubator_sessions.egg_quantity.
    final quantityError = eggQuantityError(eggQuantity);
    if (quantityError != null) throw EggQuantityException(quantityError);
    final problem = settings.validate();
    if (problem != null) throw ArgumentError(problem);
    final account = _requireAccount();

    // Assigned monitor accounts must not enter the legacy owner Start path.
    // New-account provisioning/assignment is a separate server-owned gate.
    if (!(await _sessionRoles(account)).values.contains('owner')) {
      throw StateError('An owner assignment is required to start a batch.');
    }

    // ── ONE active incubation at a time (P6.1) ──
    // Friendly pre-check before anything is written: while another batch -
    // of ANY species - is still incubating, no new session may be created.
    final existing = await getActiveSession();
    if (existing != null) {
      throw ActiveBatchException(activeBatchMessage(existing));
    }

    // Quail keeps the approved 18-day duration. The server owns the same
    // rule; ignoring a different client value here avoids sending one.
    final effective = eggType == 'Quail'
        ? settings.copyWith(incubationDays: approvedQuailIncubationDays)
        : settings;
    final baseParams = {
      'p_egg_type': eggType,
      'p_egg_quantity': eggQuantity,
      'p_start_date': startDate.toIso8601String(),
      'p_target_temperature': effective.targetTemperature,
      'p_target_humidity': effective.targetHumidity,
      'p_incubation_days': effective.incubationDays,
    };
    final fullParams = {
      ...baseParams,
      'p_turning_interval_hours': effective.turningIntervalHours,
      'p_lockdown_day': effective.lockdownDay,
    };
    try {
      final response = await _client.rpc(
        'start_incubation',
        params: fullParams,
      );
      return IncubationStartResult(
        sessionId: _startedSessionId(response),
        turningAndLockdownSaved: true,
      );
    } on PostgrestException catch (e) {
      if (e.code == '23505' || _isActiveBatchRefusal(e.message)) {
        throw ActiveBatchException(await _lostRaceMessage());
      }
      if (!_isMissingStartRpc(e)) rethrow;
      // A database that has not received the eight-parameter overload still
      // has the verified six-parameter Start. Keep the batch start working
      // there and say plainly that the turning interval and lockdown day were
      // not stored with it.
      try {
        final response = await _client.rpc(
          'start_incubation',
          params: baseParams,
        );
        return IncubationStartResult(
          sessionId: _startedSessionId(response),
          turningAndLockdownSaved: false,
        );
      } on PostgrestException catch (fallback) {
        if (fallback.code == '23505' ||
            _isActiveBatchRefusal(fallback.message)) {
          throw ActiveBatchException(await _lostRaceMessage());
        }
        rethrow;
      }
    }
  }

  bool _isMissingStartRpc(PostgrestException error) {
    final message = error.message.toLowerCase();
    return error.code == 'PGRST202' ||
        error.code == '404' ||
        message.contains('could not find the function');
  }

  /// Reads the new session id from the reviewed `start_incubation` JSON result.
  ///
  /// The exact response shape was not available while this client was written;
  /// the parser accepts the plausible object/array/number shapes but never
  /// invents a session id.
  int _startedSessionId(Object? response) {
    Object? value = response;
    if (value is List) {
      value = value.isEmpty ? null : value.first;
    }
    if (value is Map) {
      value = value['id'] ?? value['session_id'];
    }
    final parsed = switch (value) {
      int id => id,
      num id when id.isFinite && id == id.roundToDouble() => id.toInt(),
      String id => int.tryParse(id.trim()),
      _ => null,
    };
    if (parsed == null || parsed <= 0) {
      throw StateError('The batch was not confirmed as started.');
    }
    return parsed;
  }

  bool _isActiveBatchRefusal(String message) {
    final text = message.toLowerCase();
    return text.contains('one_active') ||
        text.contains('active_incubation') ||
        text.contains('single_active') ||
        text.contains('already active');
  }

  /// Farmer-friendly sentence naming the batch that is still incubating.
  static String activeBatchMessage(Map<String, dynamic> session) {
    final id = session['id'];
    final species = session['egg_type'] as String? ?? 'egg';
    return 'Batch #$id ($species) is still incubating. '
        'Finish it before starting a new batch.';
  }

  /// Wording for a lost one-active race where the winning batch could not be
  /// read back (rare): still a clean refusal, never a crash.
  Future<String> _lostRaceMessage() async {
    try {
      final winner = await getActiveSession();
      if (winner != null) return activeBatchMessage(winner);
    } catch (_) {
      // Ignore: the generic sentence below is safe in every case.
    }
    return 'A new batch was just started on another screen. '
        'Open the current incubation before starting another one.';
  }

  Future<List<Map<String, dynamic>>> getSessions() async {
    final account = _requireAccount();
    final roles = await _sessionRoles(account);
    if (roles.isEmpty) return [];
    final response = await _client
        .from('incubator_sessions')
        .select()
        .inFilter('id', roles.keys.toList())
        .order('start_date', ascending: false);
    final results = await _client
        .from('incubation_results')
        .select('session_id,status,submitted_at')
        .inFilter('session_id', roles.keys.toList())
        .order('submitted_at', ascending: false);
    final latestStatus = <int, String>{};
    for (final result in results) {
      if (result['session_id'] is int && result['status'] is String) {
        latestStatus.putIfAbsent(
          result['session_id'] as int,
          () => result['status'] as String,
        );
      }
    }
    if (currentAccountId != account) throw StateError('Account changed.');
    return [
      for (final row in response)
        if (roles.containsKey(row['id']))
          {
            ...row,
            '_access_role': roles[row['id']],
            '_result_status': latestStatus[row['id']],
          },
    ];
  }

  // Explicit query scoping is presentation/data isolation, NOT authorization.
  // Every read still requires the server's ownership/membership/session RLS.
  // Missing tables/policies fail closed; there is no global-session fallback.
  Future<Map<int, String>> _sessionRoles(String account) async {
    final owned = await _client
        .from('incubation_ownership')
        .select('session_id')
        .eq('owner_user_id', account);
    final shared = await _client
        .from('incubation_memberships')
        .select('session_id')
        .eq('user_id', account)
        .eq('role', 'monitor')
        .eq('status', 'active');
    if (currentAccountId != account) throw StateError('Account changed.');
    return {
      for (final row in shared)
        if (row['session_id'] is int) row['session_id'] as int: 'monitor',
      for (final row in owned)
        if (row['session_id'] is int) row['session_id'] as int: 'owner',
    };
  }

  /// The batch that is currently incubating, or null when none is.
  ///
  /// With the one-active rule the table holds at most one 'Active' row (the
  /// database unique index enforces it); limit(1) keeps this safe even for
  /// stray duplicates created before the rule existed.
  Future<Map<String, dynamic>?> getActiveSession() async {
    final account = _requireAccount();
    final roles = await _sessionRoles(account);
    if (roles.isEmpty) return null;
    final rows = await _client
        .from('incubator_sessions')
        .select()
        .inFilter('id', roles.keys.toList())
        .eq('status', 'Active')
        .order('id', ascending: false)
        .limit(1);
    if (currentAccountId != account) throw StateError('Account changed.');
    if (rows.isEmpty || !roles.containsKey(rows.first['id'])) return null;
    return {...rows.first, '_access_role': roles[rows.first['id']]};
  }

  /// One stored batch by id, or null when it no longer exists.
  ///
  /// The Active Incubation screen uses this to always act on the REAL saved
  /// session (status, quantity, start date) instead of screen parameters.
  Future<Map<String, dynamic>?> getSessionById(int id) async {
    final account = _requireAccount();
    final roles = await _sessionRoles(account);
    if (!roles.containsKey(id)) return null;
    final response = await _client
        .from('incubator_sessions')
        .select()
        .eq('id', id)
        .limit(1);
    if (response.isEmpty) return null;
    if (currentAccountId != account) throw StateError('Account changed.');
    return {...response.first, '_access_role': roles[id]};
  }

  /// Owner completion uses the existing result RPC and checks its response.
  /// Server attribution/approval rules apply; no direct legacy UPDATE bypass.
  /// The optional legacy [endDate] is not a trustworthy completion timestamp
  /// and is not sent. This records a result, never a physical Stop.
  Future<void> completeSession({
    required int sessionId,
    DateTime? endDate,
    int? eggsHatched,
  }) async {
    final row = await getSessionById(sessionId);
    if (row?['_access_role'] != 'owner') {
      throw StateError('Only the owner can finish this batch.');
    }
    final quantity = row?['egg_quantity'];
    if (row?['status'] != 'Active' ||
        quantity is! int ||
        quantity <= 0 ||
        eggsHatched == null ||
        eggsHatched < 0 ||
        eggsHatched > quantity) {
      throw StateError('Verify the open batch and its original egg count.');
    }
    final result = await SharedIncubationAccessService(
      _client,
    ).submitResult(sessionId: sessionId, eggsHatched: eggsHatched);
    if (result.sessionId != sessionId ||
        result.eggsHatched != eggsHatched ||
        result.status != ResultStatus.approved) {
      throw StateError('Owner result approval was not confirmed.');
    }
  }

  // ── Stats ──

  Future<int> getTotalSessions() async {
    return (await getSessions()).length;
  }

  Future<int> getCompletedSessions() async {
    return (await getSessions())
        .where((row) => row['status'] == 'Completed')
        .length;
  }

  Future<String?> getTopSpecies() async {
    final response = await getSessions();
    if (response.isEmpty) return null;

    final counts = <String, int>{};
    for (final row in response) {
      final type = row['egg_type'] as String;
      counts[type] = (counts[type] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    return (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
  }

  // ── Sensor Readings ──

  /// Latest cloud reading for one batch, or null when that batch has none.
  ///
  /// The server-side `latest_reading` RPC is explicitly scoped to [sessionId];
  /// a global "latest" row is never evidence for the incubation being viewed.
  /// The RPC is `security invoker`, so the same account/batch RLS scope as the
  /// previous table read still applies; this client filter is not authorization.
  ///
  /// The RPC owns the 2-minute freshness classification. It returns
  /// `freshness_state`, `freshness_reason` and `freshness_checked_at`; the app
  /// only displays them and must not recalculate the threshold on the phone.
  ///
  /// [sessionId] is optional only for the legacy batch-details caller; without
  /// it no row is returned instead of guessing a global reading.
  Future<Map<String, dynamic>?> getLatestReading({int? sessionId}) async {
    if (sessionId == null || sessionId <= 0) return null;
    final String account;
    try {
      account = _requireAccount();
    } on StateError {
      // No signed-in, verified account is a distinct state, not a failure of
      // the reading service or the sensor.
      throw const CloudReadingsSignedOutException();
    }
    final dynamic response;
    try {
      response = await _client.rpc(
        'latest_reading',
        params: {'p_session_id': sessionId},
      );
    } on PostgrestException catch (e) {
      // A database that has not yet received the reviewed `latest_reading`
      // RPC is a known transitional state. Fall back to the same batch-scoped
      // table read and leave freshness unknown. Every other error (permission,
      // auth, transport, server) must surface unchanged.
      if (!_isMissingLatestReadingRpc(e)) rethrow;
      return _getLatestReadingFromTable(sessionId: sessionId, account: account);
    }
    if (currentAccountId != account) throw StateError('Account changed.');

    // PostgREST returns a list for a table-returning RPC and a map for a
    // single-row/JSON return. Accept either shape without inventing a row.
    if (response is List) {
      if (response.isEmpty) return null;
      final first = response.first;
      return first is Map ? first.cast<String, dynamic>() : null;
    }
    if (response is Map) return response.cast<String, dynamic>();
    return null;
  }

  /// True only when the server says the `latest_reading` function does not
  /// exist yet. Anything else is a real failure and must not be swallowed.
  bool _isMissingLatestReadingRpc(PostgrestException error) {
    final message = error.message.toLowerCase();
    return error.code == 'PGRST202' ||
        error.code == '404' ||
        message.contains('could not find the function');
  }

  /// Transitional fallback for a database that has not received the
  /// `latest_reading` RPC yet. It keeps the same batch-scoped table read and
  /// leaves freshness unknown; it never computes the threshold on the phone.
  Future<Map<String, dynamic>?> _getLatestReadingFromTable({
    required int sessionId,
    required String account,
  }) async {
    final response = await _client
        .from('incubation_sensor_readings')
        .select(
          'id,session_id,temperature_c,humidity_percent,temperature_status,'
          'humidity_status,measured_at,clock_status,received_at,firmware_version',
        )
        .eq('session_id', sessionId)
        .order('measured_at', ascending: false, nullsFirst: false)
        .order('received_at', ascending: false)
        .order('id', ascending: false)
        .limit(1);
    if (currentAccountId != account) throw StateError('Account changed.');
    if (response.isEmpty) return null;
    return response.first;
  }
}

/// Thrown when cloud readings are requested without a signed-in, verified
/// account.
///
/// Callers show a "sign in" state instead of a service failure. This says
/// nothing about the sensor or the cloud reading table.
class CloudReadingsSignedOutException implements Exception {
  const CloudReadingsSignedOutException();

  @override
  String toString() => 'CloudReadingsSignedOutException';
}

/// Thrown when an incubation would be saved with an unusable egg quantity.
///
/// [message] is written for farmers, so screens can show it as-is.
class EggQuantityException implements Exception {
  EggQuantityException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when a start is refused because another batch is still incubating.
///
/// SmartHatch runs ONE incubation at a time: the farmer finishes the current
/// batch - whatever its species - before starting a new one. [message] is
/// written for farmers and safe to show as-is.
class ActiveBatchException implements Exception {
  ActiveBatchException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A successful Start, with the exact settings the database accepted.
class IncubationStartResult {
  const IncubationStartResult({
    required this.sessionId,
    required this.turningAndLockdownSaved,
  });

  final int sessionId;

  /// False only when the verified six-parameter Start fallback was used, so
  /// the turning interval and lockdown day were not stored with the batch.
  final bool turningAndLockdownSaved;

  /// Farmer-friendly limitation text, or null when every target was saved.
  String? get limitation => turningAndLockdownSaved
      ? null
      : 'The batch was saved with temperature, humidity and incubation days '
            'only. This database does not store the turning interval and '
            'lockdown day yet; set them again after it is updated.';
}
