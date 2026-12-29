import 'package:flutter/material.dart';

import '../../controllers/chamber_console_controller.dart';
import '../../models/chamber_console_models.dart';
import '../../theme/app_theme.dart';
import 'chamber_status_pill.dart';

/// Brooder lifecycle status (state label, meaning and brooder day).
class BrooderLifecycleStatus extends StatelessWidget {
  const BrooderLifecycleStatus({
    super.key,
    required this.lifecycle,
    required this.day,
    this.labelKey = const ValueKey('brooder-lifecycle-label'),
  });

  final BrooderLifecycleState lifecycle;
  final int? day;
  final Key? labelKey;

  @override
  Widget build(BuildContext context) {
    final (icon, tone) = switch (lifecycle) {
      BrooderLifecycleState.idle => (
        Icons.radio_button_unchecked_rounded,
        ChamberStatusTone.neutral,
      ),
      BrooderLifecycleState.starting => (
        Icons.hourglass_top_rounded,
        ChamberStatusTone.warning,
      ),
      BrooderLifecycleState.brooding => (
        Icons.check_circle_outline_rounded,
        ChamberStatusTone.success,
      ),
      BrooderLifecycleState.stopping => (
        Icons.hourglass_bottom_rounded,
        ChamberStatusTone.warning,
      ),
      BrooderLifecycleState.stopped => (
        Icons.stop_circle_outlined,
        ChamberStatusTone.neutral,
      ),
      BrooderLifecycleState.fault => (
        Icons.error_outline_rounded,
        ChamberStatusTone.danger,
      ),
      BrooderLifecycleState.unknown => (
        Icons.help_outline_rounded,
        ChamberStatusTone.neutral,
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Brooder lifecycle',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            ChamberStatusPill(
              label: lifecycle.label,
              icon: icon,
              tone: tone,
              labelKey: labelKey,
            ),
            Text(
              'Brooder day: ${day == null ? '—' : 'Day $day'}',
              key: const ValueKey('brooder-day-label'),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          lifecycle.description,
          key: const ValueKey('brooder-lifecycle-description'),
          style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
        ),
      ],
    );
  }
}

/// Explicit brooder start/stop actions.
///
/// Start is offered only in IDLE/STOPPED and always requires the operator to
/// confirm physical transfer of hatchlings in a dialog. Nothing starts from
/// the incubation countdown.
class BrooderLifecycleControls extends StatelessWidget {
  const BrooderLifecycleControls({super.key, required this.controller});

  final ChamberConsoleController controller;

  Future<void> _confirmStart(BuildContext context) async {
    var transferConfirmed = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Confirm physical transfer'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Start the brooder only after the hatchlings have been physically moved into the brooder chamber.',
                ),
                const SizedBox(height: 8),
                const Text(
                  'The brooder is independent of the incubator and does not start automatically from the incubation countdown.',
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  key: const ValueKey('confirm-physical-transfer'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: transferConfirmed,
                  onChanged: (value) {
                    setDialogState(() => transferConfirmed = value ?? false);
                  },
                  title: const Text(
                    'I confirm the hatchlings are physically in the brooder',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('confirm-start-brooder-button'),
              onPressed: transferConfirmed
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                foregroundColor: Colors.white,
              ),
              child: const Text('Start brooder'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await controller.startBrooder(transferConfirmed: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final lifecycle = controller.snapshot.brooder.lifecycle;
        final blockReason = controller.commandBlockReason;
        final canStart = lifecycle.canRequestStart && blockReason == null;
        final canStop = lifecycle.canRequestStop && blockReason == null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('start-brooding-button'),
                  onPressed: canStart ? () => _confirmStart(context) : null,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start brooding'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryDark,
                    foregroundColor: Colors.white,
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('stop-brooder-button'),
                  onPressed: canStop ? controller.stopBrooder : null,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('Stop brooder'),
                ),
              ],
            ),
            if (lifecycle.isBusy) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      lifecycle == BrooderLifecycleState.starting
                          ? 'Waiting for start acknowledgement…'
                          : 'Waiting for stop acknowledgement…',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (blockReason != null) ...[
              const SizedBox(height: 8),
              Text(
                blockReason,
                key: const ValueKey('brooder-command-block-reason'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.warning,
                ),
              ),
            ] else if (lifecycle == BrooderLifecycleState.unknown) ...[
              const SizedBox(height: 8),
              const Text(
                'Lifecycle actions are disabled until the device state is established.',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.warning,
                ),
              ),
            ] else if (lifecycle.canRequestStart) ...[
              const SizedBox(height: 8),
              const Text(
                'Starts only after you confirm physical transfer. Never starts automatically from the incubation countdown.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ] else if (lifecycle == BrooderLifecycleState.fault) ...[
              const SizedBox(height: 8),
              const Text(
                'A brooder fault exists. Stop brooder remains available as the safe-direction request.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ],
        );
      },
    );
  }
}
