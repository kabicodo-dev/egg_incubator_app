import 'package:egg_incubator_app/models/species_descriptions.dart';

/// Kath relayed the team's final Quail duration on 2026-10-31.
/// See docs/reference/SmartHatch_Final_Species_Reference.md. This is not a physical clock,
/// automatic completion rule, or approval of unrelated stage/control values.
const approvedQuailIncubationDays = 18;

/// One species' lockdown guidance, transcribed from Kath's reference image
/// (2026-12-09). These are farmer guidance values for the selected species -
/// not live readings, controller-verified settings or a Start/settings
/// interface, and the preset row in the database has no matching columns.
class LockdownGuidance {
  final String startLabel;
  final String temperature;
  final String humidity;

  const LockdownGuidance({
    required this.startLabel,
    required this.temperature,
    required this.humidity,
  });
}

const chickenLockdownStartLabel = 'Day 18 of 21';
const chickenLockdownTemperature = '36.9\u201337.5\u00B0C';
const chickenLockdownHumidity = '65\u201370% RH';
const chickenLockdownGuidance = LockdownGuidance(
  startLabel: chickenLockdownStartLabel,
  temperature: chickenLockdownTemperature,
  humidity: chickenLockdownHumidity,
);

const duckLockdownStartLabel = 'Day 25 of 28';
const duckLockdownTemperature = '36.9\u201337.5\u00B0C';
const duckLockdownHumidity = '70\u201375% RH';
const duckLockdownGuidance = LockdownGuidance(
  startLabel: duckLockdownStartLabel,
  temperature: duckLockdownTemperature,
  humidity: duckLockdownHumidity,
);

const quailLockdownStartLabel = 'Day 14\u201315 of 18';
const quailLockdownTemperature = '37.2\u201337.5\u00B0C';
const quailLockdownHumidity = '65\u201370% RH';
const quailLockdownGuidance = LockdownGuidance(
  startLabel: quailLockdownStartLabel,
  temperature: quailLockdownTemperature,
  humidity: quailLockdownHumidity,
);

/// Guidance is chosen by species name, never read from the preset row.
const Map<String, LockdownGuidance> lockdownGuidanceByEggType = {
  'Chicken': chickenLockdownGuidance,
  'Duck': duckLockdownGuidance,
  'Quail': quailLockdownGuidance,
};

class SpeciesData {
  final int? id;
  final String name;
  final String emoji;
  final int incubationDays;
  final String temperature;
  final int targetHumidity;
  final String description;
  final String shortDescription;

  /// Lockdown start as a human-readable incubation day, e.g. 'Day 18 of 21'.
  final String lockdownStartLabel;

  /// Lockdown temperature range, e.g. '36.9-37.5 degrees C'.
  final String lockdownTemperature;

  /// Lockdown humidity range, e.g. '65-70% RH'.
  final String lockdownHumidity;

  const SpeciesData({
    this.id,
    required this.name,
    required this.emoji,
    required this.incubationDays,
    required this.temperature,
    required this.targetHumidity,
    required this.description,
    this.shortDescription = '',
    this.lockdownStartLabel = '',
    this.lockdownTemperature = '',
    this.lockdownHumidity = '',
  });

  /// True only when this species has a complete lockdown guidance set, so the
  /// details screen never renders a half-filled or invented lockdown block.
  bool get hasLockdownGuidance =>
      lockdownStartLabel.isNotEmpty &&
      lockdownTemperature.isNotEmpty &&
      lockdownHumidity.isNotEmpty;

  factory SpeciesData.fromPreset(Map<String, dynamic> preset) {
    final type = preset['egg_type'] as String? ?? '';
    final emojiMap = {
      'Chicken': '\uD83D\uDC14',
      'Duck': '\uD83D\uDC26',
      'Quail': '\uD83E\uDD5A',
    };
    final descMap = {
      'Chicken': chickenDetailedDescription,
      'Duck': duckDetailedDescription,
      'Quail': quailDetailedDescription,
    };
    final shortDescMap = {
      'Chicken': chickenShortDescription,
      'Duck': duckShortDescription,
      'Quail': quailShortDescription,
    };
    final temp = preset['target_temperature'];
    final tempStr = temp != null ? '$temp\u00B0C' : '37.5\u00B0C';
    final lockdown = lockdownGuidanceByEggType[type];
    return SpeciesData(
      id: preset['id'] as int?,
      name: type,
      emoji: emojiMap[type] ?? '\uD83E\uDD5A',
      // Stale/missing preset data must not undo the approved Quail duration.
      // Other species mappings stay unchanged; no stored row is modified here.
      incubationDays: type == 'Quail'
          ? approvedQuailIncubationDays
          : preset['incubation_days'] as int? ?? 21,
      temperature: tempStr,
      targetHumidity: (preset['target_humidity'] as num?)?.round() ?? 55,
      description: descMap[type] ?? 'Incubate eggs carefully.',
      shortDescription: shortDescMap[type] ?? '',
      lockdownStartLabel: lockdown?.startLabel ?? '',
      lockdownTemperature: lockdown?.temperature ?? '',
      lockdownHumidity: lockdown?.humidity ?? '',
    );
  }
}

const List<SpeciesData> defaultSpeciesList = [
  SpeciesData(
    name: 'Chicken',
    emoji: '\uD83D\uDC14',
    incubationDays: 21,
    temperature: '37.5\u00B0C',
    targetHumidity: 55,
    description: chickenDetailedDescription,
    shortDescription: chickenShortDescription,
    lockdownStartLabel: chickenLockdownStartLabel,
    lockdownTemperature: chickenLockdownTemperature,
    lockdownHumidity: chickenLockdownHumidity,
  ),
  SpeciesData(
    name: 'Duck',
    emoji: '\uD83D\uDC26',
    incubationDays: 28,
    temperature: '37.5\u00B0C',
    targetHumidity: 65,
    description: duckDetailedDescription,
    shortDescription: duckShortDescription,
    lockdownStartLabel: duckLockdownStartLabel,
    lockdownTemperature: duckLockdownTemperature,
    lockdownHumidity: duckLockdownHumidity,
  ),
  SpeciesData(
    name: 'Quail',
    emoji: '\uD83E\uDD5A',
    incubationDays: approvedQuailIncubationDays,
    temperature: '37.5\u00B0C',
    targetHumidity: 58,
    description: quailDetailedDescription,
    shortDescription: quailShortDescription,
    lockdownStartLabel: quailLockdownStartLabel,
    lockdownTemperature: quailLockdownTemperature,
    lockdownHumidity: quailLockdownHumidity,
  ),
];

/// Species description for a stored session's egg_type: the shared defaults
/// when the name matches, or a safe generic fallback for an unknown/legacy
/// value so the real batch still renders. Top-level so Home, the setup
/// guard, and Batch Details all resolve species identically.
SpeciesData speciesDataForName(String name) {
  for (final s in defaultSpeciesList) {
    if (s.name == name) return s;
  }
  return SpeciesData(
    name: name.isEmpty ? 'Eggs' : name,
    emoji: '\uD83E\uDD5A',
    incubationDays: 21,
    temperature: '37.5\u00B0C',
    targetHumidity: 55,
    description: '',
  );
}
