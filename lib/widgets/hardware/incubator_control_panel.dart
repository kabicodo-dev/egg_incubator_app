import 'package:flutter/material.dart';

import '../../controllers/chamber_console_controller.dart';
import '../../models/chamber_console_models.dart';
import '../../theme/app_theme.dart';
import 'actuator_status_tile.dart';
import 'chamber_reading_tile.dart';
import 'chamber_section_card.dart';
import 'chamber_status_pill.dart';
import 'manual_override_controls.dart';
import 'operating_mode_badge.dart';

class IncubatorControlPanel extends StatelessWidget {
  const IncubatorControlPanel({
    super.key,
    required this.controller,
    required this.chamber,
    required this.capabilities,
  });

  final ChamberConsoleController controller;
  final IncubatorChamberState chamber;
  final ChamberHardwareCapabilities capabilities;

  @override
  Widget build(BuildContext context) {
    final displayedActuators = <(ActuatorStatus, IconData)>[
      (chamber.bulb, Icons.lightbulb_outline_rounded),
      (chamber.circulationFan, Icons.wind_power_rounded),
      if (capabilities.exhaustFan)
        (chamber.exhaustFan, Icons.mode_fan_off_rounded),
      (chamber.humidifier, Icons.cloud_outlined),
      (chamber.eggTurning, Icons.autorenew_rounded),
    ];
    final anyManualSupported = displayedActuators.any(
      (entry) => capabilities.supportsManualOverride(entry.$1.id),
    );

    return ChamberSectionCard(
      key: const ValueKey('incubator-control-section'),
      title: 'Incubator Control',
      icon: Icons.egg_alt_outlined,
      trailing: OperatingModeBadge(
        manualOverrideActive: chamber.hasManualOverride,
        labelKey: const ValueKey('incubator-mode-label'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Incubation lifecycle',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              _IncubationLifecyclePill(state: chamber.lifecycle),
            ],
          ),
          const SizedBox(height: 14),
          _TwoColumnTiles(
            children: [
              ChamberReadingTile(
                key: const ValueKey('reading-incubator-temperature'),
                label: 'Temperature',
                reading: chamber.temperature,
                unit: '°C',
                icon: Icons.thermostat_rounded,
              ),
              ChamberReadingTile(
                key: const ValueKey('reading-incubator-humidity'),
                label: 'Humidity',
                reading: chamber.humidity,
                unit: '%',
                icon: Icons.water_drop_outlined,
                decimals: 0,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _TargetSummary(
            temperatureKey: const ValueKey('target-incubator-temperature'),
            humidityKey: const ValueKey('target-incubator-humidity'),
            temperature: chamber.targetTemperature == null
                ? '—'
                : '${chamber.targetTemperature!.toStringAsFixed(1)} °C',
            humidity:
                chamber.targetHumidityLow == null ||
                    chamber.targetHumidityHigh == null
                ? '—'
                : '${chamber.targetHumidityLow!.toStringAsFixed(0)}–'
                      '${chamber.targetHumidityHigh!.toStringAsFixed(0)} %',
          ),
          const SizedBox(height: 16),
          const Text(
            'ACTUATOR STATUS',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          for (final entry in displayedActuators) ...[
            ActuatorStatusTile(status: entry.$1, leadingIcon: entry.$2),
            if (capabilities.supportsManualOverride(entry.$1.id))
              ManualOverrideControls(controller: controller, actuator: entry.$1),
            const SizedBox(height: 8),
          ],
          if (!anyManualSupported)
            const _ManualOverrideUnavailableNote()
          else
            const SizedBox(height: 0),
        ],
      ),
    );
  }
}

class _IncubationLifecyclePill extends StatelessWidget {
  const _IncubationLifecyclePill({required this.state});

  final IncubationLifecycleState state;

  @override
  Widget build(BuildContext context) {
    final (icon, tone) = switch (state) {
      IncubationLifecycleState.notStarted => (
        Icons.radio_button_unchecked_rounded,
        ChamberStatusTone.neutral,
      ),
      IncubationLifecycleState.incubating => (
        Icons.autorenew_rounded,
        ChamberStatusTone.active,
      ),
      IncubationLifecycleState.lockdown => (
        Icons.warning_amber_rounded,
        ChamberStatusTone.warning,
      ),
      IncubationLifecycleState.completed => (
        Icons.check_circle_outline_rounded,
        ChamberStatusTone.success,
      ),
      IncubationLifecycleState.unknown => (
        Icons.help_outline_rounded,
        ChamberStatusTone.neutral,
      ),
    };
    return ChamberStatusPill(
      label: state.label,
      icon: icon,
      tone: tone,
      labelKey: const ValueKey('incubation-lifecycle-label'),
    );
  }
}

class _TargetSummary extends StatelessWidget {
  const _TargetSummary({
    required this.temperatureKey,
    required this.humidityKey,
    required this.temperature,
    required this.humidity,
  });

  final Key temperatureKey;
  final Key humidityKey;
  final String temperature;
  final String humidity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF8F4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TARGETS',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [
              _TargetValue(
                label: 'Target temperature',
                value: temperature,
                valueKey: temperatureKey,
              ),
              _TargetValue(
                label: 'Target humidity',
                value: humidity,
                valueKey: humidityKey,
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Targets are setpoints, not measured readings.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _TargetValue extends StatelessWidget {
  const _TargetValue({
    required this.label,
    required this.value,
    required this.valueKey,
  });

  final String label;
  final String value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          key: valueKey,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _TwoColumnTiles extends StatelessWidget {
  const _TwoColumnTiles({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 330) {
          return Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                children[i],
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: children[i]),
            ],
          ],
        );
      },
    );
  }
}

class _ManualOverrideUnavailableNote extends StatelessWidget {
  const _ManualOverrideUnavailableNote();

  @override
  Widget build(BuildContext context) {
    return const Row(
      key: ValueKey('manual-override-unavailable-incubator'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_outline_rounded, size: 15, color: AppColors.textSecondary),
        SizedBox(width: 6),
        Expanded(
          child: Text(
            'Manual override is unavailable until the approved firmware contract enables it.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}
