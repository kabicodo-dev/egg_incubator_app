import 'package:flutter/material.dart';
import 'package:egg_incubator_app/theme/app_theme.dart';
import 'package:egg_incubator_app/models/species_data.dart';
import 'package:egg_incubator_app/screens/incubation/incubation_setup_screen.dart';
import 'package:egg_incubator_app/widgets/common/detail_rows.dart';
import 'package:egg_incubator_app/widgets/common/section_label.dart';
import 'package:egg_incubator_app/widgets/species_illustration.dart';

// ══════════════════════════════════════════════
// SPECIES DETAILS SCREEN
// ══════════════════════════════════════════════

class SpeciesDetailsScreen extends StatelessWidget {
  final SpeciesData species;
  const SpeciesDetailsScreen({super.key, required this.species});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(species.name)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: SpeciesIllustration(
                species: species.name,
                emoji: species.emoji,
                size: 80,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              species.name,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            InfoRow(
              icon: Icons.calendar_today,
              label: 'Incubation Duration',
              value: '${species.incubationDays} days',
            ),
            const SizedBox(height: 12),
            InfoRow(
              icon: Icons.thermostat,
              label: 'Temperature',
              value: species.temperature,
            ),
            const SizedBox(height: 12),
            InfoRow(
              icon: Icons.water_drop_outlined,
              label: 'Humidity',
              value: '${species.targetHumidity}% RH',
            ),
            const SizedBox(height: 8),
            const Text(
              'Temperature and humidity are settings, not live readings.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            // Owner-supplied lockdown guidance (2026-12-09). Guidance for the
            // selected species, not a live reading or controller setting.
            if (species.hasLockdownGuidance) ...[
              const SizedBox(height: 20),
              _LockdownBlock(species: species),
            ],
            const SizedBox(height: 20),
            const SectionLabel(text: 'ABOUT THIS SPECIES'),
            const SizedBox(height: 8),
            Text(
              species.description,
              style: const TextStyle(
                fontSize: 14,
                color: Colors.black54,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          IncubationSetupScreen(selectedSpecies: species),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryDark,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
                child: const Text(
                  'Continue',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lockdown guidance for one species. Laid out as stacked label/value pairs so
/// a long day range, a narrow 320 px screen and the 2.0 font scale all wrap
/// instead of overflowing a side-by-side row.
class _LockdownBlock extends StatelessWidget {
  final SpeciesData species;
  const _LockdownBlock({required this.species});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel(text: 'LOCKDOWN'),
          const SizedBox(height: 6),
          const Text(
            'Lockdown is the final days before hatch.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          _LockdownFact(
            label: 'Lockdown starts',
            value: species.lockdownStartLabel,
          ),
          _LockdownFact(
            label: 'Lockdown temperature',
            value: species.lockdownTemperature,
          ),
          _LockdownFact(
            label: 'Lockdown humidity',
            value: species.lockdownHumidity,
          ),
          const SizedBox(height: 2),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.pan_tool_alt_outlined,
                size: 18,
                color: AppColors.primaryDark,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Stop turning eggs',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Guidance for this species, not a live reading.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _LockdownFact extends StatelessWidget {
  final String label;
  final String value;
  const _LockdownFact({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
