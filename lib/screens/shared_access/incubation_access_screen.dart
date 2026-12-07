import 'package:flutter/material.dart';

import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:egg_incubator_app/widgets/common/status_badge.dart';

import 'shared_access_contract.dart';

/// Owner-side "Shared with" panel for one incubation.
///
/// Monitors are read-only viewers. This screen never offers roles beyond
/// monitor and never renders an owner row as removable. Server rules remain
/// authoritative; the local monitor-limit check only disables the invite
/// control early with honest wording.
class IncubationAccessScreen extends StatefulWidget {
  const IncubationAccessScreen({
    super.key,
    required this.controller,
    required this.sessionId,
    required this.batchLabel,
    this.currentUserId,
  });

  final SharedAccessApi controller;
  final int sessionId;
  final String batchLabel;
  final String? currentUserId;

  @override
  State<IncubationAccessScreen> createState() => _IncubationAccessScreenState();
}

class _IncubationAccessScreenState extends State<IncubationAccessScreen> {
  final _emailController = TextEditingController();

  AccessList? _access;
  List<IncubationMember> _members = const <IncubationMember>[];
  int _slotsUsed = 0;
  int _limit = sharedAccessDefaultMonitorLimit;
  bool _loading = true;
  bool _inviting = false;
  String? _removingId;
  FarmerNotice? _notice;

