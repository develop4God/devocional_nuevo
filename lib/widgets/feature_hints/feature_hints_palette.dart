import 'package:flutter/material.dart';

/// Colors of the "What's new" overlay, derived from the theme's secondary
/// color so it follows whichever theme the user picked.
///
/// Light themes get a light secondary tint with a dark shade of the same hue
/// as ink; dark themes mix the secondary into the dark surface and keep the
/// theme's light text.
class FeatureHintsPalette {
  final Color backgroundTop;
  final Color backgroundBottom;
  final Color ink;
  final Color accent;
  final Color onAccent;
  final Color animationCard;

  const FeatureHintsPalette._({
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.ink,
    required this.accent,
    required this.onAccent,
    required this.animationCard,
  });

  factory FeatureHintsPalette.of(ColorScheme scheme) {
    final secondary = scheme.secondary;
    final isLight = scheme.brightness == Brightness.light;
    return FeatureHintsPalette._(
      backgroundTop:
          Color.lerp(scheme.surface, secondary, isLight ? 0.22 : 0.18)!,
      backgroundBottom:
          Color.lerp(scheme.surface, secondary, isLight ? 0.45 : 0.32)!,
      ink: isLight
          ? Color.lerp(secondary, Colors.black, 0.65)!
          : scheme.onSurface,
      accent: secondary,
      onAccent: _readableOn(secondary),
      animationCard: isLight
          ? Colors.white.withValues(alpha: 0.95)
          : scheme.surfaceContainerHigh,
    );
  }

  static Color _readableOn(Color background) {
    final luminance = background.computeLuminance();
    // Contrast against white vs. black; pick the larger.
    final withWhite = 1.05 / (luminance + 0.05);
    final withBlack = (luminance + 0.05) / 0.05;
    return withWhite >= withBlack ? Colors.white : Colors.black;
  }
}
