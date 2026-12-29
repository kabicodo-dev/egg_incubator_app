import 'package:flutter/material.dart';

import '../../models/chamber_console_models.dart';
import '../../theme/app_theme.dart';

/// Icon + text badge for one [ActuatorObservation]. Every state is labelled;
/// colour is not the only signal.
class ActuatorObservationBadge extends StatelessWidget {
  const ActuatorObservationBadge({super.key, required this.observation});

  final ActuatorObservation observation;

  @override
  Widget build(BuildContext context) {
    final (foreground, surface, border, icon) = switch (observation) {
      ActuatorObservation.on => (
        AppColors.success,
        const Color(0xFFF0F7F0),
        const Color(0xFFB9D9BA),
        Icons.power_settings_new_rounded,
      ),
      ActuatorObservation.off => (
        AppColors.textSecondary,
        const Color(0xFFF4F1EB),
        const Color(0xFFDCD4C8),
        Icons.power_off_rounded,
      ),
      ActuatorObservation.unknown => (
        AppColors.textSecondary,
        const Color(0xFFF4F1EB),
        const Color(0xFFDCD4C8),
        Icons.help_outline_rounded,
      ),
      ActuatorObservation.stale => (
        AppColors.warning,
        const Color(0xFFFFF3DA),
        const Color(0xFFE8C27E),
        Icons.update_disabled_rounded,
      ),
      ActuatorObservation.fault => (
        AppColors.danger,
        const Color(0xFFFBEBEA),
        const Color(0xFFE8B4B1),
        Icons.error_outline_rounded,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 4),
          Text(
            observation.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable actuator status component.
///
/// Always shows the observed state. Requested state and command progress are
/// shown separately, and an acknowledgement explicitly says the physical state
/// is not verified.
class ActuatorStatusTile extends StatelessWidget {
  const ActuatorStatusTile({
    super.key,
    required this.status,
    this.leadingIcon = Icons.toggle_on_outlined,
  });

  final ActuatorStatus status;
  final IconData leadingIcon;

  @override
  Widget build(BuildContext context) {
    final requestedLines = <Widget>[];
    if (status.hasRequest ||
        status.commandPhase != ActuatorCommandPhase.none ||
        status.manualOverrideActive) {
      requestedLines.add(
        Text(
          'Requested: ${status.requested.label}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      );
      if (status.commandPhase != ActuatorCommandPhase.none) {
        final phaseColor = switch (status.commandPhase) {
          ActuatorCommandPhase.pending => AppColors.warning,
          ActuatorCommandPhase.acknowledged => AppColors.textSecondary,
          ActuatorCommandPhase.rejected => AppColors.danger,
          ActuatorCommandPhase.failed => AppColors.danger,
          ActuatorCommandPhase.none => AppColors.textSecondary,
        };
        requestedLines.add(
          Text(
            status.commandPhase.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: phaseColor,
            ),
          ),
        );
      }
      if (status.manualOverrideActive) {
        requestedLines.add(
          const Text(
            'Manual override active — automatic control is overridden.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.warning,
            ),
          ),
        );
      }
      if (status.requestedDiffersFromObserved) {
        requestedLines.add(
          const Text(
            'Observed state differs from the requested state.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        );
      }
      if (status.commandMessage != null &&
          status.commandMessage!.isNotEmpty) {
        requestedLines.add(
          Text(
            status.commandMessage!,
            style: const TextStyle(fontSize: 12, color: AppColors.danger),
          ),
        );
      }
    }

    final semantics =
        '${status.label}: observed ${status.observed.label}. '
        'Requested ${status.requested.label}.';

    return Semantics(
      label: semantics,
      container: true,
      child: Container(
        key: ValueKey('actuator-${status.id}'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderWarm),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(leadingIcon, size: 20, color: AppColors.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (status.detail != null &&
                          status.detail!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          status.detail!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ActuatorObservationBadge(observation: status.observed),
              ],
            ),
            if (requestedLines.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F1EB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDCD4C8)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < requestedLines.length; i++) ...[
                      if (i > 0) const SizedBox(height: 2),
                      requestedLines[i],
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
