import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/farmer_notice.dart';
import '../../models/shared_incubation_access_models.dart';
import '../../theme/app_theme.dart';
import '../common/farmer_notice_card.dart';

/// Provisional hatch-count entry for a monitor viewing a shared incubation.
///
/// A monitor submission is never final here: it is sent to the owner for
/// confirmation, and this card never labels a pending result as completed.
/// Whole-number validation only disables the local button early; the server
/// still enforces quantity and single-open-result rules.
class MonitorResultCard extends StatefulWidget {
  const MonitorResultCard({
    super.key,
    required this.originalQuantity,
    required this.readOnly,
    required this.onSubmit,
    this.existingCount,
    this.returnedNote,
    this.onOpenResult,
    this.resultStatus,
    this.ownerSubmission = false,
    this.confirmSubmission = false,
  });

  /// Number of eggs originally set in the batch, the upper bound for a count.
  final int originalQuantity;

  /// A count already recorded for this batch, when known. Without a returned
  /// note this blocks a second submission because only one result may be open.
  final int? existingCount;

  /// No monitor access: the form is hidden and only status is shown.
  final bool readOnly;

  /// Owner's reason for returning the previous count. When present, a
  /// corrected number can be submitted again.
  final String? returnedNote;

  /// Sends the provisional count to the owner. Errors are shown safely here.
  final Future<void> Function(int) onSubmit;

  /// Opens the recorded result, when the caller can show its detail.
  final VoidCallback? onOpenResult;
  final ResultStatus? resultStatus;
  final bool ownerSubmission;
  final bool confirmSubmission;

  @override
  State<MonitorResultCard> createState() => _MonitorResultCardState();
}

class _MonitorResultCardState extends State<MonitorResultCard> {
  final TextEditingController _controller = TextEditingController();

  bool _submitting = false;
  bool _confirming = false;
  bool _submitted = false;
  int? _lastSubmitted;
  FarmerNotice? _notice;

  String? get _returnedNote {
    final note = widget.returnedNote?.trim();
    return note == null || note.isEmpty ? null : note;
  }

  bool get _hasReturned =>
      widget.resultStatus == ResultStatus.returned || _returnedNote != null;

  String get _text => _controller.text.trim();

  int? get _entered {
    if (!RegExp(r'^[0-9]+$').hasMatch(_text)) return null;
    return int.tryParse(_text);
  }

  bool get _isValid {
    final value = _entered;
    if (value == null) return false;
    return value >= 0 && value <= widget.originalQuantity;
  }

  /// A count already recorded blocks a new submission (one open result),
  /// unless the owner returned it and a corrected count may be sent.
  bool get _hasBlockingResult =>
      widget.existingCount != null && !_hasReturned && !_submitted;

  bool get _formVisible =>
      !widget.readOnly && !_submitted && !_hasBlockingResult;

  int? get _recordedCount {
    if (_submitted) return _lastSubmitted;
    return widget.existingCount;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = _entered;
    if (value == null || !_isValid || _submitting || _confirming) return;
    setState(() => _confirming = true);
    if (widget.confirmSubmission) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Save this hatch result?'),
          content: Text(
            '$value of ${widget.originalQuantity} eggs hatched. '
            '${widget.ownerSubmission ? 'This marks the cloud batch Completed.' : 'This will wait for owner confirmation.'} '
            'No physical Stop command is sent.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save result'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) {
        if (mounted) setState(() => _confirming = false);
        return;
      }
    }

    setState(() {
      _submitting = true;
      _confirming = false;
      _notice = null;
    });

    try {
      await widget.onSubmit(value);
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitted = true;
        _lastSubmitted = value;
        _controller.clear();
        // Information tone: the result is waiting, not an approved outcome.
        _notice = FarmerNotice(
          title: widget.ownerSubmission
              ? 'Hatch results saved'
              : 'Waiting for owner review',
          message: widget.ownerSubmission
              ? 'The saved result was verified.'
              : 'Sent to the owner for confirmation.',
          tone: widget.ownerSubmission
              ? FarmerNoticeTone.success
              : FarmerNoticeTone.information,
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _notice = FarmerNotice(
          title: 'Result not sent',
          message: _safeMessage(error),
          tone: FarmerNoticeTone.error,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Hatch result',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            widget.readOnly
                ? 'You can view this result but cannot change it.'
                : 'Record how many eggs hatched in this batch.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          if (_notice != null) ...[
            const SizedBox(height: AppSpacing.md),
            FarmerNoticeCard(notice: _notice!),
          ],
          if (_hasReturned) ...[
            const SizedBox(height: AppSpacing.md),
            FarmerNoticeCard(
              notice: FarmerNotice(
                title: 'Returned by the owner',
                message: _returnedNote == null
                    ? 'The owner returned this count. Submit a corrected count.'
                    : 'The owner returned this count: $_returnedNote',
                tone: FarmerNoticeTone.warning,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          if (_formVisible) _buildForm(context) else _buildStatus(context),
          if (widget.onOpenResult != null && _recordedCount != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('monitor-result-open'),
                onPressed: widget.onOpenResult,
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('View recorded result'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('monitor-result-count'),
          controller: _controller,
          enabled: !_submitting && !_confirming,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Eggs hatched',
            hintText: 'Enter the number of eggs that hatched',
            helperText: _text.isEmpty
                ? 'Enter the number of eggs that hatched.'
                : null,
            errorText: _text.isEmpty || _isValid
                ? null
                : 'Enter a number between 0 and ${widget.originalQuantity}.',
            helperMaxLines: 3,
            errorMaxLines: 3,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
            filled: true,
            fillColor: AppColors.card,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.peach,
            border: Border.all(color: AppColors.borderWarm),
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline,
                size: 20,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  widget.ownerSubmission
                      ? 'Saving your owner result marks the cloud batch Completed, not a physical Stop.'
                      : 'This will be sent to the owner for confirmation. '
                            'It is not final until the owner approves.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textPrimary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            key: const Key('monitor-result-submit'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              foregroundColor: Colors.white,
              disabledBackgroundColor: AppColors.borderWarm,
              disabledForegroundColor: AppColors.textSecondary,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: (_submitting || _confirming || !_isValid)
                ? null
                : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    widget.ownerSubmission
                        ? 'Save hatch result'
                        : _hasReturned
                        ? 'Send corrected count'
                        : 'Send count to owner',
                    textAlign: TextAlign.center,
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatus(BuildContext context) {
    final count = _recordedCount;
    final approved = widget.resultStatus == ResultStatus.approved;
    final title = approved
        ? 'Approved by the owner'
        : count == null
        ? 'No hatch result yet'
        : 'Waiting for owner confirmation';
    final body = approved
        ? '$count eggs recorded. Owner confirmation saved; no physical Stop is implied.'
        : count == null
        ? 'No hatch count has been recorded for this batch.'
        : '$count eggs recorded. It is not final until the owner approves.';

    return Container(
      key: const Key('monitor-result-status'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border.all(color: AppColors.borderWarm),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.schedule, size: 20, color: AppColors.textSecondary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _safeMessage(Object error) {
  if (error is SharedAccessException) return error.message;
  return const SharedAccessException(SharedAccessFailure.unavailable).message;
}
