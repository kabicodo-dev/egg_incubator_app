import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/farmer_notice.dart';
import '../../models/incubation_settings.dart';
import '../../models/species_data.dart';
import '../../services/supabase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common/farmer_notice_card.dart';
import '../../widgets/common/section_label.dart';
import '../../widgets/species_illustration.dart';

/// Real catalog administration for the five incubation targets and the
/// optional device code of each species preset.
///
/// Access is only shown after `incubation_is_admin('catalog')` returns true
/// from the server. A missing, failed or false answer fails closed. All
/// writes go through `admin_upsert_incubator_preset`; the server rechecks the
/// role and the value bounds, so the form checks here are convenience only.
class IncubationParametersScreen extends StatefulWidget {
  const IncubationParametersScreen({super.key, this.service});

  final SupabaseService? service;

  static const Key presetsSectionKey = ValueKey('admin-presets-section');
  static const Key denyNoticeKey = ValueKey('admin-access-not-confirmed');
  static const Key refreshKey = ValueKey('admin-parameters-refresh');

  @override
  State<IncubationParametersScreen> createState() =>
      _IncubationParametersScreenState();
}

class _IncubationParametersScreenState
    extends State<IncubationParametersScreen> {
  SupabaseService get _service => widget.service ?? SupabaseService();

  final _scrollController = ScrollController();
  final _presetsAnchor = GlobalKey();
  final _statusAnchor = GlobalKey();
  final _howAnchor = GlobalKey();

  bool _checking = true;
  bool _authorized = false;
  bool _failed = false;
  bool _loadingPresets = false;
  String? _presetError;
  List<Map<String, dynamic>> _presets = const [];

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Server authority only. The screen never reads a local admin flag.
  Future<void> _checkAccess() async {
    setState(() {
      _checking = true;
      _failed = false;
    });
    try {
      final allowed = await _service.isIncubationAdmin(scope: 'catalog');
      if (!mounted) return;
      setState(() {
        _authorized = allowed;
        _checking = false;
      });
      if (allowed) await _loadPresets();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _authorized = false;
        _failed = true;
        _checking = false;
      });
    }
  }

  Future<void> _loadPresets() async {
    setState(() {
      _loadingPresets = true;
      _presetError = null;
    });
    try {
      final rows = await _service.getPresets();
      if (!mounted) return;
      setState(() {
        _presets = rows;
        _loadingPresets = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _presets = const [];
        _presetError =
            'Species presets could not be loaded. Check the connection and '
            'try again. No catalog value was changed.';
        _loadingPresets = false;
      });
    }
  }

  void _scrollTo(GlobalKey anchor) {
    final context = anchor.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 250),
      alignment: 0.05,
    );
  }

  Future<void> _openPreset(Map<String, dynamic> preset) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => IncubationPresetEditorScreen(
          preset: preset,
          service: widget.service,
        ),
      ),
    );
    if (changed == true && mounted) await _loadPresets();
  }

  /// Saved catalog rows, completed with bundled species defaults for any
  /// species the catalog does not have yet. TEST starts with an empty
  /// `incubator_presets`; the editor must still offer the three species so an
  /// admin can seed them instead of seeing an empty screen.
  List<Map<String, dynamic>> get _catalogRows {
    final byType = <String, Map<String, dynamic>>{};
    for (final preset in _presets) {
      final type = preset['egg_type'];
      if (type is String && type.trim().isNotEmpty) {
        byType[type.trim()] = preset;
      }
    }
    final rows = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final species in defaultSpeciesList) {
      seen.add(species.name);
      rows.add(byType[species.name] ?? _seedFor(species));
    }
    for (final preset in _presets) {
      final type = preset['egg_type'];
      if (type is String && !seen.contains(type.trim())) {
        seen.add(type.trim());
        rows.add(preset);
      }
    }
    return rows;
  }

  static Map<String, dynamic> _seedFor(SpeciesData species) => {
    'id': null,
    'egg_type': species.name,
    'target_temperature': _firstNumber(species.temperature),
    'target_humidity': species.targetHumidity,
    'incubation_days': species.incubationDays,
    'turning_interval_hours': null,
    'lockdown_day': _guidanceDay(species.lockdownStartLabel),
    'device_code': null,
    '_seed_default': true,
  };

  static double? _firstNumber(String text) {
    final match = RegExp(r'[0-9]+(?:\.[0-9]+)?').firstMatch(text);
    return match == null ? null : double.tryParse(match.group(0)!);
  }

  static int? _guidanceDay(String label) {
    final match = RegExp(r'Day\s+(\d+)').firstMatch(label);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Incubation parameters')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              controller: _scrollController,
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (_checking)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (!_authorized) ...[
                  FarmerNoticeCard(
                    key: IncubationParametersScreen.denyNoticeKey,
                    notice: FarmerNotice(
                      title: 'Catalog administration not confirmed',
                      message: _failed
                          ? 'The server could not confirm admin access. Nothing '
                                'was loaded or changed. Check the connection and '
                                'try again.'
                          : 'This account is not confirmed as an incubation '
                                'catalog admin. Signing in alone does not grant '
                                'access, and no preset values are shown here.',
                      tone: FarmerNoticeTone.error,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  OutlinedButton.icon(
                    key: IncubationParametersScreen.refreshKey,
                    onPressed: _checkAccess,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Check admin access again'),
                  ),
                ] else ...[
                  const FarmerNoticeCard(
                    notice: FarmerNotice(
                      title: 'Server-checked catalog administration',
                      message:
                          'These values are the default targets for NEW '
                          'batches of each species. Saving is not the same as '
                          'applying: no device acknowledgement exists, so the '
                          'app never claims a running incubator received them.',
                      tone: FarmerNoticeTone.information,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _SectionChip(
                        label: 'Species presets',
                        icon: Icons.egg_outlined,
                        onTap: () => _scrollTo(_presetsAnchor),
                      ),
                      _SectionChip(
                        label: 'Save status',
                        icon: Icons.verified_outlined,
                        onTap: () => _scrollTo(_statusAnchor),
                      ),
                      _SectionChip(
                        label: 'How this works',
                        icon: Icons.info_outline,
                        onTap: () => _scrollTo(_howAnchor),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SectionLabel(key: _presetsAnchor, text: 'SPECIES PRESETS'),
                  const SizedBox(height: AppSpacing.sm),
                  if (_loadingPresets)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_presetError != null) ...[
                    FarmerNoticeCard(
                      notice: FarmerNotice(
                        title: 'Presets not loaded',
                        message: _presetError!,
                        tone: FarmerNoticeTone.error,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    OutlinedButton.icon(
                      onPressed: _loadPresets,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reload presets'),
                    ),
                  ] else ...[
                    if (_presets.isEmpty) ...[
                      const FarmerNoticeCard(
                        notice: FarmerNotice(
                          title: 'No saved species presets yet',
                          message:
                              'The catalog is empty. The three bundled species '
                              'defaults are shown below; open one and save it to '
                              'add the row. The turning interval needs a value '
                              'before the first save; review the prefilled '
                              'lockdown day as well.',
                          tone: FarmerNoticeTone.information,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    for (final preset in _catalogRows)
                      _PresetCard(
                        preset: preset,
                        isSeed: preset['_seed_default'] == true,
                        onTap: () => _openPreset(preset),
                      ),
                  ],
                  const SizedBox(height: AppSpacing.xl),
                  SectionLabel(key: _statusAnchor, text: 'SAVE STATUS'),
                  const SizedBox(height: AppSpacing.sm),
                  const _SaveStatusLegend(),
                  const SizedBox(height: AppSpacing.xl),
                  SectionLabel(key: _howAnchor, text: 'HOW THIS WORKS'),
                  const SizedBox(height: AppSpacing.sm),
                  const _HowItWorksCard(),
                  const SizedBox(height: AppSpacing.lg),
                  OutlinedButton.icon(
                    onPressed: _loadingPresets ? null : _loadPresets,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reload presets'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionChip extends StatelessWidget {
  const _SectionChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
    avatar: Icon(icon, size: 18, color: AppColors.primaryDark),
    label: Text(label),
    onPressed: onTap,
    backgroundColor: AppColors.card,
    side: const BorderSide(color: AppColors.borderWarm),
  );
}

class _PresetCard extends StatelessWidget {
  const _PresetCard({
    required this.preset,
    required this.onTap,
    this.isSeed = false,
  });

  final Map<String, dynamic> preset;
  final VoidCallback onTap;
  final bool isSeed;

  static String _raw(Object? value) {
    if (value == null) return '—';
    if (value is num) return IncubationSettings.formatDecimal(value.toDouble());
    final text = '$value'.trim();
    return text.isEmpty ? '—' : text;
  }

  static String _withUnit(Object? value, String unit) {
    if (value == null) return '—';
    final text = _raw(value);
    if (text.isEmpty || text == '—') return '—';
    return '$text$unit';
  }

  @override
  Widget build(BuildContext context) {
    final type = preset['egg_type'] is String
        ? preset['egg_type'] as String
        : 'Unknown species';
    final deviceCode = '${preset['device_code'] ?? ''}'.trim();
    final lockdown = preset['lockdown_day'];
    final days = preset['incubation_days'];
    return Card(
      color: AppColors.card,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(color: AppColors.borderWarm),
      ),
      child: InkWell(
        key: Key('admin-preset-$type'),
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SpeciesIllustration(species: type, size: 44),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          deviceCode.isEmpty
                              ? 'No device code'
                              : 'Device code: $deviceCode',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              _SavedBadge(seed: isSeed),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.xs,
                children: [
                  Text(_withUnit(preset['target_temperature'], ' °C')),
                  Text(_withUnit(preset['target_humidity'], '%')),
                  Text(_withUnit(days, ' days')),
                  Text(
                    'Turn ${_withUnit(preset['turning_interval_hours'], ' h')}',
                  ),
                  Text(
                    lockdown == null
                        ? 'Lockdown —'
                        : 'Lockdown day ${_raw(lockdown)}',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                isSeed
                    ? 'Bundled default · open to seed the catalog'
                    : 'Saved target for new batches · not applied to a device',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavedBadge extends StatelessWidget {
  const _SavedBadge({this.seed = false});

  final bool seed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: seed ? AppColors.background : AppColors.peach,
      borderRadius: BorderRadius.circular(AppRadius.badge),
      border: Border.all(color: AppColors.borderWarm),
    ),
    child: Text(
      seed ? 'Not saved yet' : 'Saved · not applied',
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: seed ? AppColors.textSecondary : AppColors.primaryDark,
      ),
    ),
  );
}

class _SaveStatusLegend extends StatelessWidget {
  const _SaveStatusLegend();

  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.card,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: const BorderSide(color: AppColors.borderWarm),
    ),
    child: const Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StatusRow(
            icon: Icons.cloud_done_outlined,
            label: 'Saved',
            text: 'The server stored the preset and this app read it back.',
          ),
          SizedBox(height: AppSpacing.sm),
          _StatusRow(
            icon: Icons.hourglass_empty,
            label: 'Pending / applied',
            text:
                'No apply command or device echo exists in this app, so neither '
                'state can be claimed.',
          ),
          SizedBox(height: AppSpacing.sm),
          _StatusRow(
            icon: Icons.help_outline,
            label: 'Never reported',
            text:
                'The incubator has not reported receiving these values. A '
                'saved target is not evidence of current operation.',
          ),
        ],
      ),
    ),
  );
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.label,
    required this.text,
  });

  final IconData icon;
  final String label;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: AppColors.primaryDark),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$label: ',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              TextSpan(text: text),
            ],
          ),
        ),
      ),
    ],
  );
}

