import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/farmer_notice.dart';
import '../../models/incubation_settings.dart';
import '../../models/species_data.dart';
import '../../services/incubation_settings_port.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/farmer_notice_card.dart';

/// Owner editor for one Active batch's saved targets.
///
/// This screen changes saved targets only. It never sends a command to the
/// incubator, never claims the incubator is following the values and never
/// starts, stops or resets a batch. Monitors and closed batches are refused
/// with an explanation through [readOnlyReason].
class IncubationSettingsScreen extends StatefulWidget {
  const IncubationSettingsScreen({
    super.key,
    required this.sessionId,
    required this.species,
    required this.batchLabel,
    this.initialSettings,
    this.readOnlyReason,
    this.service,
  });

  /// Exact batch identity: a legacy int or an exact decimal string.
  final Object sessionId;
  final SpeciesData species;
  final String batchLabel;
  final IncubationSettings? initialSettings;

  /// When not null, the form is read-only and this sentence explains why.
  final String? readOnlyReason;

  /// Read/write port for this batch's saved targets. Tests inject a fake;
  /// production passes the shared-workspace adapter.
  final IncubationSettingsPort? service;

  static const Key temperatureField = ValueKey(
    'incubation-settings-temperature',
  );
  static const Key humidityField = ValueKey('incubation-settings-humidity');
  static const Key daysField = ValueKey('incubation-settings-days');
  static const Key turningField = ValueKey('incubation-settings-turning');
  static const Key lockdownField = ValueKey('incubation-settings-lockdown');
  static const Key reasonField = ValueKey('incubation-settings-reason');
  static const Key saveButton = ValueKey('incubation-settings-save');

  @override
  State<IncubationSettingsScreen> createState() =>
      _IncubationSettingsScreenState();
}

class _IncubationSettingsScreenState extends State<IncubationSettingsScreen> {
  IncubationSettingsPort get _service => widget.service ?? SupabaseService();

  final _temperature = TextEditingController();
  final _humidity = TextEditingController();
  final _days = TextEditingController();
  final _turning = TextEditingController();
  final _lockdown = TextEditingController();
  final _reason = TextEditingController();
  final _scrollController = ScrollController();

  IncubationSettings? _initial;
  FarmerNotice? _notice;
  bool _loading = false;
  bool _loadFailed = false;
  bool _busy = false;

  bool get _readOnly => widget.readOnlyReason != null;
  bool get _quail => widget.species.name == 'Quail';

  @override
  void initState() {
    super.initState();
    _initial = widget.initialSettings;
    if (_initial != null) {
      _fill(_initial!);
    } else {
      _loading = true;
      _load();
    }
  }

