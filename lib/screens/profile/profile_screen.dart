import 'package:flutter/material.dart';
import 'package:egg_incubator_app/widgets/common/profile_option.dart';
import 'package:egg_incubator_app/services/supabase_service.dart';
import 'package:egg_incubator_app/screens/profile/account_settings_screen.dart';
import 'package:egg_incubator_app/screens/profile/edit_profile_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/incubation_access_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/notifications_screen.dart';
import 'package:egg_incubator_app/screens/shared_access/shared_access_controller.dart';
import 'package:egg_incubator_app/services/shared_incubation_access_service.dart';
import 'package:egg_incubator_app/navigation/incubation_routes.dart';
import 'package:egg_incubator_app/widgets/common/section_label.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/farmer_notice.dart';
import '../../widgets/common/farmer_notice_card.dart';
import '../auth/account_sign_out_button.dart';
import '../shared_access/invitations_screen.dart';

// ══════════════════════════════════════════════
// PROFILE SCREEN
// ══════════════════════════════════════════════

class ProfileScreen extends StatefulWidget {
  /// Optional service override, used by widget tests.
  const ProfileScreen({super.key, this.service});

  final SupabaseService? service;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const String _fallbackName = 'SmartHatch User';

  late final SupabaseService _service;
  String _displayName = _fallbackName;
  FarmerNotice? _notice;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? SupabaseService();
    _displayName = _service.getDisplayName() ?? _fallbackName;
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
    try {
      return SharedAccessController(
        SharedIncubationAccessService(Supabase.instance.client),
      );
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
          canReviewSession: (id) async =>
              (await _service.getSessionById(id))?['_access_role'] == 'owner',
          onOpenIncubation: (sessionId) async {
            try {
              final row = await _service.getSessionById(sessionId);
              if (!mounted || row == null) return;
              await Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => activeIncubationScreenFor(row),
                ),
              );
            } catch (_) {
              if (!mounted) return;
              _showSharedAccessUnavailable();
            }
          },
        ),
      ),
    );
  }

  Future<void> _openSharedAccess() async {
    final api = _sharedAccessApi();
    if (api == null) {
      _showSharedAccessUnavailable();
      return;
    }
    try {
      final sessions = await _service.getSessions();
      final owned = sessions.where(
        (row) => row['_access_role'] == 'owner' && row['status'] == 'Active',
      );
      final active = owned.isEmpty ? null : owned.first;
      if (!mounted) return;
      final id = active?['id'];
      if (active?['_access_role'] != 'owner') {
        setState(
          () => _notice = const FarmerNotice(
            title: 'Owner access required',
            message:
                'Only the owner can manage invitations for this incubation.',
            tone: FarmerNoticeTone.information,
          ),
        );
        return;
      }
      if (id is! int) {
        setState(
          () => _notice = const FarmerNotice(
            title: 'No incubation to share yet',
            message:
                'Start or open an incubation first. Then you can invite '
                'someone to monitor it.',
            tone: FarmerNoticeTone.information,
          ),
        );
        return;
      }
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => IncubationAccessScreen(
            controller: api,
            sessionId: id,
            batchLabel: 'Batch #$id',
            currentUserId: _service.currentAccountId,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showSharedAccessUnavailable();
    }
  }

  Future<void> _openInvitations() async {
    final api = _sharedAccessApi();
    if (api == null) {
      _showSharedAccessUnavailable();
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => InvitationsScreen(
          api: api,
          onOpenIncubation: (id) => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => AccountIncubationRoute(sessionId: id),
            ),
          ),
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
                    const AccountSignOutButton(),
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
