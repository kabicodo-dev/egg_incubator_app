import 'package:flutter/material.dart';
import '../../models/farmer_notice.dart';
import '../../theme/app_theme.dart';

/// Visual treatment for one [FarmerNoticeTone].
///
/// Every notice in the app renders through [FarmerNoticeCard], so this is the
/// single source of truth for notice colours. Each tone carries a foreground
/// (icon + heading), a solid tinted surface, a border and a solid icon chip.
/// Surfaces are opaque rather than alpha tints so a notice looks the same on
/// the cream page, a white card or a dialog.
class FarmerNoticeStyle {
  const FarmerNoticeStyle({
    required this.icon,
    required this.iconColor,
    required this.titleColor,
    required this.surfaceColor,
    required this.borderColor,
    required this.iconSurfaceColor,
  });

  /// Icon that repeats the tone in words + shape, never colour alone.
  final IconData icon;

  /// Icon colour inside the icon chip.
  final Color iconColor;

  /// Heading colour. Errors and warnings are tinted; information stays dark
  /// neutral so a placeholder never reads as a failure.
  final Color titleColor;

  /// Opaque tinted card surface.
  final Color surfaceColor;

  /// Card border, a stronger tint of the same hue.
  final Color borderColor;

  /// Opaque tint behind the icon.
  final Color iconSurfaceColor;

  /// Red treatment: a failed or unconfirmed action must read as an error.
  static const error = FarmerNoticeStyle(
    icon: Icons.error_outline,
    iconColor: AppColors.danger,
    titleColor: AppColors.danger,
    surfaceColor: Color(0xFFFBEBEA),
    borderColor: Color(0xFFE8B4B1),
    iconSurfaceColor: Color(0xFFF6D9D6),
  );

  /// Amber treatment: something needs attention but has not failed.
  static const warning = FarmerNoticeStyle(
    icon: Icons.warning_amber_rounded,
    iconColor: AppColors.warning,
    titleColor: AppColors.warning,
    surfaceColor: Color(0xFFFFF3DA),
    borderColor: Color(0xFFE8C27E),
    iconSurfaceColor: Color(0xFFFFE6B3),
  );

  /// Green treatment: only for a substantiated saved/completed outcome.
  static const success = FarmerNoticeStyle(
    icon: Icons.check_circle_outline,
    iconColor: AppColors.success,
    titleColor: AppColors.success,
    surfaceColor: Color(0xFFF0F7F0),
    borderColor: Color(0xFFB9D9BA),
    iconSurfaceColor: Color(0xFFE3F0E3),
  );

  /// Warm neutral treatment: information and "not available yet" placeholders.
  /// It deliberately avoids red and keeps the heading in primary text colour so
  /// the card reads as an explanation, not a disabled or broken control.
  static const information = FarmerNoticeStyle(
    icon: Icons.info_outline,
    iconColor: AppColors.textSecondary,
    titleColor: AppColors.textPrimary,
    surfaceColor: Color(0xFFF4F1EB),
    borderColor: Color(0xFFDCD4C8),
    iconSurfaceColor: Color(0xFFE9E4DB),
  );

  static FarmerNoticeStyle of(FarmerNoticeTone tone) => switch (tone) {
    FarmerNoticeTone.error => error,
    FarmerNoticeTone.warning => warning,
    FarmerNoticeTone.success => success,
    FarmerNoticeTone.information => information,
  };
}

/// Separate, accessible outcome/status card. Colour always has an icon + words.
class FarmerNoticeCard extends StatelessWidget {
  const FarmerNoticeCard({super.key, required this.notice, this.titleKey});
  final FarmerNotice notice;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    final style = FarmerNoticeStyle.of(notice.tone);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: style.surfaceColor,
          border: Border.all(color: style.borderColor),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: style.iconSurfaceColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(style.icon, color: style.iconColor, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notice.title,
                    key: titleKey,
                    style: TextStyle(
                      color: style.titleColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    notice.message,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
