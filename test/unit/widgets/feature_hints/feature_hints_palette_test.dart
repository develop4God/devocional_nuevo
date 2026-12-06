@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/utils/constants/theme_constants.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hints_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  final schemes = <String, ColorScheme>{
    for (final family in appThemeFamilies.entries)
      for (final variant in family.value.entries)
        '${family.key}/${variant.key}': variant.value.colorScheme,
  };

  test('covers every theme family in both brightnesses', () {
    expect(schemes.length, greaterThanOrEqualTo(8));
  });

  for (final entry in schemes.entries) {
    group(entry.key, () {
      final palette = FeatureHintsPalette.of(entry.value);

      test('ink is readable on both ends of the background (>= 4.5:1)', () {
        expect(_contrast(palette.ink, palette.backgroundTop), greaterThan(4.5));
        expect(
          _contrast(palette.ink, palette.backgroundBottom),
          greaterThan(4.5),
        );
      });

      test('button label is readable on the accent (>= 4.5:1)', () {
        expect(_contrast(palette.onAccent, palette.accent), greaterThan(4.5));
      });

      test('accent is the theme secondary color', () {
        expect(palette.accent, entry.value.secondary);
      });
    });
  }

  test('the background is tinted by the secondary color, not plain surface',
      () {
    final scheme = schemes.values.first;
    final palette = FeatureHintsPalette.of(scheme);

    expect(palette.backgroundTop, isNot(scheme.surface));
    expect(palette.backgroundBottom, isNot(palette.backgroundTop));
  });
}
