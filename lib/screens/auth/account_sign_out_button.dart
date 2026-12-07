import 'package:flutter/material.dart';
import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/screens/startup/auth_gate.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';

/// No batch/controller action, record deletion or cross-device logout.
class AccountSignOutButton extends StatefulWidget {
  const AccountSignOutButton({super.key});

  @override
  State<AccountSignOutButton> createState() => _AccountSignOutButtonState();
}

class _AccountSignOutButtonState extends State<AccountSignOutButton> {
  bool _pending = false;
  bool _failed = false;

  Future<void> _signOut() async {
    final authenticator = AccountSessionScope.maybeOf(context);
    if (_pending || authenticator == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Sign out of SmartHatch?'),
        content: const Text(
          'Unsaved form entries will be cleared from this device. Saved records '
          'are kept. Signing out does not stop incubation or send commands.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _pending = true;
      _failed = false;
    });
    try {
      await authenticator.signOut();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AccountSessionScope.maybeOf(context) == null) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failed)
          const FarmerNoticeCard(
            notice: FarmerNotice(
              title: 'Sign-out was not completed',
              message:
                  'Please try again. Do not share this device until the '
                  'account screen is shown.',
              tone: FarmerNoticeTone.error,
            ),
          ),
        OutlinedButton.icon(
          onPressed: _pending ? null : _signOut,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.danger),
          ),
          icon: const Icon(Icons.logout),
          label: Text(_pending ? 'Signing out…' : 'Sign out'),
        ),
      ],
    );
  }
}
