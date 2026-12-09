import 'package:flutter/material.dart';

import '../../models/shared_incubation_access_models.dart';
import '../../theme/app_theme.dart';

/// Persistent, non-error banner shown to a monitor viewing a shared incubator.
///
/// The wording is deliberately informational: monitor access is not a fault,
/// and this banner never carries a destructive or error treatment.
class MonitorBanner extends StatelessWidget {
  const MonitorBanner({super.key, required this.ownerLabel});

  final String ownerLabel;

  @override
  Widget build(BuildContext context) {
    final owner = sharedOwnerDisplayLabel(ownerLabel);
    final message = "Viewing $owner's incubator — monitor access. View only.";

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: "Monitor access. Viewing $owner's incubator. View only.",
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.peach,
          border: Border.all(color: AppColors.borderWarm),
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline, size: 20, color: AppColors.warning),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