  @override
  void dispose() {
    _temperature.dispose();
    _humidity.dispose();
    _days.dispose();
    _turning.dispose();
    _lockdown.dispose();
    _reason.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final saved = await _service.getBatchSettings(widget.sessionId);
      if (!mounted) return;
      setState(() {
        _initial = saved;
        if (saved != null) _fill(saved);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  void _fill(IncubationSettings settings) {
    _temperature.text = IncubationSettings.formatDecimal(
      settings.targetTemperature,
    );
    _humidity.text = IncubationSettings.formatDecimal(settings.targetHumidity);
    _days.text = _quail
        ? '$approvedQuailIncubationDays'
        : '${settings.incubationDays}';
    _turning.text = '${settings.turningIntervalHours}';
    _lockdown.text = '${settings.lockdownDay}';
  }

  ({IncubationSettings? settings, String? problem}) _readForm() {
    try {
      final parsed = IncubationSettings.fromText(
        temperature: _temperature.text,
        humidity: _humidity.text,
        days: _quail ? '$approvedQuailIncubationDays' : _days.text,
        turning: _turning.text,
        lockdown: _lockdown.text,
      );
      return (settings: parsed, problem: parsed.validate());
    } on FormatException catch (error) {
      return (settings: null, problem: error.message);
    }
  }

  bool get _changed {
    final current = _initial;
    if (current == null) return true;
    final parsed = _readForm().settings;
    return parsed == null || !parsed.sameValues(current);
  }

  String? get _reasonProblem {
    final text = _reason.text.trim();
    if (text.length < IncubationSettings.minReasonLength) {
      return 'Enter at least ${IncubationSettings.minReasonLength} characters '
          'explaining the change.';
    }
    if (text.length > IncubationSettings.maxReasonLength) {
      return 'Keep the reason under ${IncubationSettings.maxReasonLength} '
          'characters.';
    }
    return null;
  }

  bool get _canSave {
    if (_readOnly || _busy || _loading) return false;
    final form = _readForm();
    return form.settings != null &&
        form.problem == null &&
        _reasonProblem == null &&
        _changed;
  }

  void _revealNotice() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  Future<bool> _confirmChange(
    IncubationSettings? oldSettings,
    IncubationSettings next,
    String reason,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save target settings?'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.batchLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Saved targets',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.xs),
              for (final line in _lines(oldSettings)) Text(line),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'New targets',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: AppSpacing.xs),
              for (final line in _lines(next)) Text(line),
              const SizedBox(height: AppSpacing.md),
              Text('Reason: $reason'),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'This changes the saved targets only. It does not send a '
                'command to the incubator or change current readings.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save targets'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  List<String> _lines(IncubationSettings? settings) => settings == null
      ? const ['No saved targets yet']
      : [
          'Temperature: ${settings.temperatureLabel}',
          'Humidity: ${settings.humidityLabel}',
          'Incubation days: ${settings.daysLabel}',
          'Turning interval: ${settings.turningLabel}',
          'Lockdown: ${settings.lockdownLabel}',
        ];

  Future<void> _save() async {
    final form = _readForm();
    final next = form.settings;
    if (next == null || form.problem != null || _readOnly) return;
    final reason = _reason.text.trim();
    if (!await _confirmChange(_initial, next, reason)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await _service.saveBatchSettings(
        sessionId: widget.sessionId,
        settings: next,
        reason: reason,
      );
      final saved = await _service.getBatchSettings(widget.sessionId);
      if (saved == null || !saved.sameValues(next)) {
        throw StateError('Saved targets were not read back');
      }
      if (!mounted) return;
      setState(() {
        _initial = saved;
        _reason.clear();
        _notice = const FarmerNotice(
          title: 'Target settings saved',
          message:
              'The saved targets were read back and match. The reason was '
              'submitted with the change. These are targets, not current '
              'readings, and no command was sent to the incubator.',
          tone: FarmerNoticeTone.success,
        );
      });
      _revealNotice();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notice = const FarmerNotice(
          title: 'Settings not confirmed',
          message:
              'Refresh this screen to check the saved targets before trying '
              'again. No command was sent to the incubator.',
          tone: FarmerNoticeTone.error,
        );
      });
      _revealNotice();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final form = _readForm();
    final comparison = _initial;
    return Scaffold(
      appBar: AppBar(title: const Text('Target settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_notice != null) ...[
                    FarmerNoticeCard(notice: _notice!),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  if (_readOnly)
                    FarmerNoticeCard(
                      notice: FarmerNotice(
                        title: 'Settings editing unavailable',
                        message: widget.readOnlyReason!,
                        tone: FarmerNoticeTone.information,
                      ),
                    )
                  else
                    const FarmerNoticeCard(
                      notice: FarmerNotice(
                        title: 'Saved targets only',
                        message:
                            'These values tell the app what this batch is '
                            'aiming for. They are not current readings and do '
                            'not prove the incubator is following them.',
                        tone: FarmerNoticeTone.information,
                      ),
                    ),
                  if (_loadFailed) ...[
                    const SizedBox(height: AppSpacing.md),
                    const FarmerNoticeCard(
                      notice: FarmerNotice(
                        title: 'Saved targets could not be loaded',
                        message:
                            'Enter the five values and save to replace them, or '
                            'go back and refresh this batch.',
                        tone: FarmerNoticeTone.warning,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    widget.batchLabel,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${widget.species.name} · saved targets, not readings',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    _field(
                      key: IncubationSettingsScreen.temperatureField,
                      controller: _temperature,
                      label: 'Target temperature',
                      suffix: '°C',
                      help: '30.0 to 45.0 °C',
                      decimal: true,
                    ),
                    _field(
                      key: IncubationSettingsScreen.humidityField,
                      controller: _humidity,
                      label: 'Target humidity',
                      suffix: '%',
                      help: '0 to 100%',
                      decimal: true,
                    ),
                    _field(
                      key: IncubationSettingsScreen.daysField,
                      controller: _days,
                      label: 'Incubation days',
                      suffix: 'days',
                      help: _quail
                          ? 'Quail is fixed at $approvedQuailIncubationDays days'
                          : '1 to 60 days',
                      readOnly: _quail,
                    ),
                    if (_quail)
                      const Padding(
                        padding: EdgeInsets.only(bottom: AppSpacing.md),
                        child: Text(
                          'Quail incubation is fixed at 18 days, so this field '
                          'cannot be changed here.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    _field(
                      key: IncubationSettingsScreen.turningField,
                      controller: _turning,
                      label: 'Turning interval',
                      suffix: 'hours',
                      help: '1 to 24 whole hours',
                    ),
                    _field(
                      key: IncubationSettingsScreen.lockdownField,
                      controller: _lockdown,
                      label: 'Lockdown day',
                      suffix: 'day',
                      help: 'At least 1, before hatch day',
                    ),
                    TextField(
                      key: IncubationSettingsScreen.reasonField,
                      controller: _reason,
                      enabled: !_readOnly,
                      readOnly: _readOnly,
                      onChanged: (_) => setState(() {}),
                      minLines: 2,
                      maxLines: 4,
                      maxLength: IncubationSettings.maxReasonLength,
                      decoration: InputDecoration(
                        labelText: 'Why are you changing this?',
                        helperText:
                            'Required. At least '
                            '${IncubationSettings.minReasonLength} characters, '
                            'saved with this change.',
                        errorText: _reason.text.trim().isEmpty
                            ? null
                            : _reasonProblem,
                        border: const OutlineInputBorder(),
                        filled: true,
                        fillColor: _readOnly
                            ? AppColors.background
                            : Colors.white,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (form.problem != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.error_outline,
                              size: 17,
                              color: AppColors.danger,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                form.problem!,
                                style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: AppColors.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (comparison != null &&
                        form.settings != null &&
                        !_changed)
                      const Padding(
                        padding: EdgeInsets.only(bottom: AppSpacing.md),
                        child: Text(
                          'No changes to save.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton.icon(
                        key: IncubationSettingsScreen.saveButton,
                        onPressed: _canSave ? _save : null,
                        icon: const Icon(Icons.save_outlined, size: 20),
                        label: Text(_busy ? 'Saving…' : 'Save targets'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      'Saving does not start, stop or adjust the physical '
                      'incubator. The server rechecks owner access and the '
                      'Active batch before storing the values.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String label,
    required String suffix,
    required String help,
    bool decimal = false,
    bool readOnly = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: TextField(
      key: key,
      controller: controller,
      readOnly: readOnly || _readOnly,
      enabled: !_readOnly,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'),
        ),
      ],
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        helperText: help,
        suffixText: suffix,
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: readOnly || _readOnly ? AppColors.background : Colors.white,
      ),
    ),
  );
}
