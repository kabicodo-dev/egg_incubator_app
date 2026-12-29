import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

enum ChamberStatusTone { neutral, active, success, warning, danger }

/// Opaque, icon + text status pill used by chamber/lifecycle indicators.
/// Colour is never the only signal.
class ChamberStatusPill extends StatelessWidget {
  const ChamberStatusPill({
    super.key,
    required this.label,
    required this.icon,
    this.tone = ChamberStatusTone.neutral,
    this.labelKey,
  });

  final String label;
  final IconData icon;
  final ChamberStatusTone tone;
  final Key? labelKey;

  @override
  Widget build(BuildContext context) {
    final (foreground, surface, border) = switch (tone) {
      ChamberStatusTone.neutral => (
        AppColors.textSecondary,
        const Color(0xFFF4F1EB),
        const Color(0xFFDCD4C8),
      ),
      ChamberStatusTone.active => (
        AppColors.primaryDark,
        AppColors.peach,
        const Color(0xFFE8C27E),
      ),
      ChamberStatusTone.success => (
        AppColors.success,
        const Color(0xFFF0F7F0),
        const Color(0xFFB9D9BA),
      ),
      ChamberStatusTone.warning => (
        AppColors.warning,
        const Color(0xFFFFF3DA),
        const Color(0xFFE8C27E),
      ),
      ChamberStatusTone.danger => (
        AppColors.danger,
        const Color(0xFFFBEBEA),
        const Color(0xFFE8B4B1),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              key: labelKey,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
