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
///
/// Every tone is dismissible by the farmer. A dismissal is local to this widget
/// instance: it only hides the card on screen and never deletes data, calls the
/// API or marks anything as resolved. A genuinely different notice (different
/// title/message) lifts the dismissal, so fresh feedback is never swallowed.
class FarmerNoticeCard extends StatefulWidget {
  const FarmerNoticeCard({super.key, required this.notice, this.titleKey});

  final FarmerNotice notice;
  final Key? titleKey;

  @override
  State<FarmerNoticeCard> createState() => _FarmerNoticeCardState();
}

class _FarmerNoticeCardState extends State<FarmerNoticeCard> {
  /// Card inner padding, kept identical to the previous layout.
  static const double _cardPadding = 16;

  /// Touch target for the close control. It stays 44x44 at every text scale.
  static const double _dismissTargetSize = 44;

  /// Tooltip and screen-reader text for the close control.
  static const String _dismissLabel = 'Dismiss';

  bool _dismissed = false;

  /// Identity of the notice this dismissal applies to. Changed copy counts as a
  /// new notice; a rebuild with the same copy keeps the farmer's dismissal.
  static String _contentOf(FarmerNotice notice) =>
      '${notice.title}\u0000${notice.message}';

  @override
  void didUpdateWidget(FarmerNoticeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_contentOf(oldWidget.notice) != _contentOf(widget.notice)) {
      _dismissed = false;
    }
  }

  void _dismiss() => setState(() => _dismissed = true);

  @override
  Widget build(BuildContext context) {
    if (_dismissed) {
      return const SizedBox.shrink();
    }
    final style = FarmerNoticeStyle.of(widget.notice.tone);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: style.surfaceColor,
          border: Border.all(color: style.borderColor),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          children: [
            // Notice text comes before the close control in the semantics tree,
            // so the message is read first and Dismiss is announced last.
            Padding(
              padding: const EdgeInsets.all(_cardPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Icon and close control share the card's top band, so the
                  // text below keeps the full width: at 320 px and 2.0 text
                  // scale it wraps taller instead of being squeezed sideways.
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: style.iconSurfaceColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(style.icon, color: style.iconColor, size: 26),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.notice.title,
                    key: widget.titleKey,
                    style: TextStyle(
                      color: style.titleColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.notice.message,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: _cardPadding,
              right: _cardPadding,
              child: SizedBox(
                width: _dismissTargetSize,
                height: _dismissTargetSize,
                // The tooltip is visual only; the button carries the same text
                // as its semantics label so it is announced exactly once.
                child: Tooltip(
                  message: _dismissLabel,
                  excludeFromSemantics: true,
                  child: IconButton(
                    onPressed: _dismiss,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: _dismissTargetSize,
                      height: _dismissTargetSize,
                    ),
                    iconSize: 22,
                    icon: Semantics(
                      label: _dismissLabel,
                      child: Icon(Icons.close, color: style.iconColor),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