  @override
  void initState() {
    super.initState();
    _load(showLoading: true);
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  int get _monitorLimit =>
      _limit > 0 ? _limit : sharedAccessDefaultMonitorLimit;

  bool get _atMonitorLimit => _slotsUsed >= _monitorLimit;

  Future<void> _load({bool showLoading = false}) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _notice = null;
      });
    }

    try {
      final access = await widget.controller.listAccess(widget.sessionId);
      // A redacted owner id (monitor payload) is never a match and never a
      // crash: this owner-only panel simply refuses to render it.
      if (!access.isOwnedBy(widget.currentUserId)) {
        throw const SharedAccessException(SharedAccessFailure.notAuthorized);
      }
      if (!mounted) return;
      setState(() {
        _access = access;
        _members = access.members
            .where((member) => member.role == AccessRole.monitor)
            .toList(growable: false);
        _slotsUsed = access.slotsUsed;
        _limit = access.monitorLimit > 0
            ? access.monitorLimit
            : sharedAccessDefaultMonitorLimit;
        _loading = false;
        _notice = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _access = null;
        _loading = false;
        _notice = FarmerNotice(
          title: 'Access list not loaded',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  Future<void> _invite() async {
    if (_inviting || _atMonitorLimit) return;

    final email = _emailController.text.trim();
    if (!isValidEmail(email)) {
      setState(
        () => _notice = const FarmerNotice(
          title: 'Check the email address',
          message: 'Enter a valid email address.',
          tone: FarmerNoticeTone.warning,
        ),
      );
      return;
    }

    setState(() {
      _inviting = true;
      _notice = null;
    });

    try {
      final member = await widget.controller.inviteMonitor(
        widget.sessionId,
        email,
      );
      if (!mounted) return;
      setState(() {
        _inviting = false;
        final isNew = !_members.any(
          (existing) => existing.membershipId == member.membershipId,
        );
        if (isNew) {
          _members = <IncubationMember>[..._members, member];
          if (member.status == MembershipStatus.pending ||
              member.status == MembershipStatus.active) {
            _slotsUsed += 1;
          }
        }
        // Neutral wording: delivery is in-app only and the message must not
        // reveal whether the address already belongs to an account.
        _notice = const FarmerNotice(
          title: 'Invitation created',
          message:
              'Invitation created. It appears in the recipient\'s in-app '
              'notifications after they sign in with this exact verified '
              'email. It expires in 7 days.',
          tone: FarmerNoticeTone.success,
        );
      });
      _emailController.clear();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _inviting = false;
        _notice = FarmerNotice(
          title: 'Invitation not sent',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  Future<void> _confirmRemove(IncubationMember member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('Remove ${member.email}?'),
          content: const Text(
            'They will lose access to this incubation immediately. Their '
            'monitor access is read-only, and hatch history is kept.',
          ),
          actions: [
            TextButton(
              key: const Key('shared-access-cancel-remove'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('shared-access-confirm-remove'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Remove access'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    setState(() {
      _removingId = member.membershipId;
      _notice = null;
    });

    try {
      await widget.controller.revokeMonitor(member.membershipId);
      if (!mounted) return;
      setState(() {
        _members = _members
            .where((existing) => existing.membershipId != member.membershipId)
            .toList(growable: false);
        if ((member.status == MembershipStatus.active ||
                member.status == MembershipStatus.pending) &&
            _slotsUsed > 0) {
          _slotsUsed -= 1;
        }
        _removingId = null;
        _notice = const FarmerNotice(
          title: 'Access removed',
          message: 'Access removed.',
          tone: FarmerNoticeTone.success,
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _removingId = null;
        _notice = FarmerNotice(
          title: 'Access was not removed',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared access'),
        actions: [
          IconButton(
            key: const Key('shared-access-refresh'),
            tooltip: 'Refresh access list',
            onPressed: _loading ? null : () => _load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                'Shared with',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'People who can view this incubation.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              if (widget.batchLabel.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  widget.batchLabel.trim(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              if (_notice != null) ...[
                FarmerNoticeCard(notice: _notice!),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (_loading)
                const _LoadingBlock(label: 'Loading shared access')
              else if (_access == null)
                const _LoadFailureBlock()
              else ...[
                _MonitorCounter(slotsUsed: _slotsUsed, limit: _monitorLimit),
                const SizedBox(height: AppSpacing.lg),
                _buildInviteSection(context),
                const SizedBox(height: AppSpacing.xl),
                if (_members.isEmpty)
                  const _EmptyMembers()
                else ...[
                  Text(
                    'Monitors',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final member in _members) ...[
                    _MemberCard(
                      member: member,
                      removing: _removingId == member.membershipId,
                      onRemove: _removingId == null
                          ? () => _confirmRemove(member)
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInviteSection(BuildContext context) {
    final field = TextField(
      key: const Key('shared-access-invite-email'),
      controller: _emailController,
      enabled: !_inviting,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      autofillHints: const [AutofillHints.email],
      onSubmitted: (_) => _invite(),
      decoration: InputDecoration(
        labelText: 'Email address',
        prefixIcon: const Icon(Icons.mail_outline),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        filled: true,
        fillColor: AppColors.card,
      ),
    );

    final button = ElevatedButton(
      key: const Key('shared-access-invite'),
      onPressed: (_inviting || _atMonitorLimit) ? null : _invite,
      child: _inviting
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
            )
          : const Text('Send invitation'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Invite a monitor',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Monitors can view this incubation but cannot change settings, '
          'invite people or complete the batch. Up to 5 monitor slots can be '
          'in use at once; pending invitations count until they expire.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 380) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field,
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(width: double.infinity, child: button),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: field),
                const SizedBox(width: AppSpacing.sm),
                button,
              ],
            );
          },
        ),
        if (_atMonitorLimit) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'The monitor limit is reached. Remove a monitor or wait for a '
            'pending invitation to expire before inviting someone else.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.warning,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

class _MonitorCounter extends StatelessWidget {
  const _MonitorCounter({required this.slotsUsed, required this.limit});

  final int slotsUsed;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final atLimit = slotsUsed >= limit;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: atLimit ? AppColors.peach : AppColors.card,
        border: Border.all(color: AppColors.borderWarm),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.people_outline,
            color: atLimit ? AppColors.warning : AppColors.primaryDark,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Monitor slots used (active + pending)',
                  key: const Key('shared-access-monitor-slots-label'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$slotsUsed of $limit',
                  key: const Key('shared-access-monitor-slots'),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  atLimit
                      ? 'The limit is reached. Remove a monitor or wait for a '
                            'pending invitation to expire.'
                      : 'A pending invitation uses one slot until it expires.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.member,
    required this.removing,
    required this.onRemove,
  });

  final IncubationMember member;
  final bool removing;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final (statusLabel, statusColor, statusIcon) = switch (member.status) {
      MembershipStatus.pending => (
        'Pending',
        AppColors.warning,
        Icons.schedule,
      ),
      MembershipStatus.active => (
        'Active',
        AppColors.success,
        Icons.check_circle_outline,
      ),
      MembershipStatus.revoked => (
        'Revoked',
        AppColors.textSecondary,
        Icons.block,
      ),
      MembershipStatus.expired => (
        'Expired',
        AppColors.warning,
        Icons.timer_off_outlined,
      ),
      MembershipStatus.declined => (
        'Declined',
        AppColors.textSecondary,
        Icons.do_not_disturb_on_outlined,
      ),
    };

    return Container(
      key: Key('shared-access-member-${member.membershipId}'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border.all(color: AppColors.borderWarm),
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  member.email,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusBadge(
                label: statusLabel,
                color: statusColor,
                icon: statusIcon,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              const _MetaLine(icon: Icons.visibility_outlined, text: 'Monitor'),
              if (member.invitedAt != null)
                _MetaLine(
                  icon: Icons.calendar_today_outlined,
                  text: 'Invited ${_formatDate(member.invitedAt!)}',
                ),
              if (member.status == MembershipStatus.pending)
                _MetaLine(
                  icon: Icons.event_busy_outlined,
                  text: member.expiresAt == null
                      ? 'Expiry date unavailable'
                      : 'Expires ${_formatDate(member.expiresAt!)}',
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: Key('shared-access-remove-${member.membershipId}'),
              onPressed: removing ? null : onRemove,
              icon: removing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.person_remove_outlined, size: 18),
              label: Text(removing ? 'Removing' : 'Remove'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _EmptyMembers extends StatelessWidget {
  const _EmptyMembers();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border.all(color: AppColors.borderWarm),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.group_outlined,
            size: 32,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No one else can view this incubation yet.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Invite a trusted monitor above when you need someone to watch '
            'the batch.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingBlock extends StatelessWidget {
  const _LoadingBlock({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: AppSpacing.md),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _LoadFailureBlock extends StatelessWidget {
  const _LoadFailureBlock();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border.all(color: AppColors.borderWarm),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Text(
        'Pull down or use Refresh to try loading the access list again. '
        'No access has been changed.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.textSecondary,
          height: 1.4,
        ),
      ),
    );
  }
}

const List<String> _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatDate(DateTime date) {
  final local = date.toLocal();
  final month = _monthNames[local.month - 1];
  return '${local.day} $month ${local.year}';
}