class _HowItWorksCard extends StatelessWidget {
  const _HowItWorksCard();

  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.card,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: const BorderSide(color: AppColors.borderWarm),
    ),
    child: const Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Every save requires an audit reason of at least 10 characters. '
            'The server rechecks admin access and the allowed ranges before '
            'storing a value; the inline checks here only help before saving.',
          ),
          SizedBox(height: AppSpacing.sm),
          Text(
            'Changing a preset affects new batches only. It does not change a '
            'running batch, its saved targets or the physical incubator.',
          ),
          SizedBox(height: AppSpacing.sm),
          Text(
            'Quail incubation is fixed at 18 days. Other species values are '
            'edited one preset at a time.',
          ),
        ],
      ),
    ),
  );
}

/// One preset editor. Forms are generated from [_EditorField] entries so the
/// min/max hints and errors stay next to the field they belong to.
class IncubationPresetEditorScreen extends StatefulWidget {
  const IncubationPresetEditorScreen({
    super.key,
    required this.preset,
    this.service,
  });

  final Map<String, dynamic> preset;
  final SupabaseService? service;

  static const Key reasonField = ValueKey('admin-preset-reason');
  static const Key saveButton = ValueKey('admin-preset-save');
  static const Key noticeKey = ValueKey('admin-preset-notice');

