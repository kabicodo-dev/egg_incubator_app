import 'package:flutter/material.dart';

import '../../models/farmer_notice.dart';
import '../../models/shared_incubation_access_models.dart';
import '../../models/shared_session_id.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/farmer_notice_card.dart';
import 'shared_access_contract.dart';

/// Pending invitations addressed to the signed-in, verified email address.
///
/// Accepting is a server RPC, not a local role switch: this screen never grants
/// access by itself and never shows batch contents before the server accepts.
/// A missing endpoint is presented as "not available yet" instead of an error
/// that implies the invitation was refused.
class InvitationsScreen extends StatefulWidget {
  const InvitationsScreen({
    super.key,
    required this.api,
    required this.onOpenIncubation,
    this.onOpenExactIncubation,
  });

  final SharedInvitationsApi api;
  final ValueChanged<int> onOpenIncubation;
  final ValueChanged<SharedSessionId>? onOpenExactIncubation;

  @override
  State<InvitationsScreen> createState() => _InvitationsScreenState();
}

class _InvitationsScreenState extends State<InvitationsScreen> {
  List<IncubationMember> _items = const <IncubationMember>[];
  bool _loading = true;
  bool _unavailable = false;
  bool _failed = false;
  String? _busy;
  FarmerNotice? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<bool> _load({
    bool keepOnFailure = false,
    bool keepNotice = false,
  }) async {
    try {
      final items = await widget.api.listMyInvitations();
      if (!mounted) return false;
      setState(() {
        _items = items;
        _loading = false;
        _unavailable = false;
        _failed = false;
        if (!keepNotice) _notice = null;
      });
      return true;
    } catch (error) {
      if (!mounted) return false;
      final readFailure = sharedAccessReadFailureOf(error);
      final unavailable = readFailure == SharedAccessReadFailure.unavailable;
      setState(() {
        _loading = false;
        if (keepOnFailure) {
          // Keep the local state the server already confirmed; only the
          // background refresh failed.
          _unavailable = false;
          _failed = false;
          return;
        }
        _items = const <IncubationMember>[];
        _unavailable = unavailable;
        _failed = !unavailable;
        _notice = unavailable
            ? null
            : FarmerNotice(
                title: 'Invitations not loaded',
                message: sharedAccessReadFailureMessage(readFailure),
                tone: FarmerNoticeTone.error,
              );
      });
      return false;
    }
  }

