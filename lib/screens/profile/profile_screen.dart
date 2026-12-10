import 'package:flutter/material.dart';
import '../../services/shared_workspace_service.dart';
import '../../services/shared_workspace_binding.dart';
import '../../models/shared_incubation_access_models.dart';
import '../../models/shared_session_id.dart';
import '../../models/shared_workspace.dart';
import '../../navigation/incubation_routes.dart';
import '../shared_access/shared_session_screen.dart';
import '../shared_access/owned_administration_screen.dart';
import '../startup/auth_gate.dart';
import '../shared_access/workspace_invitations_controller.dart';
import 'package:egg_incubator_app/widgets/common/profile_option.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/screens/profile/account_settings_screen.dart';
import 'package:egg_incubator_app/screens/profile/edit_profile_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/notifications_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/incubation_access_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_contract.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_controller.dart';
import 'package:egg_incubator_app/services/account_auth_service.dart';
import 'package:egg_incubator_app/services/shared_incubation_access_service.dart';
import 'package:egg_incubator_app/widgets/common/section_label.dart';
import '../../models/farmer_notice.dart';
import '../../widgets/common/farmer_notice_card.dart';
import '../auth/account_sign_out_button.dart';
import '../shared_access/invitations_screen.dart';

// ══════════════════════════════════════════════
// PROFILE SCREEN
// ══════════════════════════════════════════════

class ProfileScreen extends StatefulWidget {
  /// Optional service override, used by widget tests.
  const ProfileScreen({
    super.key,
    this.service,
    this.workspaceReader,
    this.accessApi,
    this.currentUserId,
  });

  final SupabaseService? service;
  final SharedWorkspaceReader? workspaceReader;

  /// Owner-side shared-access port override, used by widget tests.
  final SharedAccessApi? accessApi;

  /// Signed-in account id override, used by widget tests.
  final String? currentUserId;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const String _fallbackName = 'SmartHatch User';

  late final SupabaseService _service;
  String _displayName = _fallbackName;
  FarmerNotice? _notice;
  SharedWorkspaceReader? _workspace;
  bool _bound = false;
  SharedIncubationAccessService? _sharedService;
  SharedAccessController? _sharedController;

