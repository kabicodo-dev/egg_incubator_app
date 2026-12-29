import 'package:flutter/material.dart';

import '../../controllers/chamber_console_controller.dart';
import '../../models/chamber_console_models.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/farmer_notice_card.dart';
import '../../widgets/hardware/brooder_control_panel.dart';
import '../../widgets/hardware/connection_status_banner.dart';
import '../../widgets/hardware/fault_indicator_card.dart';
import '../../widgets/hardware/incubator_control_panel.dart';

/// SmartHatch Hardware Console: independent Incubator Control and Brooder
/// Control sections.
///
/// The console consumes [ChamberConsoleController], which talks to a
/// transport-agnostic `ChamberControlPort`. No serial/ESP32 command adapter is
/// bound yet: the default page uses explicitly labelled preview data until the
/// approved hardware map, lifecycle contract and protocol specification are
/// supplied. Supply a controller in tests or when the adapter is ready.
class ChamberConsolePage extends StatefulWidget {
  const ChamberConsolePage({super.key, this.controller});

  final ChamberConsoleController? controller;

  @override
  State<ChamberConsolePage> createState() => _ChamberConsolePageState();
}

class _ChamberConsolePageState extends State<ChamberConsolePage> {
  late final ChamberConsoleController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? ChamberConsoleController.preview();
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        title: const Text(
          'Hardware Console',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final snapshot = _controller.snapshot;
            final notice = _controller.notice;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ConnectionStatusBanner(snapshot: snapshot),
                      const SizedBox(height: 12),
                      if (snapshot.connection == ConsoleConnectionState.loading)
                        const _LoadingChamberState()
                      else ...[
                        for (final fault in snapshot.faults) ...[
                          FaultIndicatorCard(fault: fault),
                          const SizedBox(height: 8),
                        ],
                        if (notice != null) ...[
                          FarmerNoticeCard(
                            key: ValueKey(
                              'action-notice-${_controller.noticeRevision}',
                            ),
                            notice: notice,
                          ),
                          const SizedBox(height: 8),
                        ],
                        IncubatorControlPanel(
                          controller: _controller,
                          chamber: snapshot.incubator,
                          capabilities: snapshot.capabilities,
                        ),
                        const SizedBox(height: 16),
                        BrooderControlPanel(
                          controller: _controller,
                          chamber: snapshot.brooder,
                          capabilities: snapshot.capabilities,
                        ),
                        if (snapshot.previewData) ...[
                          const SizedBox(height: 14),
                          const Text(
                            'Preview uses sample values. Actuator commands stay unbound until the approved hardware map, lifecycle contract and protocol specification are integrated.',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.35,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LoadingChamberState extends StatelessWidget {
  const _LoadingChamberState();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('chamber-console-loading'),
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: const Column(
        children: [
          SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          SizedBox(height: 12),
          Text(
            'Loading chamber state…',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
