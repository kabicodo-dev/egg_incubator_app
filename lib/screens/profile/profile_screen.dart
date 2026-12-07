import 'package:flutter/material.dart';
import '../../services/shared_workspace_service.dart';
import '../../services/shared_workspace_binding.dart';
import '../shared_access/shared_session_screen.dart';
import '../shared_access/owned_administration_screen.dart';
import '../startup/auth_gate.dart';
import '../shared_access/workspace_invitations_controller.dart';
import 'package:egg_incubator_app/widgets/common/profile_option.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/screens/profile/account_settings_screen.dart';
import 'package:egg_incubator_app/screens/profile/edit_profile_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/notifications_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_controller.dart';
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
  const ProfileScreen({super.key, this.service, this.workspaceReader});

  final SupabaseService? service;
  final SharedWorkspaceReader? workspaceReader;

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bound) return;
    _bound = true;
    _workspace = widget.workspaceReader ?? sharedWorkspaceReaderFor(context);
    _service = widget.service ?? SupabaseService(client: _workspace?.client);
    _displayName = _service.getDisplayName() ?? _fallbackName;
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
    final api = _sharedAccessApi();
    if (api == null) {
      _showSharedAccessUnavailable();
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          controller: api,
          onOpenExactSession: (notification) async {
            final id = notification.exactSessionId;
            final reader = _workspace;
            if (id == null ||
                reader == null ||
                (notification.isResultNotification &&
                    notification.matchingResultId == null)) {
              _showSharedAccessUnavailable();
              return;
            }
            await Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => SharedSessionScreen(
                  id: id,
                  reader: reader,
                  selectedResultId: notification.isResultNotification
                      ? notification.matchingResultId
                      : null,
                ),
              ),
            );
          },
          onOpenIncubation: (_) => _showSharedAccessUnavailable(),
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
                      icon: Icons.mail_outline,
                      title: 'Invitations',
                      subtitle: 'Accept and open incubations shared with you',
                      onTap: _openInvitations,
                    ),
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
                      icon: Icons.group_outlined,
                      title: 'Shared access',
                      subtitle: 'Invite someone to monitor this incubation',
                      onTap: _openSharedAccess,
                    ),
                    const SizedBox(height: 16),
                    const SectionLabel(text: 'SETTINGS'),
                    const SizedBox(height: 10),
                    ProfileOption(
                      icon: Icons.notifications_outlined,
                      title: 'Notifications',
                      onTap: _openNotifications,
                    ),
                    ProfileOption(
                      icon: Icons.thermostat_outlined,
                      title: 'Temperature Unit',
                      subtitle: 'Celsius',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SettingsPlaceholderScreen(
                              title: 'Temperature Unit',
                            ),
                          ),
                        );
                      },
                    ),
                    ProfileOption(
                      icon: Icons.language_outlined,
                      title: 'Language',
                      subtitle: 'English',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SettingsPlaceholderScreen(
                              title: 'Language',
                            ),
                          ),
                        );
                      },
                    ),
                    ProfileOption(
                      icon: Icons.dark_mode_outlined,
                      title: 'Dark Mode',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SettingsPlaceholderScreen(
                              title: 'Dark Mode',
                            ),
                          ),
                        );
                      },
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
                    ProfileOption(
                      icon: Icons.help_outline,
                      title: 'Help & Support',
                      onTap: () {
                        setState(
                          () => _notice = const FarmerNotice(
                            title: 'Help & Support is not available yet',
                            message:
                                'Help & Support will be available in a future version.',
                            tone: FarmerNoticeTone.information,
                          ),
                        );
                      },
                    ),
                    ProfileOption(
                      icon: Icons.privacy_tip_outlined,
                      title: 'Privacy Policy',
                      onTap: () {
                        setState(
                          () => _notice = const FarmerNotice(
                            title: 'Privacy Policy is not available yet',
                            message:
                                'Privacy Policy will be available in a future version.',
                            tone: FarmerNoticeTone.information,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 24),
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
