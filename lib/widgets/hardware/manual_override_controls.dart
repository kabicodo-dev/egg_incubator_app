import 'package:flutter/material.dart';

import '../../controllers/chamber_console_controller.dart';
import '../../models/chamber_console_models.dart';
import '../../theme/app_theme.dart';
import 'chamber_status_pill.dart';

/// Manual override controls for one actuator.
///
/// Rendered only when the hardware contract allow-lists this actuator for
/// manual control. Enabling is explicit, the override is visibly labelled and
/// a Return to automatic action is always kept available when connected.
class ManualOverrideControls extends StatelessWidget {
  const ManualOverrideControls({
    super.key,
    required this.controller,
    required this.actuator,
  });

  final ChamberConsoleController controller;
  final ActuatorStatus actuator;

  @override
  Widget build(BuildContext context) {
    final availability = controller.manualOverrideAvailability(actuator.id);
    if (!availability.supported) return const SizedBox.shrink();

    final active = actuator.manualOverrideActive;
    final pending = actuator.commandPhase == ActuatorCommandPhase.pending;

    return Container(
      key: ValueKey('manual-override-${actuator.id}'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: active ? AppColors.peach : const Color(0xFFFAF8F4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active ? const Color(0xFFE8C27E) : AppColors.borderWarm,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(
                Icons.tune_rounded,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const Text(
                'Manual override',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              if (active)
                const ChamberStatusPill(
                  label: 'MANUAL OVERRIDE ACTIVE',
                  icon: Icons.warning_amber_rounded,
                  tone: ChamberStatusTone.warning,
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (!active) ...[
            const Text(
              'Manual control overrides automatic control for this actuator only after you enable it.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            if (availability.blockedReason != null) ...[
              const SizedBox(height: 6),
              Text(
                availability.blockedReason!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.warning,
                ),
              ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: ValueKey('enable-manual-${actuator.id}'),
              onPressed: availability.canEnableOrChange
                  ? () => controller.enableManualOverride(actuator.id)
                  : null,
              icon: const Icon(Icons.lock_open_rounded, size: 16),
              label: const Text('Enable manual override'),
            ),
          ] else ...[
            const Text(
              'Automatic control is overridden for this actuator. Sensor fault protection and safety interlocks still apply.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            if (availability.blockedReason != null) ...[
              const SizedBox(height: 6),
              Text(
                availability.blockedReason!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.warning,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: ValueKey('manual-on-${actuator.id}'),
                  onPressed: availability.canEnableOrChange && !pending
                      ? () => controller.setManualActuatorState(
                          actuator.id,
                          true,
                        )
                      : null,
                  child: const Text('Turn ON'),
                ),
                OutlinedButton(
                  key: ValueKey('manual-off-${actuator.id}'),
                  onPressed: availability.canEnableOrChange && !pending
                      ? () => controller.setManualActuatorState(
                          actuator.id,
                          false,
                        )
                      : null,
                  child: const Text('Turn OFF'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: ValueKey('return-auto-${actuator.id}'),
              onPressed: availability.canReturnToAutomatic && !pending
                  ? () => controller.returnToAutomatic(actuator.id)
                  : null,
              icon: const Icon(Icons.auto_mode_rounded, size: 16),
              label: const Text('Return to automatic'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
