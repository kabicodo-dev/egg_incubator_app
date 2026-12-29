import 'package:flutter/material.dart';

import '../../models/chamber_console_models.dart';
import '../../theme/app_theme.dart';

/// Top-of-console connection/loading/stale/fault/preview indicator.
class ConnectionStatusBanner extends StatelessWidget {
  const ConnectionStatusBanner({super.key, required this.snapshot});

  final HardwareConsoleSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final state = snapshot.connection;
    final (icon, foreground, surface, border, title, detail) = switch (state) {
      ConsoleConnectionState.loading => (
        Icons.hourglass_top_rounded,
        AppColors.textSecondary,
        const Color(0xFFF4F1EB),
        const Color(0xFFDCD4C8),
        'Loading device state',
        snapshot.connectionMessage ?? 'Waiting for chamber status…',
      ),
      ConsoleConnectionState.connected => (
        Icons.link_rounded,
        AppColors.success,
        const Color(0xFFF0F7F0),
        const Color(0xFFB9D9BA),
        'Connected',
        snapshot.connectionMessage ?? 'Receiving device updates.',
      ),
      ConsoleConnectionState.disconnected => (
        Icons.link_off_rounded,
        AppColors.textSecondary,
        const Color(0xFFF4F1EB),
        const Color(0xFFDCD4C8),
        'Disconnected',
        snapshot.connectionMessage ??
            'No device telemetry. Actuator states are unknown.',
      ),
      ConsoleConnectionState.stale => (
        Icons.update_disabled_rounded,
        AppColors.warning,
        const Color(0xFFFFF3DA),
        const Color(0xFFE8C27E),
        'Stale data',
        snapshot.connectionMessage ??
            'Last update is old. Current actuator and sensor states are not confirmed.',
      ),
      ConsoleConnectionState.fault => (
        Icons.error_outline_rounded,
        AppColors.danger,
        const Color(0xFFFBEBEA),
        const Color(0xFFE8B4B1),
        'Connection fault',
        snapshot.connectionMessage ??
            'The device connection reported a fault.',
      ),
      ConsoleConnectionState.preview => (
        Icons.science_outlined,
        AppColors.warning,
        const Color(0xFFFFF3DA),
        const Color(0xFFE8C27E),
        'Preview data',
        snapshot.connectionMessage ??
            'Sample values only — not connected to hardware.',
      ),
    };

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('connection-banner'),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: foreground, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    key: const ValueKey('connection-banner-title'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: const TextStyle(
                      fontSize: 12.5,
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
