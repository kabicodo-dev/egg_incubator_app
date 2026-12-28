import 'package:flutter/material.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';

// ──────────────────────────────────────────────
// WARM BACKDROP
//
// The shared "store-quality" page background: a soft cream-to-peach gradient
// with two large, low-contrast curved shapes. Purely decorative - it carries
// no text, semantics, state or interaction, so the screens keep every string
// and behaviour they already had.
// ──────────────────────────────────────────────

class WarmBackground extends StatelessWidget {
  const WarmBackground({super.key, this.child});

  /// Optional content laid over the backdrop (usually a `Stack` child).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFBF7), AppColors.cream, AppColors.peach],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
      child: ClipRect(
        child: CustomPaint(
          painter: const _WarmShapesPainter(),
          child: child ?? const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Large leaf/circle shapes painted far below the text contrast threshold.
class _WarmShapesPainter extends CustomPainter {
  const _WarmShapesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final width = size.width;
    final height = size.height;

    // Top-right sun glow.
    canvas.drawCircle(
      Offset(width * 0.94, -height * 0.04),
      width * 0.62,
      Paint()..color = AppColors.primary.withValues(alpha: 0.10),
    );

    // Left mid soft orb.
    canvas.drawCircle(
      Offset(-width * 0.16, height * 0.34),
      width * 0.42,
      Paint()..color = AppColors.primaryDark.withValues(alpha: 0.05),
    );

    // Bottom-left curved leaf sweeping across the lower edge.
    final leaf = Path()
      ..moveTo(-width * 0.25, height * 1.15)
      ..quadraticBezierTo(
        width * 0.18,
        height * 0.74,
        width * 1.05,
        height * 1.02,
      )
      ..lineTo(width * 1.05, height * 1.15)
      ..close();
    canvas.drawPath(
      leaf,
      Paint()..color = AppColors.primary.withValues(alpha: 0.08),
    );
  }

  @override
  bool shouldRepaint(covariant _WarmShapesPainter oldDelegate) => false;
}
