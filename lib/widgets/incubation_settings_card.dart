import 'package:flutter/material.dart';

import '../models/incubation_settings.dart';
import '../models/species_data.dart';
import '../theme/app_theme.dart';

/// Where the targets shown by [IncubationSettingsCard] come from.
enum IncubationSettingsSource {
  /// The app's species preset: a default for a new batch, not a saved target.
  speciesDefault('Species default'),

  /// Values saved for this exact batch.
  savedForBatch('Saved for this batch');

  const IncubationSettingsSource(this.label);

  final String label;
}

/// Read-only summary of the five saved incubation targets.
///
/// The card repeats in words that these are saved targets, not current
/// readings. It never claims the incubator is following them. A saved
/// lockdown day is shown next to the species' guidance so a conflict stays
/// visible instead of one value silently replacing the other.
class IncubationSettingsCard extends StatelessWidget {
  const IncubationSettingsCard({
    super.key,
    this.savedSettings,
    this.species,
    this.onEdit,
    this.editLabel = 'Change target settings',
  });

  /// The stored settings row for this batch, when there is one. A partial row
  /// still shows its numeric fields; missing values render as a dash.
  final Map<String, dynamic>? savedSettings;

  /// Species used for the default badge values and the lockdown guidance.
  final SpeciesData? species;

  final VoidCallback? onEdit;
  final String editLabel;

  static const Key cardKey = ValueKey('incubation-settings-card');
  static const Key editKey = ValueKey('incubation-settings-edit');
  static const String title = 'Target settings';
  static const String caption = 'Saved targets, not current readings';

  static const Key temperatureKey = ValueKey('target-temperature');
  static const Key humidityKey = ValueKey('target-humidity');
  static const Key daysKey = ValueKey('target-days');
  static const Key turningKey = ValueKey('target-turning');
  static const Key lockdownKey = ValueKey('target-lockdown');

  IncubationSettingsSource get source => savedSettings != null
      ? IncubationSettingsSource.savedForBatch
      : IncubationSettingsSource.speciesDefault;

  double? _savedDecimal(String key) {
    final value = savedSettings?[key];
    if (value is num && value.isFinite) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value.trim());
      if (parsed != null && parsed.isFinite) return parsed;
    }
    return null;
  }

  int? _savedWhole(String key) {
    final value = savedSettings?[key];
    if (value is int) return value;
    if (value is double && value.isFinite && value == value.roundToDouble()) {
      return value.toInt();
    }
    if (value is String) {
      final text = value.trim();
      final whole = int.tryParse(text);
      if (whole != null) return whole;
      final decimal = double.tryParse(text);
      if (decimal != null && decimal == decimal.roundToDouble()) {
        return decimal.toInt();
      }
    }
    return null;
  }

  String _decimalLabel(double? value, String unit) =>
      value == null ? '—' : '${IncubationSettings.formatDecimal(value)}$unit';

  String _wholeLabel(int? value, String unit) =>
      value == null ? '—' : '$value$unit';

  String get _temperatureLabel {
    if (savedSettings != null) {
      return _decimalLabel(_savedDecimal('target_temperature'), ' °C');
    }
    return species?.temperature.isNotEmpty == true ? species!.temperature : '—';
  }

  String get _humidityLabel {
    if (savedSettings != null) {
      return _decimalLabel(_savedDecimal('target_humidity'), '%');
    }
    final humidity = species?.targetHumidity;
    return humidity == null || humidity <= 0 ? '—' : '$humidity%';
  }

  String get _daysLabel {
    if (savedSettings != null) {
      return _wholeLabel(_savedWhole('incubation_days'), ' days');
    }
    final days = species?.incubationDays;
    return days == null || days <= 0 ? '—' : '$days days';
  }

  String get _turningLabel {
    if (savedSettings == null) return '—';
    return _wholeLabel(_savedWhole('turning_interval_hours'), ' h');
  }

  String get _lockdownLabel {
    if (savedSettings == null) return '—';
    final day = _savedWhole('lockdown_day');
    if (day == null) return '—';
    final days = _savedWhole('incubation_days');
    return days == null ? 'Day $day' : 'Day $day of $days';
  }

  /// The species guidance, shown separately from any saved lockdown day.
  String? get _guidanceLabel {
    final guidance = species?.lockdownStartLabel ?? '';
    return guidance.isEmpty ? null : 'Species guidance: $guidance';
  }

  @override
  Widget build(BuildContext context) {
    final guidance = _guidanceLabel;
    final tiles = <Widget>[
      _Tile(
        key: temperatureKey,
        icon: Icons.thermostat_outlined,
        label: 'Target temperature',
        value: _temperatureLabel,
      ),
      _Tile(
        key: humidityKey,
        icon: Icons.water_drop_outlined,
        label: 'Target humidity',
        value: _humidityLabel,
      ),
      _Tile(
        key: daysKey,
        icon: Icons.calendar_today_outlined,
        label: 'Incubation days',
        value: _daysLabel,
      ),
      _Tile(
        key: turningKey,
        icon: Icons.sync,
        label: 'Turning interval',
        value: _turningLabel,
      ),
      _Tile(
        key: lockdownKey,
        icon: Icons.pan_tool_alt_outlined,
        label: 'Lockdown day',
        value: _lockdownLabel,
        footer: guidance,
      ),
    ];

    return Container(
      key: cardKey,
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderWarm),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                title,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              _Badge(source: source),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            caption,
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final oneColumn =
                  constraints.maxWidth < 420 ||
                  MediaQuery.textScalerOf(context).scale(14) > 18;
              final width = oneColumn
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.md) / 2;
              return Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  for (final tile in tiles) SizedBox(width: width, child: tile),
                ],
              );
            },
          ),
          if (onEdit != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: editKey,
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(editLabel),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.source});

  final IncubationSettingsSource source;

  @override
  Widget build(BuildContext context) {
    final saved = source == IncubationSettingsSource.savedForBatch;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: saved ? AppColors.peach : AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: Text(
        source.label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: saved ? AppColors.primaryDark : AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.footer,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? footer;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: AppColors.primaryDark),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        if (footer != null) ...[
          const SizedBox(height: 2),
          Text(
            footer!,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    ),
  );
}
