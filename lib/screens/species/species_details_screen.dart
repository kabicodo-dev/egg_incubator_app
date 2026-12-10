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

  /// Stable keys for the three lockdown inner cards, in display order, so
  /// layout tests can locate each card without matching one of the identical
  /// labels in the profile rows above.
  static const Key lockdownTemperatureCardKey = ValueKey<String>(
    'lockdown-card-temperature',
  );
  static const Key lockdownHumidityCardKey = ValueKey<String>(
    'lockdown-card-humidity',
  );
  static const Key lockdownTurningCardKey = ValueKey<String>(
    'lockdown-card-turning',
  );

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

/// Lockdown guidance for one species.
///
/// The outer card keeps the LOCKDOWN heading and the source day line
/// ("Day 18 of 21"); every remaining fact gets its own small inner card so the
/// values are scannable instead of one dense block. The cards sit in one row
/// only when the inner width allows it - on a 320 px screen or a large text
/// scale they stack full width instead of squeezing label and value.
class _LockdownBlock extends StatelessWidget {
  final SpeciesData species;
  const _LockdownBlock({required this.species});

  static const TextStyle _captionStyle = TextStyle(
    color: AppColors.textSecondary,
    fontSize: 12,
    height: 1.4,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.borderWarm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel(text: 'LOCKDOWN'),
          const SizedBox(height: AppSpacing.sm),
          // The day line stays part of the outer card, not an inner fact card:
          // it says when lockdown starts, it is not a setting like the rest.
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Lockdown starts', style: _captionStyle),
              _LockdownDayPill(label: species.lockdownStartLabel),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _LockdownFactGrid(
            children: [
              _LockdownFactCard(
                key: SpeciesDetailsScreen.lockdownTemperatureCardKey,
                icon: Icons.thermostat,
                label: 'Temperature',
                value: species.lockdownTemperature,
              ),
              _LockdownFactCard(
                key: SpeciesDetailsScreen.lockdownHumidityCardKey,
                icon: Icons.water_drop_outlined,
                label: 'Humidity',
                value: species.lockdownHumidity,
              ),
              _LockdownFactCard(
                key: SpeciesDetailsScreen.lockdownTurningCardKey,
                icon: Icons.pan_tool_alt_outlined,
                label: 'Egg turning',
                value: 'Stop turning eggs',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Text(
            'Lockdown is the final days before hatch.',
            style: _captionStyle,
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Guidance for this species, not a live reading.',
            style: _captionStyle,
          ),
        ],
      ),
    );
  }
}

/// The lockdown start day as a warm pill, so the one date-like fact reads
/// differently from the three guidance cards below it.
class _LockdownDayPill extends StatelessWidget {
  final String label;
  const _LockdownDayPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.peach,
        borderRadius: BorderRadius.circular(AppRadius.badge),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// One guidance fact: a small icon + label header above the value.
class _LockdownFactCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _LockdownFactCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  static const double _iconSize = 18;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: AppColors.borderWarm),
      ),
      // Label and value are one piece of information for TalkBack.
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: _iconSize, color: AppColors.primaryDark),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              value,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Places the guidance cards in a row of equal columns when the available
/// width (and text scale) leaves each card enough room for its icon, label and
/// value; otherwise it stacks them full width.
class _LockdownFactGrid extends StatelessWidget {
  final List<Widget> children;
  const _LockdownFactGrid({required this.children});

  /// Three columns only earn their keep when each card can hold the 18 px
  /// icon plus a label such as "Temperature" on one line: below this inner
  /// width the label would break mid-word, so stacked cards read better.
  static const double _minColumnWidth = 460;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : _minColumnWidth;
        // 14 px body text at scale > 1.5 no longer fits a third of the row
        // without wrapping every value into three lines.
        final stacked =
            availableWidth < _minColumnWidth ||
            MediaQuery.textScalerOf(context).scale(14) > 21;

        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < children.length; index++) ...[
                if (index > 0) const SizedBox(height: AppSpacing.sm),
                children[index],
              ],
            ],
          );
        }

        // IntrinsicHeight keeps the three cards the same height when one label
        // wraps to two lines.
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < children.length; index++) ...[
                if (index > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(child: children[index]),
              ],
            ],
          ),
        );
      },
    );
  }
}
