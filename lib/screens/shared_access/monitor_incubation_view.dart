import 'package:flutter/material.dart';

import 'package:egg_incubator_app/models/farmer_notice.dart';
import 'package:egg_incubator_app/models/shared_incubation_access_models.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/widgets/common/farmer_notice_card.dart';
import 'package:egg_incubator_app/widgets/shared_access/monitor_banner.dart';
import 'package:egg_incubator_app/widgets/shared_access/monitor_result_card.dart';

import 'shared_access_contract.dart';

/// Monitor-side view of one shared incubation.
///
/// This screen is deliberately read-only apart from the provisional hatch
/// count: there is no Start, Stop, settings, or invite control anywhere. The
/// caller supplies [isMonitor] because [AccessList] carries only the owner's
/// user id and the current account id is not available to this widget. The
/// server remains the authority for access and result approval.
class MonitorIncubationView extends StatefulWidget {
  const MonitorIncubationView({
    super.key,
    required this.api,
    required this.sessionId,
    required this.originalQuantity,
    required this.ownerLabel,
    required this.onBack,
    required this.isMonitor,
    this.summary,
    this.existingCount,
    this.returnedNote,
    this.onSubmitResult,
    this.onOpenResult,
    this.resultEntryEnabled = true,
  });

  final SharedAccessApi api;
  final int sessionId;
  final int originalQuantity;
  final String ownerLabel;
  final VoidCallback onBack;

  /// Caller-confirmed monitor access. When false, a neutral unavailable state
  /// is shown and no batch data is requested.
  final bool isMonitor;

  /// Optional caller-built read-only summary. When omitted, a neutral summary
  /// of the egg count and access is shown instead of invented readings.
  final Widget? summary;

  final int? existingCount;
  final String? returnedNote;

  /// Sends a provisional count. Wiring this to the real submit path is a
  /// separate integration step; without it the card reports that the service
  /// is unavailable rather than pretending a result was sent.
  final Future<void> Function(int)? onSubmitResult;

  final VoidCallback? onOpenResult;
  final bool resultEntryEnabled;

  @override
  State<MonitorIncubationView> createState() => _MonitorIncubationViewState();
}

class _MonitorIncubationViewState extends State<MonitorIncubationView> {
  AccessList? _access;
  bool _loading = true;
  FarmerNotice? _notice;
  IncubationResultSummary? _result;

  /// Neutral owner label: never blank, never the owner's account id.
  String get _ownerLabel => sharedOwnerDisplayLabel(widget.ownerLabel);

  @override
  void initState() {
    super.initState();
    if (widget.isMonitor) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _notice = null;
    });

    try {
      final access = await widget.api.listAccess(widget.sessionId);
      final api = widget.api;
      final result = api is SharedResultReadApi
          ? await (api as SharedResultReadApi).latestResult(widget.sessionId)
          : null;
      if (!mounted) return;
      setState(() {
        _access = access;
        _result = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _notice = FarmerNotice(
          title: 'Shared incubation not loaded',
          message: sharedAccessDisplayMessage(error),
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  Future<void> _submitResult(int count) async {
    final submit = widget.onSubmitResult;
    if (submit != null) {
      await submit(count);
      return;
    }
    // Default path: submit through the shared-access API. The server decides
    // whether this becomes a final owner result or a pending monitor result.
    final saved = await widget.api.submitResult(
      sessionId: widget.sessionId,
      eggsHatched: count,
    );
    if (saved.sessionId != widget.sessionId ||
        saved.status != ResultStatus.pendingOwnerConfirmation) {
      throw const SharedAccessException(SharedAccessFailure.unavailable);
    }
    if (mounted) setState(() => _result = saved);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('monitor-view-back'),
          tooltip: 'Go back',
          onPressed: widget.onBack,
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text(
          'Incubation',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            if (!widget.isMonitor)
              _buildUnavailable()
            else ...[
              MonitorBanner(ownerLabel: _ownerLabel),
              const SizedBox(height: AppSpacing.lg),
              if (_loading)
                const _LoadingBlock()
              else if (_notice != null) ...[
                FarmerNoticeCard(notice: _notice!),
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('monitor-view-retry'),
                    onPressed: _load,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Try again'),
                  ),
                ),
              ] else ...[
                _buildHeading(context),
                const SizedBox(height: AppSpacing.lg),
                widget.summary ?? _buildSummary(context),
                const SizedBox(height: AppSpacing.lg),
                MonitorResultCard(
                  originalQuantity: widget.originalQuantity,
                  existingCount: _result?.eggsHatched ?? widget.existingCount,
                  readOnly:
                      !widget.resultEntryEnabled ||
                      _result?.status ==
                          ResultStatus.pendingOwnerConfirmation ||
                      _result?.status == ResultStatus.approved,
                  returnedNote: _result?.reviewNote ?? widget.returnedNote,
                  resultStatus: _result?.status,
                  onSubmit: _submitResult,
                  onOpenResult: widget.onOpenResult,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUnavailable() {
    return FarmerNoticeCard(
      key: const Key('monitor-unavailable'),
      notice: const FarmerNotice(
        title: 'Shared access unavailable',
        message: 'This incubation is not shared with this account.',
        tone: FarmerNoticeTone.information,
      ),
    );
  }

  Widget _buildHeading(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Batch #${widget.sessionId}',
          key: const Key('monitor-view-heading'),
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Shared by $_ownerLabel.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }

  Widget _buildSummary(BuildContext context) {
    final access = _access;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border.all(color: AppColors.borderWarm),
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Batch summary',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _SummaryRow(label: 'Eggs set', value: '${widget.originalQuantity}'),
          _SummaryRow(label: 'Your access', value: 'Monitor, view only'),
          if (access != null)
            _SummaryRow(
              label: 'Active monitors',
              value: '${access.activeMonitorCount}',
            ),
          if (access != null) _SummaryRow(label: 'Owner', value: _ownerLabel),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Session-linked readings are unavailable in this app version. '
            'No other incubator’s readings are substituted. Recording a hatch '
            'result does not send a Stop command to the incubator.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 3,
            child: Text(
              value.isEmpty ? 'Not provided' : value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingBlock extends StatelessWidget {
  const _LoadingBlock();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Loading shared incubation',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
