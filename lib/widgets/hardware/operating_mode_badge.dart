import 'package:flutter/material.dart';

import 'chamber_status_pill.dart';

/// Shows whether the chamber's controller is automatic or overridden.
class OperatingModeBadge extends StatelessWidget {
  const OperatingModeBadge({
    super.key,
    required this.manualOverrideActive,
    this.labelKey,
  });

  final bool manualOverrideActive;
  final Key? labelKey;

  @override
  Widget build(BuildContext context) {
    return ChamberStatusPill(
      label: manualOverrideActive
          ? 'MANUAL OVERRIDE ACTIVE'
          : 'AUTOMATIC',
      icon: manualOverrideActive
          ? Icons.tune_rounded
          : Icons.auto_mode_rounded,
      tone: manualOverrideActive
          ? ChamberStatusTone.warning
          : ChamberStatusTone.neutral,
      labelKey: labelKey,
    );
  }
}
