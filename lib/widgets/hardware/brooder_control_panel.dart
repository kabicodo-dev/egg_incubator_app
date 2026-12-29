import 'package:flutter/material.dart';

import '../../controllers/chamber_console_controller.dart';
import '../../models/chamber_console_models.dart';
import '../../theme/app_theme.dart';
import 'actuator_status_tile.dart';
import 'brooder_lifecycle_controls.dart';
import 'chamber_reading_tile.dart';
import 'chamber_section_card.dart';
import 'manual_override_controls.dart';
import 'operating_mode_badge.dart';

class BrooderControlPanel extends StatelessWidget {
  const BrooderControlPanel({
    super.key,
    required this.controller,
    required this.chamber,
    required this.capabilities,
  });

  final ChamberConsoleController controller;
  final BrooderChamberState chamber;
  final ChamberHardwareCapabilities capabilities;

  Future<void> _editTarget(BuildContext context) async {
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _BrooderTargetDialog(
        initialValue: chamber.targetTemperature,
      ),
    );
    if (value != null) {
      await controller.setBrooderTargetTemperature(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayedActuators = <(ActuatorStatus, IconData)>[
      (chamber.bulb, Icons.lightbulb_outline_rounded),
      if (capabilities.brooderFan)
        (chamber.fan, Icons.wind_power_rounded),
      if (capabilities.brooderHumidifier)
        (chamber.humidifier, Icons.cloud_outlined),
    ];
    final anyManualSupported = displayedActuators.any(
      (entry) => capabilities.supportsManualOverride(entry.$1.id),
    );
    final blockReason = controller.commandBlockReason;
    final canEditTarget =
        capabilities.brooderTargetConfiguration &&
        blockReason == null &&
        !controller.targetCommandPending;
    final targetExplanation = !capabilities.brooderTargetConfiguration
        ? 'Target editing is not enabled by the approved firmware contract.'
        : blockReason;

    return ChamberSectionCard(
      key: const ValueKey('brooder-control-section'),
      title: 'Brooder Control',
      icon: Icons.home_work_outlined,
      trailing: OperatingModeBadge(
        manualOverrideActive: chamber.hasManualOverride,
        labelKey: const ValueKey('brooder-mode-label'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BrooderLifecycleStatus(
            lifecycle: chamber.lifecycle,
            day: chamber.day,
          ),
          const SizedBox(height: 14),
          _TwoColumnTiles(
            children: [
              ChamberReadingTile(
                key: const ValueKey('reading-brooder-temperature'),
                label: 'Temperature',
                reading: chamber.temperature,
                unit: '°C',
                icon: Icons.thermostat_rounded,
              ),
              ChamberReadingTile(
                key: const ValueKey('reading-brooder-humidity'),
                label: 'Humidity',
                reading: chamber.humidity,
                unit: '%',
                icon: Icons.water_drop_outlined,
                decimals: 0,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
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
                  spacing: 16,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Target temperature',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          chamber.targetTemperature == null
                              ? '—'
                              : '${chamber.targetTemperature!.toStringAsFixed(1)} °C',
                          key: const ValueKey('target-brooder-temperature'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('edit-brooder-target-button'),
                      onPressed: canEditTarget
                          ? () => _editTarget(context)
                          : null,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Change'),
                    ),
                  ],
                ),
                if (targetExplanation != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    targetExplanation,
                    key: const ValueKey('brooder-target-edit-reason'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ] else if (controller.targetCommandPending) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Saving target — waiting for device acknowledgement…',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Configurable setpoint. Changing it never replaces the measured temperature.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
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
          const SizedBox(height: 8),
          const Divider(height: 1, color: AppColors.borderWarm),
          const SizedBox(height: 12),
          const Text(
            'LIFECYCLE ACTION',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          BrooderLifecycleControls(controller: controller),
        ],
      ),
    );
  }
}

class _BrooderTargetDialog extends StatefulWidget {
  const _BrooderTargetDialog({required this.initialValue});

  final double? initialValue;

  @override
  State<_BrooderTargetDialog> createState() => _BrooderTargetDialogState();
}

class _BrooderTargetDialogState extends State<_BrooderTargetDialog> {
  late final TextEditingController _textController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(
      text: widget.initialValue?.toStringAsFixed(1) ?? '',
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = double.tryParse(
      _textController.text.trim().replaceAll(',', '.'),
    );
    if (parsed == null || !parsed.isFinite || parsed <= 0 || parsed >= 100) {
      setState(() => _errorText = 'Enter a valid temperature in °C.');
      return;
    }
    Navigator.pop(context, parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Brooder target temperature'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This is a temperature setpoint. It changes only after the device acknowledges the command and does not verify a physical reading.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('brooder-target-field'),
              controller: _textController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Target temperature (°C)',
                errorText: _errorText,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('save-brooder-target-button'),
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryDark,
            foregroundColor: Colors.white,
          ),
          child: const Text('Save target'),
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
      key: ValueKey('manual-override-unavailable-brooder'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 15,
          color: AppColors.textSecondary,
        ),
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
