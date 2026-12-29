import 'package:flutter/material.dart';

import '../../models/chamber_console_models.dart';
import '../../models/farmer_notice.dart';
import '../../theme/app_theme.dart';
import '../common/farmer_notice_card.dart';

/// Persistent fault/interlock notice. Unlike the dismissible feedback card,
/// a device fault stays visible while the device reports it.
class FaultIndicatorCard extends StatelessWidget {
  const FaultIndicatorCard({super.key, required this.fault});

  final ChamberFault fault;

  @override
  Widget build(BuildContext context) {
    final isFault = fault.severity == ChamberFaultSeverity.fault;
    final style = FarmerNoticeStyle.of(
      isFault ? FarmerNoticeTone.error : FarmerNoticeTone.warning,
    );
    return Semantics(
      liveRegion: true,
      child: Container(
        key: ValueKey('fault-${fault.id}'),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: style.surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: style.borderColor),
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
              child: Icon(style.icon, color: style.iconColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${fault.chamber.label} · ${fault.title}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: style.titleColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    fault.message,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: AppColors.textPrimary,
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