  /// Batches this account owns, as far as the last read could tell. Kept so
  /// the "Invite a monitor" entry hides itself when there is nothing to share.
  List<Map<String, dynamic>>? _inviteBatches;
  bool _inviteBatchesKnown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bound) return;
    _bound = true;
    _workspace = widget.workspaceReader ?? sharedWorkspaceReaderFor(context);
    _service = widget.service ?? SupabaseService(client: _workspace?.client);
    _displayName = _service.getDisplayName() ?? _fallbackName;
    _loadInviteBatches();
  }

  @override
  void dispose() {
    if (widget.workspaceReader == null) _workspace?.dispose();
    _sharedService?.dispose();
    super.dispose();
  }

  Future<void> _openEditProfile() async {
    final updated = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(
        builder: (_) => EditProfileScreen(service: _service),
      ),
    );
    if (!mounted) return;
    setState(() {
      _displayName = updated ?? _service.getDisplayName() ?? _fallbackName;
      if (updated != null) {
        _notice = const FarmerNotice(
          title: 'Profile updated!',
          message: 'Your display name has been saved.',
          tone: FarmerNoticeTone.success,
        );
      }
    });
  }

  /// Shared access needs the signed-in Supabase client. It is created lazily so
  /// widget tests that never open these screens do not need a provider.
  SharedAccessController? _sharedAccessApi() {
    if (_sharedController != null) return _sharedController;
    try {
      final reader = _workspace;
      if (reader == null) return null;
      _sharedService = SharedIncubationAccessService(
        reader.client,
        auth: AccountSessionScope.maybeOf(context),
      );
      return _sharedController = SharedAccessController(_sharedService!);
    } catch (_) {
      return null;
    }
  }

  void _showSharedAccessUnavailable() {
    setState(
      () => _notice = const FarmerNotice(
        title: 'Shared access is unavailable',
        message:
            'Sign in to SmartHatch and check your connection, then try again.',
        tone: FarmerNoticeTone.error,
      ),
    );
  }

  Future<void> _openNotifications() async {
    final api = _inviteApi();
    if (api == null) {
      _showSharedAccessUnavailable();
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          controller: api,
          onOpenExactSession: _openNotificationTarget,
          onOpenIncubation: (_) => _showSharedAccessUnavailable(),
        ),
      ),
    );
  }

  /// Resolves a notification's batch before navigating.
  ///
  /// A notification is a pointer, not an access grant: an "Invitation
  /// accepted" row belongs to the owner's access event, an invitation is not
  /// readable until accepted, and a revoked/removed batch is no longer
  /// readable. Pushing the detail screen first would only surface its generic
  /// "Incubation unavailable" error, so the outcome is reported back to the
  /// list instead. No read or permission rule is changed here.
  Future<NotificationOpenResult> _openNotificationTarget(
    IncubationNotification notification,
  ) async {
    final exact = notification.exactSessionId;
    final reader = _workspace;
    if (exact == null) return NotificationOpenResult.noBatch;
    if (reader == null) return NotificationOpenResult.openUnavailable;

    // The exact shared read is the authoritative "this account can read it"
    // check and also carries the role, so a monitor never sees an owner view.
    try {
      final session = await reader.session(exact);
      if (!mounted) return NotificationOpenResult.opened;
      if (session.role == 'monitor') {
        await _openMonitorView(exact, session.quantity, session.status);
      } else {
        await _openExactSharedSession(
          exact,
          notification: notification,
          session: session,
        );
      }
      return NotificationOpenResult.opened;
    } catch (_) {
      // Not conclusive on its own: the batch may still be listed for this
      // account through the same rows Home and History read.
    }

    List<Map<String, dynamic>> listed;
    try {
      listed = await _service.getSessions();
    } catch (_) {
      return NotificationOpenResult.openUnavailable;
    }
    if (!mounted) return NotificationOpenResult.opened;

    Map<String, dynamic>? listedBatch;
    for (final batch in listed) {
      if ('${batch['id']}' == exact.value) {
        listedBatch = batch;
        break;
      }
    }
    if (listedBatch == null) {
      // A pending invitation deliberately grants no read; an accepted or
      // revoked one has no current target. Keep both explanations specific.
      return notification.type == NotificationType.invitation
          ? NotificationOpenResult.pendingInvitation
          : notification.type == NotificationType.accessRevoked
          ? NotificationOpenResult.notShared
          : NotificationOpenResult.notAvailable;
    }

    if (listedBatch['_access_role'] == 'monitor') {
      await _openMonitorView(
        exact,
        listedBatch['egg_quantity'] as int? ?? 0,
        listedBatch['status'] as String?,
      );
      return NotificationOpenResult.opened;
    }

    // The shared detail read is unavailable, but the ordinary account-scoped
    // owner route reads the same saved batch and does not dead-end.
    final legacy = exact.exactLegacyInt;
    if (legacy == null) return NotificationOpenResult.notAvailable;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => AccountIncubationRoute(
          sessionId: legacy,
          service: _service,
        ),
      ),
    );
    return NotificationOpenResult.opened;
  }

  Future<void> _openExactSharedSession(
    SharedSessionId id, {
    IncubationNotification? notification,
    SharedWorkspaceSession? session,
  }) {
    final reader = _workspace;
    if (reader == null) return Future<void>.value();
    // Only select the referenced result when the saved read actually contains
    // it; otherwise open the batch without highlighting an unrelated result.
    final matching = notification?.matchingResultId;
    final selected =
        notification != null &&
            notification.isResultNotification &&
            matching != null &&
            (session == null || session.results.any((r) => r.id == matching))
        ? matching
        : null;
    return Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SharedSessionScreen(
          id: id,
          reader: reader,
          selectedResultId: selected,
        ),
      ),
    );
  }

  Future<void> _openMonitorView(
    SharedSessionId id,
    int quantity,
    String? status,
  ) {
    final legacy = id.exactLegacyInt;
    final api = _inviteApi();
    if (legacy == null || api == null) {
      // The int-based monitor view cannot represent this identity; the exact
      // shared screen still shows the same read-only monitor content.
      return _openExactSharedSession(id);
    }
    return Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => MonitorIncubationRoute(
          sessionId: legacy,
          eggQuantity: quantity,
          status: status,
          api: api,
        ),
      ),
    );
  }

  Future<void> _openSharedAccess() async {
    final reader = _workspace;
    if (reader != null) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => OwnedAdministrationScreen(service: reader),
        ),
      );
      return;
    }
    _showSharedAccessUnavailable();
  }

  Future<void> _openInvitations() async {
    final api = _sharedAccessApi();
    final reader = _workspace;
    if (api == null || reader == null) {
      _showSharedAccessUnavailable();
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => InvitationsScreen(
          api: WorkspaceInvitationsController(
            reader: reader,
            accept: (id) async {
              await api.acceptInvitation(id);
            },
          ),
          onOpenExactIncubation: (id) => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => SharedSessionScreen(id: id, reader: reader),
            ),
          ),
          onOpenIncubation: (_) => _showSharedAccessUnavailable(),
        ),
      ),
    );
  }

  /// The signed-in Supabase/Auth account id, if the app can see one.
  String? _accountId() {
    final injected = widget.currentUserId;
    if (injected != null) return injected;
    return switch (AccountSessionScope.maybeOf(context)) {
      AccountSessionIdentity identity => identity.accountIdentity,
      _ => null,
    };
  }

  /// The owner-side access port. Tests inject it; production resolves the
  /// signed-in Supabase client exactly like the other shared-access entries.
  SharedAccessApi? _inviteApi() => widget.accessApi ?? _sharedAccessApi();

  /// Keeps batches this account owns. `getSessions()` already scopes rows by
  /// server RLS/roles; when the row carries no `owner_user_id` this fallback
  /// treats those scoped rows as owned so a missing column cannot hide the
  /// entry. A row that says it is monitor-shared is never offered here.
  bool _ownsBatch(Map<String, dynamic> batch, String? accountId) {
    final role = batch['_access_role'];
    if (role is String && role.isNotEmpty) return role == 'owner';
    final owner = batch['owner_user_id'];
    if (owner is String && owner.trim().isNotEmpty) {
      return accountId != null && owner == accountId;
    }
    return true;
  }

  Future<List<Map<String, dynamic>>> _loadInviteCandidates() async {
    final accountId = _accountId();
    final sessions = await _service.getSessions();
    return [
      for (final batch in sessions)
        if (_ownsBatch(batch, accountId)) batch,
    ];
  }

  Future<void> _loadInviteBatches() async {
    try {
      final batches = await _loadInviteCandidates();
      if (!mounted) return;
      setState(() {
        _inviteBatches = batches;
        _inviteBatchesKnown = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inviteBatches = null;
        _inviteBatchesKnown = false;
      });
    }
  }

  String _batchLabelFor(Map<String, dynamic> batch) {
    final species = batch['egg_type'];
    final id = batch['id'];
    final label = 'Batch #$id';
    return species is String && species.trim().isNotEmpty
        ? '${species.trim()} \u2022 $label'
        : label;
  }

  Future<void> _openAccessFor(
    Map<String, dynamic> batch,
    SharedAccessApi api,
  ) async {
    final id = batch['id'];
    if (id is! int) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => IncubationAccessScreen(
          controller: api,
          sessionId: id,
          batchLabel: _batchLabelFor(batch),
          currentUserId: _accountId(),
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _chooseBatch(
    List<Map<String, dynamic>> batches,
  ) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                'Choose a batch to share',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final batch in batches)
                    ListTile(
                      key: Key('profile-invite-choose-${batch['id']}'),
                      leading: const Icon(
                        Icons.egg_outlined,
                        color: Color(0xFFE8752A),
                      ),
                      title: Text(_batchLabelFor(batch)),
                      subtitle: Text(batch['status'] as String? ?? ''),
                      onTap: () => Navigator.pop(sheetContext, batch),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _openInviteMonitor() async {
    final api = _inviteApi();
    if (api == null) {
      _showSharedAccessUnavailable();
      return;
    }

    List<Map<String, dynamic>> batches;
    try {
      batches = await _loadInviteCandidates();
    } catch (_) {
      if (mounted) _showSharedAccessUnavailable();
      return;
    }
    if (!mounted) return;

    setState(() {
      _inviteBatches = batches;
      _inviteBatchesKnown = true;
    });
    if (batches.isEmpty) return;

    if (batches.length == 1) {
      await _openAccessFor(batches.first, api);
      return;
    }

    final chosen = await _chooseBatch(batches);
    if (chosen == null || !mounted) return;
    await _openAccessFor(chosen, api);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: SafeArea(
        child: Column(
          children: [
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: FarmerNoticeCard(notice: _notice!),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    const Center(
                      child: CircleAvatar(
                        radius: 48,
                        backgroundColor: Color(0xFFE8752A),
                        child: Icon(
                          Icons.person,
                          size: 56,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        _displayName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const SectionLabel(text: 'ACCOUNT'),
                    const SizedBox(height: 10),
                    ProfileOption(
                      icon: Icons.edit_outlined,
                      title: 'Edit Profile',
                      onTap: _openEditProfile,
                    ),
                    ProfileOption(
                      icon: Icons.person_outline,
                      title: 'Account',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AccountSettingsScreen(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    const SectionLabel(text: 'SHARED ACCESS'),
                    const SizedBox(height: 10),
                    ProfileOption(
                      key: const Key('profile-invitations'),
                      icon: Icons.mail_outline,
                      title: 'Invitations',
                      subtitle: 'Accept and open incubations shared with you',
                      onTap: _openInvitations,
                    ),
                    ProfileOption(
                      icon: Icons.group_outlined,
                      title: 'Shared access',
                      subtitle: 'Invite someone to monitor this incubation',
                      onTap: _openSharedAccess,
                    ),
                    if (_inviteBatchesKnown &&
                        (_inviteBatches?.isEmpty ?? true))
                      const Padding(
                        key: Key('profile-invite-monitor-empty'),
                        padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
                        child: Text(
                          'No batch to share yet',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.black54,
                          ),
                        ),
                      )
                    else
                      ProfileOption(
                        key: const Key('profile-invite-monitor'),
                        icon: Icons.person_add_alt_1_outlined,
                        title: 'Invite a monitor',
                        subtitle: 'Share one of your batches with a monitor',
                        onTap: _openInviteMonitor,
                      ),
                    const SizedBox(height: 16),
                    const SectionLabel(text: 'SETTINGS'),
                    const SizedBox(height: 10),
                    ProfileOption(
                      icon: Icons.notifications_outlined,
                      title: 'Notifications',
                      onTap: _openNotifications,
                    ),
                    const SizedBox(height: 16),
                    const SectionLabel(text: 'ABOUT'),
                    const SizedBox(height: 10),
                    ProfileOption(
                      icon: Icons.info_outline,
                      title: 'App Version',
                      subtitle: '1.0.0',
                      onTap: () {
                        setState(
                          () => _notice = const FarmerNotice(
                            title: 'App version',
                            message: 'SmartHatch v1.0.0',
                            tone: FarmerNoticeTone.information,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    const Divider(),
                    const SizedBox(height: 16),
                    const AccountSignOutButton(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
