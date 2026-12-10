import 'package:flutter/material.dart';

import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:egg_incubator_app/widgets/common/status_badge.dart';

import 'shared_access_contract.dart';

/// Why a notification tap did not open a batch.
///
/// A notification can be a pure access event, a stale row, or point at a batch
/// this account may no longer read. The host reports that here so the list can
/// stay in place and explain, instead of pushing a detail screen that can only
/// show a generic "Incubation unavailable" error.
enum NotificationOpenResult {
  /// The host opened the exact batch (owner or monitor view).
  opened,

  /// The notification carries no batch reference at all.
  noBatch,

  /// The batch is readable only after the pending invitation is accepted.
  pendingInvitation,

  /// A batch reference exists but it is no longer shared with this account.
  notShared,

  /// The batch reference could not be resolved for this account.
  notAvailable,

  /// The host could not sign in or reach the workspace for this tap.
  openUnavailable,
}

/// Owner and recipient notification center for shared-incubator access.
///
/// Notifications are persistent records, not snackbars. Actionable
/// [NotificationType.resultPending] items can be approved or disapproved
/// inline after a confirmation dialog. [NotificationType.invitation] items
/// carry an Accept action for the recipient; acceptance is the same server RPC
/// used by the Invitations screen. The screen never navigates away by itself
/// after an action; the account stays in the list.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.controller,
    required this.onOpenIncubation,
    this.canReviewSession,
    this.onOpenExactSession,
    this.invitations,
  });

  final SharedAccessApi controller;
  final ValueChanged<int> onOpenIncubation;
  final Future<bool> Function(int)? canReviewSession;

  /// Opens a notification's exact batch. The result says whether anything was
  /// actually opened; anything else is explained in this list, never on a
  /// dead-end screen.
  final Future<NotificationOpenResult> Function(IncubationNotification)?
  onOpenExactSession;

  /// Optional recipient port. When omitted, a controller that also implements
  /// `SharedInvitationsApi` (such as the shared access controller) is used, so
  /// the existing owner screen wiring keeps working unchanged.
  final SharedInvitationsApi? invitations;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<IncubationNotification> _notifications =
      const <IncubationNotification>[];
  final Set<String> _actionedIds = <String>{};
  final Set<String> _acceptedInvitationIds = <String>{};
  bool _loading = true;
  bool _loadFailed = false;
  String? _busyId;
  FarmerNotice? _notice;
  Set<int> _ownerSessions = {};

  SharedInvitationsApi? get _invitations {
    final explicit = widget.invitations;
    if (explicit != null) return explicit;
    final controller = widget.controller;
    return controller is SharedInvitationsApi
        ? controller as SharedInvitationsApi
        : null;
  }

  @override
  void initState() {
    super.initState();
    _load(showLoading: true);
  }

  Future<void> _load({
    bool showLoading = false,
    bool keepNotice = false,
  }) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _notice = null;
      });
    }

    try {
      final items = await widget.controller.listNotifications(limit: 50);
      final ownerSessions = <int>{};
      for (final id
          in items.map((item) => item.sessionId).whereType<int>().toSet()) {
        try {
          if (await widget.canReviewSession?.call(id) == true) {
            ownerSessions.add(id);
          }
        } catch (_) {
          // Missing role evidence must not expose review controls.
        }
      }
      if (!mounted) return;
      final sorted = List<IncubationNotification>.of(items)..sort(_newestFirst);
      setState(() {
        _notifications = [
          for (final item in sorted)
            _actionedIds.contains(item.id)
                ? _withState(item, NotificationState.actioned)
                : item,
        ];
        _ownerSessions = ownerSessions;
        _loading = false;
        _loadFailed = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
        if (!keepNotice) {
          _notice = FarmerNotice(
            title: 'Notifications not loaded',
            message: sharedAccessDisplayMessage(error),
            tone: FarmerNoticeTone.error,
          );
        }
      });
    }
  }

  Future<void> _open(IncubationNotification notification) async {
    if (notification.actionState == NotificationState.unread) {
      _replaceState(notification.id, NotificationState.read);
      try {
        await widget.controller.markNotification(
          notification.id,
          NotificationState.read,
        );
      } catch (error) {
        if (!mounted) return;
        setState(
          () => _notice = FarmerNotice(
            title: 'Read state not saved',
            message: sharedAccessDisplayMessage(error),
            tone: FarmerNoticeTone.warning,
          ),
        );
      }
    }

    if (!mounted) return;
    final openExact = widget.onOpenExactSession;
    if (openExact != null) {
      NotificationOpenResult result;
      try {
        result = await openExact(notification);
      } catch (_) {
        // The host failed before it could navigate. Keep the list and explain
        // rather than leaving the farmer on a screen that claims unavailable.
        result = NotificationOpenResult.openUnavailable;
      }
      if (!mounted) return;
      _explainOpenResult(result);
      return;
    }
    if (notification.sessionId != null) {
      widget.onOpenIncubation(notification.sessionId!);
      return;
    }
    // No exact target and no legacy id: say so instead of silently doing
    // nothing when the row is tapped.
    _explainOpenResult(NotificationOpenResult.noBatch);
  }

  /// Explains in place why a tap did not open a batch. Information tone only:
  /// nothing failed, the notification simply has no readable target.
  void _explainOpenResult(NotificationOpenResult result) {
    final notice = switch (result) {
      NotificationOpenResult.opened => null,
      NotificationOpenResult.noBatch => const FarmerNotice(
        title: 'No batch to open',
        message: 'This notification has no batch to open.',
        tone: FarmerNoticeTone.information,
      ),
      NotificationOpenResult.pendingInvitation => const FarmerNotice(
        title: 'Invitation not accepted yet',
        message: 'Accept this invitation first, then open the batch.',
        tone: FarmerNoticeTone.information,
      ),
      NotificationOpenResult.notShared => const FarmerNotice(
        title: 'Batch no longer shared',
        message: 'That batch is no longer shared with you.',
        tone: FarmerNoticeTone.information,
      ),
      NotificationOpenResult.notAvailable => const FarmerNotice(
        title: 'Batch not available',
        message: 'That batch is not available for this account now.',
        tone: FarmerNoticeTone.information,
      ),
      NotificationOpenResult.openUnavailable => const FarmerNotice(
        title: 'Batch not opened',
        message:
            'Sign in to SmartHatch and check your connection, then try again.',
        tone: FarmerNoticeTone.information,
      ),
    };
    if (notice == null) return;
    setState(() => _notice = notice);
  }

  /// Recipient accepts an invitation from its notification. Uses the same
  /// server RPC as the Invitations screen and never retries silently.
  Future<void> _acceptInvitation(IncubationNotification notification) async {
    if (_busyId != null) return;
    final invitations = _invitations;
    if (invitations == null) {
      setState(
        () => _notice = const FarmerNotice(
          title: 'Invitation not available',
          message:
              'This app version cannot accept invitations. Open Invitations '
              'to check the latest status.',
          tone: FarmerNoticeTone.warning,
        ),
      );
      return;
    }

    final membershipId = notification.matchingMembershipId;
    if (membershipId == null) {
      setState(
        () => _notice = const FarmerNotice(
          title: 'Invitation not available',
          message:
              'This notification does not include an invitation reference. '
              'Open Invitations to check its status.',
          tone: FarmerNoticeTone.error,
        ),
      );
      return;
    }

    setState(() {
      _busyId = notification.id;
      _notice = null;
    });

    try {
      final accepted = await invitations.acceptInvitation(membershipId);
      if (accepted.status != MembershipStatus.active) {
        throw const SharedAccessException(SharedAccessFailure.unavailable);
      }
      if (!mounted) return;
      _acceptedInvitationIds.add(notification.id);
      _actionedIds.add(notification.id);
      _replaceState(notification.id, NotificationState.actioned);
      setState(() {
        _busyId = null;
        _notice = const FarmerNotice(
          title: 'Invitation accepted',
          message: 'You can now open this shared incubation as a monitor.',
          tone: FarmerNoticeTone.success,
        );
      });
      try {
        await widget.controller.markNotification(
          notification.id,
          NotificationState.actioned,
        );
      } catch (_) {
        // The acceptance already succeeded. A failed state update is
        // reconciled on the next load rather than claiming it failed.
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _notice = FarmerNotice(
          title: 'Invitation not accepted',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  Future<void> _approve(IncubationNotification notification) async {
    if (!_ownerSessions.contains(notification.sessionId)) return;
    final resultId = _resultIdOf(notification);
    if (resultId == null) {
      _showMissingResult();
      return;
    }

    final eggs = _payloadInt(notification.payload['eggs_hatched']);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Approve this result?'),
          content: Text(
            '${eggs == null ? 'The monitor recorded a hatch result. ' : 'The monitor recorded $eggs hatched eggs. '}'
            'Approving marks this batch as Completed and records you as the '
            'reviewer. It does not send a Stop command to the incubator.',
          ),
          actions: [
            TextButton(
              key: const Key('shared-access-cancel-approve'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('shared-access-confirm-approve'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Approve result'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;
    await _review(notification, resultId: resultId, approve: true, note: null);
  }

  Future<void> _disapprove(IncubationNotification notification) async {
    if (!_ownerSessions.contains(notification.sessionId)) return;
    final resultId = _resultIdOf(notification);
    if (resultId == null) {
      _showMissingResult();
      return;
    }

    var reason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Disapprove this result?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'The batch will not be marked Completed. The monitor can '
                'submit a corrected count, and the original submission stays '
                'visible.',
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const Key('shared-access-disapprove-reason'),
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (value) => reason = value,
                decoration: InputDecoration(
                  labelText: 'Reason (optional)',
                  hintText: 'Tell the monitor what needs correcting.',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const Key('shared-access-cancel-disapprove'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              key: const Key('shared-access-confirm-disapprove'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Disapprove result'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;
    final trimmed = reason.trim();
    await _review(
      notification,
      resultId: resultId,
      approve: false,
      note: trimmed.isEmpty ? null : trimmed,
    );
  }

  Future<void> _review(
    IncubationNotification notification, {
    required String resultId,
    required bool approve,
    required String? note,
  }) async {
    setState(() {
      _busyId = notification.id;
      _notice = null;
    });

    try {
      final result = await widget.controller.reviewResult(
        resultId: resultId,
        approve: approve,
        note: note,
      );
      if (result.resultId != resultId ||
          result.sessionId != notification.sessionId ||
          result.status !=
              (approve ? ResultStatus.approved : ResultStatus.returned)) {
        throw const SharedAccessException(SharedAccessFailure.unavailable);
      }
      if (!mounted) return;

      _actionedIds.add(notification.id);
      _replaceState(notification.id, NotificationState.actioned);
      setState(() {
        _busyId = null;
        _notice = approve
            ? const FarmerNotice(
                title: 'Result approved',
                message:
                    'The batch is now marked Completed. This did not send a '
                    'Stop command to the incubator.',
                tone: FarmerNoticeTone.success,
              )
            : const FarmerNotice(
                title: 'Result returned',
                message:
                    'The monitor can submit a corrected count. The original '
                    'submission stays visible.',
                tone: FarmerNoticeTone.warning,
              );
      });

      try {
        await widget.controller.markNotification(
          notification.id,
          NotificationState.actioned,
        );
      } catch (_) {
        // The review already completed. A failed state update is reconciled
        // on the next load rather than claiming the review failed.
      }

      if (!mounted) return;
      await _load(keepNotice: true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _notice = FarmerNotice(
          title: approve
              ? 'Result was not approved'
              : 'Result was not returned',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  void _showMissingResult() {
    setState(
      () => _notice = const FarmerNotice(
        title: 'Result not available',
        message:
            'This notification does not include a result reference. Open the '
            'batch to review it.',
        tone: FarmerNoticeTone.error,
      ),
    );
  }

  void _replaceState(String id, NotificationState state) {
    if (!mounted) return;
    setState(() {
      _notifications = [
        for (final item in _notifications)
          item.id == id ? _withState(item, state) : item,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            key: const Key('shared-access-notifications-refresh'),
            tooltip: 'Refresh notifications',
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
                'Updates for your incubations',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Notifications stay here until you act on them.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (_notice != null) ...[
                FarmerNoticeCard(notice: _notice!),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (_loading)
                const _NotificationsLoading()
              else if (_loadFailed && _notifications.isEmpty)
                const _NotificationsLoadFailure()
              else if (_notifications.isEmpty)
                const _EmptyNotifications()
              else
                for (final notification in _notifications) ...[
                  _NotificationCard(
                    notification: notification,
                    busy: _busyId == notification.id,
                    acceptConfirmed: _acceptedInvitationIds.contains(
                      notification.id,
                    ),
                    showActions:
                        _ownerSessions.contains(notification.sessionId) &&
                        notification.type == NotificationType.resultPending &&
                        notification.actionState !=
                            NotificationState.actioned &&
                        !_actionedIds.contains(notification.id),
                    showInviteAction:
                        notification.type == NotificationType.invitation &&
                        _invitations != null &&
                        notification.actionState !=
                            NotificationState.actioned &&
                        !_actionedIds.contains(notification.id) &&
                        !_acceptedInvitationIds.contains(notification.id),
                    onOpen: () => _open(notification),
                    onApprove: () => _approve(notification),
                    onDisapprove: () => _disapprove(notification),
                    onAcceptInvitation: () => _acceptInvitation(notification),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.busy,
    required this.acceptConfirmed,
    required this.showActions,
    required this.showInviteAction,
    required this.onOpen,
    required this.onApprove,
    required this.onDisapprove,
    required this.onAcceptInvitation,
  });

  final IncubationNotification notification;
  final bool busy;

  /// The acceptance RPC succeeded for this invitation in this session. Without
  /// this server evidence the badge never claims acceptance.
  final bool acceptConfirmed;
  final bool showActions;
  final bool showInviteAction;
  final VoidCallback onOpen;
  final VoidCallback onApprove;
  final VoidCallback onDisapprove;
  final VoidCallback onAcceptInvitation;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _iconFor(notification.type);
    final unread = notification.actionState == NotificationState.unread;
    final actioned = notification.actionState == NotificationState.actioned;

    return Container(
      key: Key('shared-access-notification-${notification.id}'),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border.all(color: AppColors.borderWarm),
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: busy ? null : onOpen,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              _titleFor(notification.type),
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                            ),
                          ),
                          if (unread) ...[
                            const SizedBox(width: AppSpacing.sm),
                            Semantics(
                              label: 'Unread',
                              child: Container(
                                width: 10,
                                height: 10,
                                margin: const EdgeInsets.only(top: 6),
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryDark,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _formatTime(notification.createdAt),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (actioned) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Align(
                          alignment: Alignment.centerLeft,
                          child:
                              notification.type ==
                                      NotificationType.invitation &&
                                  !acceptConfirmed
                              ? const StatusBadge(
                                  label: 'Handled',
                                  color: AppColors.textSecondary,
                                  icon: Icons.task_alt,
                                )
                              : StatusBadge(
                                  label:
                                      notification.type ==
                                          NotificationType.invitation
                                      ? 'Accepted'
                                      : 'Reviewed',
                                  color: AppColors.success,
                                  icon: Icons.check_circle_outline,
                                ),
                        ),
                      ],
                      if (showInviteAction) ...[
                        const SizedBox(height: AppSpacing.md),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ElevatedButton(
                            key: Key(
                              'shared-access-accept-invitation-'
                              '${notification.id}',
                            ),
                            onPressed: busy ? null : onAcceptInvitation,
                            child: Text(
                              busy ? 'Accepting…' : 'Accept invitation',
                            ),
                          ),
                        ),
                      ],
                      if (showActions) ...[
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            ElevatedButton(
                              key: Key(
                                'shared-access-approve-${notification.id}',
                              ),
                              onPressed: busy ? null : onApprove,
                              child: const Text('Approve'),
                            ),
                            OutlinedButton(
                              key: Key(
                                'shared-access-disapprove-${notification.id}',
                              ),
                              onPressed: busy ? null : onDisapprove,
                              child: const Text('Disapprove'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications();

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
            Icons.notifications_none,
            size: 34,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No notifications yet.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Result reviews and access updates will appear here.',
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

class _NotificationsLoadFailure extends StatelessWidget {
  const _NotificationsLoadFailure();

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
        'Pull down or use Refresh to try loading notifications again. '
        'No notification has been dismissed or changed.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.textSecondary,
          height: 1.4,
        ),
      ),
    );
  }
}

class _NotificationsLoading extends StatelessWidget {
  const _NotificationsLoading();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Loading notifications',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

int _newestFirst(IncubationNotification a, IncubationNotification b) {
  final aTime = a.createdAt;
  final bTime = b.createdAt;
  if (aTime == null && bTime == null) return 0;
  if (aTime == null) return 1;
  if (bTime == null) return -1;
  return bTime.compareTo(aTime);
}

IncubationNotification _withState(
  IncubationNotification notification,
  NotificationState state,
) {
  return IncubationNotification(
    id: notification.id,
    type: notification.type,
    sessionId: notification.sessionId,
    exactSessionId: notification.exactSessionId,
    actionState: state,
    createdAt: notification.createdAt,
    payload: notification.payload,
  );
}

String? _resultIdOf(IncubationNotification notification) {
  final value = notification.payload['result_id'];
  if (value is String && value.trim().isNotEmpty) return value.trim();
  return null;
}

int? _payloadInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String _titleFor(NotificationType type) {
  return switch (type) {
    NotificationType.resultPending => 'Hatch result waiting for review',
    NotificationType.resultApproved => 'Hatch result approved',
    NotificationType.resultReturned => 'Hatch result returned',
    NotificationType.invitation => 'Monitor invitation',
    NotificationType.invitationAccepted => 'Invitation accepted',
    NotificationType.accessRevoked => 'Monitor access revoked',
    NotificationType.invitationExpired => 'Invitation expired',
    NotificationType.unknown => 'Notification',
  };
}

(IconData, Color) _iconFor(NotificationType type) {
  return switch (type) {
    NotificationType.resultPending => (
      Icons.fact_check_outlined,
      AppColors.warning,
    ),
    NotificationType.resultApproved => (
      Icons.check_circle_outline,
      AppColors.success,
    ),
    NotificationType.resultReturned => (Icons.undo, AppColors.warning),
    NotificationType.invitation => (Icons.mail_outline, AppColors.primaryDark),
    NotificationType.invitationAccepted => (
      Icons.person_add_alt_1_outlined,
      AppColors.success,
    ),
    NotificationType.accessRevoked => (
      Icons.person_remove_outlined,
      AppColors.textSecondary,
    ),
    NotificationType.invitationExpired => (
      Icons.timer_off_outlined,
      AppColors.warning,
    ),
    NotificationType.unknown => (
      Icons.notifications_none,
      AppColors.textSecondary,
    ),
  };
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

String _formatTime(DateTime? createdAt) {
  if (createdAt == null) return 'Time unavailable';
  final local = createdAt.toLocal();
  final now = DateTime.now();
  final difference = now.difference(local);

  if (difference.isNegative) return _formatDate(local);
  if (difference.inMinutes < 1) return 'Just now';
  if (difference.inMinutes < 60) return '${difference.inMinutes} min ago';
  if (difference.inHours < 24) return '${difference.inHours} h ago';
  if (difference.inDays == 1) return 'Yesterday';
  if (difference.inDays < 7) return '${difference.inDays} days ago';
  return _formatDate(local);
}

String _formatDate(DateTime date) {
  final month = _monthNames[date.month - 1];
  return '${date.day} $month ${date.year}';
}