  Future<void> _accept(IncubationMember item) async {
    if (_busy != null) return;
    setState(() {
      _busy = item.membershipId;
      _notice = null;
    });
    try {
      final accepted = await widget.api.acceptInvitation(item.membershipId);
      if (accepted.status != MembershipStatus.active) {
        throw const SharedAccessException(SharedAccessFailure.unavailable);
      }
      if (!mounted) return;
      setState(() {
        _items = [
          for (final existing in _items)
            existing.membershipId == accepted.membershipId
                ? accepted
                : existing,
        ];
        _notice = const FarmerNotice(
          title: 'Invitation accepted',
          message: 'You can now open this shared incubation as a monitor.',
          tone: FarmerNoticeTone.success,
        );
      });
      // Reconcile with the server without discarding the confirmed acceptance.
      await _load(keepOnFailure: true, keepNotice: true);
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _notice = FarmerNotice(
          title: 'Invitation not accepted',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _openAccepted(IncubationMember item) {
    final exact = item.exactSessionId;
    if (exact != null && widget.onOpenExactIncubation != null) {
      widget.onOpenExactIncubation!(exact);
    } else if (item.sessionId != null) {
      widget.onOpenIncubation(item.sessionId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _items.where((item) => item.isOpenInvitation).toList();
    final accepted = _items
        .where((item) => item.status == MembershipStatus.active)
        .toList();
    final lapsed = _items
        .where(
          (item) =>
              item.status != MembershipStatus.active &&
              !item.isOpenInvitation &&
              (item.status == MembershipStatus.pending || item.isExpired),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Invitations')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Text(
              'Invitations for this verified email',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Only the email address verified for this account can accept. '
              'Pending invitations expire after 7 days.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_notice != null) ...[
              FarmerNoticeCard(notice: _notice!),
              const SizedBox(height: AppSpacing.lg),
            ],
            if (_loading)
              const _InvitationsLoading()
            else if (_unavailable)
              _InvitationsUnavailable(onRetry: _busy == null ? _load : null)
            else if (_failed)
              _InvitationsFailed(onRetry: _busy == null ? _load : null)
            else ...[
              if (pending.isEmpty && accepted.isEmpty && lapsed.isEmpty)
                const _NoInvitations()
              else ...[
                if (pending.isNotEmpty) ...[
                  _SectionHeading(text: 'Pending invitations'),
                  const SizedBox(height: AppSpacing.sm),
                  for (final item in pending) ...[
                    _PendingInvitationCard(
                      item: item,
                      busy: _busy == item.membershipId,
                      disabled: _busy != null && _busy != item.membershipId,
                      onAccept: () => _accept(item),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: AppSpacing.md),
                ],
                if (accepted.isNotEmpty) ...[
                  _SectionHeading(text: 'Shared with you'),
                  const SizedBox(height: AppSpacing.sm),
                  for (final item in accepted) ...[
                    _AcceptedInvitationCard(
                      item: item,
                      onOpen: () => _openAccepted(item),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: AppSpacing.md),
                ],
                if (lapsed.isNotEmpty) ...[
                  _LapsedInvitations(count: lapsed.length),
                  const SizedBox(height: AppSpacing.md),
                ],
              ],
              TextButton.icon(
                onPressed: _busy == null ? _load : null,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh invitations'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// True when the invitation payload carried a session summary for its batch.
///
/// A null `session` in the discovery payload means the batch row is missing or
/// withheld; the UI must say so rather than showing a blank or a guessed label.
bool sharedInvitationHasBatchSummary(IncubationMember item) =>
    item.batchSpecies != null || item.batchEggQuantity != null;

/// Batch reference plus any summary the invitation payload actually carries.
String sharedInvitationBatchSummary(IncubationMember item) {
  final id = item.exactSessionId?.value ?? item.sessionId?.toString();
  final parts = <String>[];
  if (id != null) parts.add('Batch #$id');
  final species = item.batchSpecies?.trim();
  if (species != null && species.isNotEmpty) parts.add(species);
  final quantity = item.batchEggQuantity;
  if (quantity != null && quantity >= 0) parts.add('$quantity eggs');
  return parts.isEmpty ? 'Shared incubation' : parts.join(' · ');
}

/// The role held by whoever created the invitation, when the server declares it.
///
/// Null means unknown. The UI never invents an inviter: an undeclared role
/// gets a neutral label that names no role. A server-declared role always wins.
String sharedInviterRoleLabel(IncubationMember item) {
  return switch (item.inviterRole) {
    AccessRole.owner => 'Invited by the batch owner',
    AccessRole.monitor => 'Invited by a monitor',
    null => 'Invited by the owner',
  };
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    );
  }
}

class _PendingInvitationCard extends StatelessWidget {
  const _PendingInvitationCard({
    required this.item,
    required this.busy,
    required this.disabled,
    required this.onAccept,
  });

  final IncubationMember item;
  final bool busy;
  final bool disabled;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('shared-invitation-${item.membershipId}'),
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
          Text(
            sharedInvitationBatchSummary(item),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _MetaLine(
            icon: Icons.workspace_premium_outlined,
            text: sharedInviterRoleLabel(item),
          ),
          const SizedBox(height: AppSpacing.xs),
          const _MetaLine(
            icon: Icons.visibility_outlined,
            text: 'Invited as monitor · view only',
          ),
          const SizedBox(height: AppSpacing.xs),
          _MetaLine(
            icon: Icons.event_busy_outlined,
            text: item.expiresAt == null
                ? 'Expiry date unavailable'
                : 'Expires ${_formatDate(item.expiresAt!)}',
          ),
          if (!sharedInvitationHasBatchSummary(item)) ...[
            const SizedBox(height: AppSpacing.xs),
            const _MetaLine(
              icon: Icons.lock_outline,
              text: 'Batch details are unavailable for this invitation.',
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: ElevatedButton(
              key: Key('shared-invitation-accept-${item.membershipId}'),
              onPressed: (busy || disabled) ? null : onAccept,
              child: busy
                  ? const _ButtonBusy(label: 'Accepting…')
                  : const Text('Accept invitation'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AcceptedInvitationCard extends StatelessWidget {
  const _AcceptedInvitationCard({required this.item, required this.onOpen});

  final IncubationMember item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final canOpen = item.exactSessionId != null || item.sessionId != null;
    return Container(
      key: Key('shared-invitation-${item.membershipId}'),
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
          Text(
            sharedInvitationBatchSummary(item),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          const _MetaLine(
            icon: Icons.check_circle_outline,
            text: 'Monitor access accepted',
          ),
          if (!sharedInvitationHasBatchSummary(item)) ...[
            const SizedBox(height: AppSpacing.xs),
            const _MetaLine(
              icon: Icons.lock_outline,
              text: 'Batch details are unavailable for this invitation.',
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          const _MetaLine(
            icon: Icons.visibility_outlined,
            text: 'You can monitor this incubation but cannot change it.',
          ),
          if (canOpen) ...[
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: Key('shared-invitation-open-${item.membershipId}'),
                onPressed: onOpen,
                child: const Text('Open incubation'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LapsedInvitations extends StatelessWidget {
  const _LapsedInvitations({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.peach,
        border: Border.all(color: AppColors.borderWarm),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Text(
        count == 1
            ? '1 invitation has expired or can no longer be accepted. Ask the '
                  'owner to send a new one.'
            : '$count invitations have expired or can no longer be accepted. '
                  'Ask the owner to send new ones.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.warning,
          fontWeight: FontWeight.w600,
          height: 1.4,
        ),
      ),
    );
  }
}

class _NoInvitations extends StatelessWidget {
  const _NoInvitations();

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
            Icons.mark_email_unread_outlined,
            size: 34,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No pending invitations',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Nothing has been shared with this verified email yet.',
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

class _InvitationsUnavailable extends StatelessWidget {
  const _InvitationsUnavailable({required this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('invitations-unavailable'),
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
            Icons.cloud_off_outlined,
            size: 34,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Invitations are not available yet',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'This app version cannot load shared invitations yet. Nothing has '
            'been accepted or changed.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton(
            key: const Key('invitations-retry'),
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

class _InvitationsFailed extends StatelessWidget {
  const _InvitationsFailed({required this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          'No invitation has been accepted or changed.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          key: const Key('invitations-retry'),
          onPressed: onRetry,
          child: const Text('Try again'),
        ),
      ],
    );
  }
}

class _InvitationsLoading extends StatelessWidget {
  const _InvitationsLoading();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Loading invitations',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ButtonBusy extends StatelessWidget {
  const _ButtonBusy({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(label),
      ],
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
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