  @override
  State<IncubationPresetEditorScreen> createState() =>
      _IncubationPresetEditorScreenState();
}

class _IncubationPresetEditorScreenState
    extends State<IncubationPresetEditorScreen> {
  SupabaseService get _service => widget.service ?? SupabaseService();

  final _scrollController = ScrollController();
  final _reason = TextEditingController();
  final _deviceCode = TextEditingController();
  final _sectionKeys = {
    'climate': GlobalKey(),
    'timing': GlobalKey(),
    'device': GlobalKey(),
  };

  late final String _eggType;
  late final List<_EditorField> _fields;
  late final IncubationSettings? _initialSettings;
  late final String _initialDeviceCode;
  FarmerNotice? _notice;
  bool _busy = false;

  bool get _quail => _eggType == 'Quail';

  @override
  void initState() {
    super.initState();
    final preset = widget.preset;
    _eggType = preset['egg_type'] is String
        ? preset['egg_type'] as String
        : 'Unknown species';
    _initialDeviceCode = '${preset['device_code'] ?? ''}'.trim();
    _deviceCode.text = _initialDeviceCode;
    _initialSettings = _settingsFromPreset(preset);
    _fields = [
      _EditorField(
        key: const ValueKey('admin-preset-temperature'),
        controller: TextEditingController(
          text: _raw(preset['target_temperature']),
        ),
        label: 'Target temperature',
        unit: '°C',
        min: IncubationSettings.minTemperature,
        max: IncubationSettings.maxTemperature,
        hint: '30.0 to 45.0 °C',
        decimal: true,
      ),
      _EditorField(
        key: const ValueKey('admin-preset-humidity'),
        controller: TextEditingController(
          text: _raw(preset['target_humidity']),
        ),
        label: 'Target humidity',
        unit: '%',
        min: IncubationSettings.minHumidity,
        max: IncubationSettings.maxHumidity,
        hint: '0 to 100%',
        decimal: true,
      ),
      _EditorField(
        key: const ValueKey('admin-preset-days'),
        controller: TextEditingController(
          text: _quail
              ? '$approvedQuailIncubationDays'
              : _raw(preset['incubation_days']),
        ),
        label: 'Incubation days',
        unit: 'days',
        min: IncubationSettings.minDays.toDouble(),
        max: IncubationSettings.maxDays.toDouble(),
        hint: _quail
            ? 'Fixed at $approvedQuailIncubationDays days'
            : '1 to 60 days',
        readOnly: _quail,
      ),
      _EditorField(
        key: const ValueKey('admin-preset-turning'),
        controller: TextEditingController(
          text: _raw(preset['turning_interval_hours']),
        ),
        label: 'Turning interval',
        unit: 'hours',
        min: IncubationSettings.minTurningHours.toDouble(),
        max: IncubationSettings.maxTurningHours.toDouble(),
        hint: '1 to 24 whole hours',
        decimal: false,
      ),
      _EditorField(
        key: const ValueKey('admin-preset-lockdown'),
        controller: TextEditingController(text: _raw(preset['lockdown_day'])),
        label: 'Lockdown day',
        unit: 'day',
        min: 1,
        max: (IncubationSettings.maxDays - 1).toDouble(),
        hint: 'At least 1 and before hatch day',
      ),
    ];
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.controller.dispose();
    }
    _reason.dispose();
    _deviceCode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  static String _raw(Object? value) {
    if (value == null) return '';
    if (value is num) {
      if (value is double && !value.isFinite) return '';
      return value is double
          ? IncubationSettings.formatDecimal(value)
          : '$value';
    }
    return '$value'.trim();
  }

  static IncubationSettings? _settingsFromPreset(Map<String, dynamic> preset) {
    try {
      return IncubationSettings.fromMap(preset);
    } on FormatException {
      return null;
    }
  }

  Map<Key, String> _fieldErrors() {
    final errors = <Key, String>{};
    for (final field in _fields) {
      final text = field.controller.text.trim();
      if (text.isEmpty) {
        errors[field.key] = 'Enter ${field.label.toLowerCase()}.';
        continue;
      }
      final value = field.decimal ? double.tryParse(text) : int.tryParse(text);
      if (value == null || (value is double && !value.isFinite)) {
        errors[field.key] = 'Enter a number.';
        continue;
      }
      if (value < field.min || value > field.max) {
        errors[field.key] = field.rangeMessage;
      }
    }
    return errors;
  }

  IncubationSettings? get _parsedSettings {
    try {
      return IncubationSettings.fromText(
        temperature: _fields[0].controller.text,
        humidity: _fields[1].controller.text,
        days: _quail
            ? '$approvedQuailIncubationDays'
            : _fields[2].controller.text,
        turning: _fields[3].controller.text,
        lockdown: _fields[4].controller.text,
      );
    } on FormatException {
      return null;
    }
  }

  /// The cross-field rule (lockdown before hatch) lives in the model; this
  /// keeps its message next to the lockdown field.
  String? get _lockdownProblem {
    final settings = _parsedSettings;
    if (settings == null) return null;
    final problem = settings.validate();
    if (problem == null) return null;
    if (problem.toLowerCase().contains('lockdown')) return problem;
    return null;
  }

  String? get _otherProblem {
    final settings = _parsedSettings;
    if (settings == null) return null;
    final problem = settings.validate();
    if (problem == null || problem.toLowerCase().contains('lockdown')) {
      return null;
    }
    return problem;
  }

  bool get _changed {
    final current = _initialSettings;
    if (current == null) return true;
    final next = _parsedSettings;
    if (next == null || !next.sameValues(current)) return true;
    return _deviceCode.text.trim() != _initialDeviceCode;
  }

  bool get _canSave {
    if (_busy) return false;
    if (_fieldErrors().isNotEmpty) return false;
    if (_parsedSettings == null || _lockdownProblem != null) return false;
    if (_reason.text.trim().length < 10) return false;
    return _changed;
  }

  void _revealNotice() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  Future<void> _save() async {
    final settings = _parsedSettings;
    if (settings == null || !_canSave) return;
    final reason = _reason.text.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Save $_eggType preset?'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final line in _summary(settings)) Text(line),
              if (_deviceCode.text.trim().isNotEmpty)
                Text('Device code: ${_deviceCode.text.trim()}'),
              const SizedBox(height: AppSpacing.md),
              Text('Reason: $reason'),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'This changes the default for new batches only. It does not '
                'update a running batch, and no device acknowledgement exists, '
                'so it is saved — not applied to an incubator.',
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
            child: const Text('Save preset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final effective = _quail
          ? settings.copyWith(incubationDays: approvedQuailIncubationDays)
          : settings;
      await _service.upsertIncubatorPreset(
        eggType: _eggType,
        settings: effective,
        deviceCode: _deviceCode.text,
        reason: reason,
      );
      final rows = await _service.getPresets();
      final row = rows.where((r) => r['egg_type'] == _eggType).isEmpty
          ? null
          : rows.firstWhere((r) => r['egg_type'] == _eggType);
      final saved = row == null ? null : _settingsFromPreset(row);
      final deviceMatches =
          row != null &&
          '${row['device_code'] ?? ''}'.trim() == _deviceCode.text.trim();
      if (saved == null || !saved.sameValues(effective) || !deviceMatches) {
        throw StateError('Preset readback did not match');
      }
      if (!mounted) return;
      setState(() {
        _notice = const FarmerNotice(
          title: 'Preset saved',
          message:
              'The saved preset was read back and matches. This is saved for '
              'new batches — not applied to a running batch or confirmed by '
              'the incubator.',
          tone: FarmerNoticeTone.success,
        );
        _reason.clear();
      });
      _revealNotice();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notice = const FarmerNotice(
          title: 'Preset not confirmed',
          message:
              'The saved preset could not be read back exactly. Reload the '
              'presets before trying again. No device command was sent.',
          tone: FarmerNoticeTone.error,
        );
      });
      _revealNotice();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> _summary(IncubationSettings settings) => [
    'Temperature: ${settings.temperatureLabel}',
    'Humidity: ${settings.humidityLabel}',
    'Incubation days: ${settings.daysLabel}',
    'Turning interval: ${settings.turningLabel}',
    'Lockdown: ${settings.lockdownLabel}',
  ];

  @override
  Widget build(BuildContext context) {
    final errors = _fieldErrors();
    final lockdownProblem = _lockdownProblem;
    final otherProblem = _otherProblem;
    final reasonText = _reason.text.trim();
    final reasonError = reasonText.isEmpty || reasonText.length >= 10
        ? null
        : 'Enter at least 10 characters for the audit reason.';
    return Scaffold(
      appBar: AppBar(title: Text('$_eggType preset')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 560;
                return ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    if (_notice != null) ...[
                      FarmerNoticeCard(
                        key: IncubationPresetEditorScreen.noticeKey,
                        notice: _notice!,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    FarmerNoticeCard(
                      notice: FarmerNotice(
                        title: 'Saved is not applied',
                        message:
                            'Saving changes the $_eggType default for new '
                            'batches. No device acknowledgement exists in this '
                            'app, so a saved preset is never shown as applied '
                            'to a running incubator.',
                        tone: FarmerNoticeTone.information,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _SectionChip(
                          label: 'Climate',
                          icon: Icons.thermostat_outlined,
                          onTap: () => _scrollTo('climate'),
                        ),
                        _SectionChip(
                          label: 'Timing',
                          icon: Icons.schedule_outlined,
                          onTap: () => _scrollTo('timing'),
                        ),
                        _SectionChip(
                          label: 'Device & reason',
                          icon: Icons.memory_outlined,
                          onTap: () => _scrollTo('device'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _AdminSection(
                      anchorKey: _sectionKeys['climate']!,
                      title: 'Climate targets',
                      icon: Icons.thermostat_outlined,
                      narrow: narrow,
                      children: [
                        _field(_fields[0], errors),
                        _field(_fields[1], errors),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _AdminSection(
                      anchorKey: _sectionKeys['timing']!,
                      title: 'Timing and lockdown',
                      icon: Icons.schedule_outlined,
                      narrow: narrow,
                      children: [
                        _field(_fields[2], errors),
                        if (_quail)
                          const Padding(
                            padding: EdgeInsets.only(bottom: AppSpacing.md),
                            child: Text(
                              'Quail incubation is confirmed at 18 days, so '
                              'this field stays read-only and any other server '
                              'value is ignored.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        _field(_fields[3], errors),
                        _field(
                          _fields[4],
                          errors,
                          extraProblem: lockdownProblem,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _AdminSection(
                      anchorKey: _sectionKeys['device']!,
                      title: 'Device and audit',
                      icon: Icons.memory_outlined,
                      narrow: narrow,
                      children: [
                        TextField(
                          key: const ValueKey('admin-preset-device-code'),
                          controller: _deviceCode,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Device code (optional)',
                            helperText:
                                'The physical unit this preset belongs to, if '
                                'one is recorded.',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextField(
                          key: IncubationPresetEditorScreen.reasonField,
                          controller: _reason,
                          onChanged: (_) => setState(() {}),
                          minLines: 2,
                          maxLines: 4,
                          maxLength: IncubationSettings.maxReasonLength,
                          decoration: InputDecoration(
                            labelText: 'Reason for this change',
                            helperText:
                                'Required. At least 10 characters; recorded '
                                'with the admin audit entry.',
                            errorText: reasonError,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (otherProblem != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Text(
                          otherProblem,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                    if (!_changed)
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
                        key: IncubationPresetEditorScreen.saveButton,
                        onPressed: _canSave ? _save : null,
                        icon: const Icon(Icons.save_outlined, size: 20),
                        label: Text(_busy ? 'Saving…' : 'Save preset'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const Text(
                      'The server rechecks admin access and every bound. This '
                      'form only catches an unusable value before it is sent.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _scrollTo(String section) {
    final context = _sectionKeys[section]?.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 250),
      alignment: 0.05,
    );
  }

  Widget _field(
    _EditorField field,
    Map<Key, String> errors, {
    String? extraProblem,
  }) {
    final error = errors[field.key] ?? extraProblem;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: TextField(
        key: field.key,
        controller: field.controller,
        readOnly: field.readOnly || _quail && field.key == _fields[2].key,
        keyboardType: TextInputType.numberWithOptions(decimal: field.decimal),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            field.decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'),
          ),
        ],
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: field.label,
          suffixText: field.unit,
          helperText: field.hint,
          errorText: error,
          border: const OutlineInputBorder(),
          filled: true,
          fillColor: field.readOnly ? AppColors.background : Colors.white,
        ),
      ),
    );
  }
}

class _EditorField {
  _EditorField({
    required this.key,
    required this.controller,
    required this.label,
    required this.unit,
    required this.min,
    required this.max,
    required this.hint,
    this.decimal = false,
    this.readOnly = false,
  });

  final Key key;
  final TextEditingController controller;
  final String label;
  final String unit;
  final double min;
  final double max;
  final String hint;
  final bool decimal;
  final bool readOnly;

  String get rangeMessage =>
      'Enter $label from ${_bound(min)} to ${_bound(max)}.';

  static String _bound(double value) => value == value.roundToDouble()
      ? '${value.toInt()}'
      : IncubationSettings.formatDecimal(value);
}

/// Section card. On a narrow screen the same content is an accordion, so a
/// phone keeps one section open at a time without losing a long form.
class _AdminSection extends StatelessWidget {
  const _AdminSection({
    required this.anchorKey,
    required this.title,
    required this.icon,
    required this.children,
    required this.narrow,
  });

  final GlobalKey anchorKey;
  final String title;
  final IconData icon;
  final List<Widget> children;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final header = Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primaryDark),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
    return Container(
      key: anchorKey,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: narrow
          ? ExpansionTile(
              key: PageStorageKey<String>(title),
              initiallyExpanded: true,
              maintainState: true,
              shape: const Border(),
              collapsedShape: const Border(),
              title: header,
              childrenPadding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              children: children,
            )
          : Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: AppSpacing.md),
                  ...children,
                ],
              ),
            ),
    );
  }
}
