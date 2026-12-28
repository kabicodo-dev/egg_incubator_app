import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/species_data.dart';
import '../theme/app_theme.dart';

/// Read-only species settings, never measured values or command inputs.
///
/// The three settings share one computed height and one width each, so the
/// tiles read as a single row even when a label has to wrap (for example
/// "Incubation Duration"): the tallest label is measured with
/// [TextPainter], two label lines are always reserved, and every tile uses
/// that same height with its content vertically centred.
class SpeciesProfileSummary extends StatelessWidget {
  const SpeciesProfileSummary({
    super.key,
    required this.species,
    this.compact = false,
  });

  final SpeciesData species;
  final bool compact;

  /// Stable keys for the three tiles, in display order, so layout tests can
  /// measure them without depending on their text.
  static const List<Key> tileKeys = <Key>[
    ValueKey<String>('species-profile-tile-temperature'),
    ValueKey<String>('species-profile-tile-humidity'),
    ValueKey<String>('species-profile-tile-duration'),
  ];

  /// Gap between tiles (same value the previous [Wrap] used).
  static const double _tileGap = 8;
  static const double _tileHorizontalPadding = 8;
  static const double _tileVerticalPadding = 12;
  static const double _valueLabelGap = 4;
  static const double _tileRadius = 12;

  static const TextStyle _valueStyle = TextStyle(
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const TextStyle _labelStyle = TextStyle(
    fontSize: 11,
    color: AppColors.textSecondary,
  );

  static double _measureTextHeight({
    required String text,
    required TextStyle style,
    required TextScaler textScaler,
    required TextDirection textDirection,
    required double maxWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: TextAlign.center,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: maxWidth);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScaler = MediaQuery.textScalerOf(context);
      final textDirection = Directionality.of(context);
      final defaultStyle = DefaultTextStyle.of(context).style;
      final valueStyle = defaultStyle.merge(_valueStyle);
      final labelStyle = defaultStyle.merge(_labelStyle);

      // Same stacking rule as before: one full-width tile per row on narrow
      // cards or at large text scales, otherwise three equal columns.
      final stacked =
          constraints.maxWidth < (compact ? 225 : 270) ||
          textScaler.scale(14) > 21;
      final availableWidth = constraints.hasBoundedWidth
          ? constraints.maxWidth
          : 300.0;
      final tileWidth = stacked
          ? availableWidth
          : (availableWidth - _tileGap * 2) / 3;
      final contentWidth = math.max(
        1.0,
        tileWidth - _tileHorizontalPadding * 2,
      );

      final entries = <(String, String)>[
        ('Temperature', species.temperature),
        ('Humidity', '${species.targetHumidity}% RH'),
        (
          compact ? 'Duration' : 'Incubation Duration',
          '${species.incubationDays} days',
        ),
      ];

      // Size every tile from the widest content: the tallest value, the
      // tallest wrapped label, and never less than two label lines.
      var valueHeight = 0.0;
      var wrappedLabelHeight = 0.0;
      var singleLabelLineHeight = 0.0;
      for (final (label, value) in entries) {
        valueHeight = math.max(
          valueHeight,
          _measureTextHeight(
            text: value,
            style: valueStyle,
            textScaler: textScaler,
            textDirection: textDirection,
            maxWidth: contentWidth,
          ),
        );
        wrappedLabelHeight = math.max(
          wrappedLabelHeight,
          _measureTextHeight(
            text: label,
            style: labelStyle,
            textScaler: textScaler,
            textDirection: textDirection,
            maxWidth: contentWidth,
          ),
        );
        singleLabelLineHeight = math.max(
          singleLabelLineHeight,
          _measureTextHeight(
            text: label,
            style: labelStyle,
            textScaler: textScaler,
            textDirection: textDirection,
            maxWidth: double.infinity,
          ),
        );
      }
      final reservedLabelHeight = math.max(
        wrappedLabelHeight,
        singleLabelLineHeight * 2,
      );
      // Rounded up so sub-pixel font metrics cannot leave one tile a hair
      // taller than the others; the slack stays inside the centring gap.
      final tileHeight =
          (valueHeight +
                  _valueLabelGap +
                  reservedLabelHeight +
                  _tileVerticalPadding * 2)
              .ceilToDouble();

      final tiles = <Widget>[
        for (var i = 0; i < entries.length; i++)
          _StatTile(
            key: tileKeys[i],
            value: entries[i].$2,
            label: entries[i].$1,
            valueStyle: valueStyle,
            labelStyle: labelStyle,
            minimumHeight: tileHeight,
          ),
      ];

      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var i = 0; i < tiles.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: _tileGap),
              tiles[i],
            ],
          ],
        );
      }
      return Row(
        children: <Widget>[
          for (var i = 0; i < tiles.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: _tileGap),
            // Equal flex: all three tiles get the same width.
            Expanded(child: tiles[i]),
          ],
        ],
      );
    },
  );
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.value,
    required this.label,
    required this.valueStyle,
    required this.labelStyle,
    required this.minimumHeight,
  });

  final String value;
  final String label;
  final TextStyle valueStyle;
  final TextStyle labelStyle;
  final double minimumHeight;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: minimumHeight),
    padding: const EdgeInsets.symmetric(
      horizontal: SpeciesProfileSummary._tileHorizontalPadding,
      vertical: SpeciesProfileSummary._tileVerticalPadding,
    ),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(SpeciesProfileSummary._tileRadius),
    ),
    child: Column(
      // Centre the content so a wrapped label grows into the shared height
      // instead of stretching its own tile.
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(value, textAlign: TextAlign.center, style: valueStyle),
        const SizedBox(height: SpeciesProfileSummary._valueLabelGap),
        Text(label, textAlign: TextAlign.center, style: labelStyle),
      ],
    ),
  );
}
