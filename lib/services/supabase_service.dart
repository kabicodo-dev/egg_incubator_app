import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/shared_incubation_access_models.dart';
import 'shared_incubation_access_service.dart';

class SupabaseService {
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

  Future<int> createSession({
    required String eggType,
    required DateTime startDate,
    required int eggQuantity,
    double? temperature,
  }) async {
    // Never store an unusable quantity (outside 1-24 eggs) in
    // incubator_sessions.egg_quantity.
    final quantityError = eggQuantityError(eggQuantity);
    if (quantityError != null) throw EggQuantityException(quantityError);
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

    int sessionId;
    try {
      final response = await _client
          .from('incubator_sessions')
          .insert({
            'egg_type': eggType,
            'start_date': startDate.toIso8601String(),
            'egg_quantity': eggQuantity,
            'temperature': temperature,
            'status': 'Active',
          })
          .select('id')
          .single();
      sessionId = response['id'] as int;
    } on PostgrestException catch (e) {
      // 23505: the database one-active unique index rejected a second
      // 'Active' row - another device or tab won the race after our
      // pre-check passed. Surface it as the same farmer-friendly refusal.
      if (e.code == '23505') {
        throw ActiveBatchException(await _lostRaceMessage());
      }
      rethrow;
    }
    return sessionId;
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
