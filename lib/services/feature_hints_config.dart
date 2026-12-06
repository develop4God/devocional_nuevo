import 'dart:ui' show Size;

import 'package:devocional_nuevo/utils/window_size_class.dart';

/// Tunables of the "What's new" feature-hints card.
class FeatureHintsConfig {
  /// Launches on which the card is shown before it hides on its own.
  final int maxLaunches;

  /// Animation height as a fraction of the screen height, per size class.
  final double compactHeightFraction;
  final double mediumHeightFraction;
  final double expandedHeightFraction;

  /// Shortest side separating compact from medium phones.
  final double mediumShortestSide;

  /// Shortest side from which the device is a tablet (expanded).
  final double tabletShortestSide;

  /// Card width cap on tablets, as a fraction of the screen width.
  final double expandedMaxWidthFraction;

  const FeatureHintsConfig({
    this.maxLaunches = 1,
    this.compactHeightFraction = 0.28,
    this.mediumHeightFraction = 0.32,
    this.expandedHeightFraction = 0.30,
    this.mediumShortestSide = 360,
    this.tabletShortestSide = kTabletShortestSide,
    this.expandedMaxWidthFraction = 0.7,
  });

  WindowSizeClass sizeClassOf(Size size) => WindowSizeClass.of(
        size,
        mediumShortestSide: mediumShortestSide,
        tabletShortestSide: tabletShortestSide,
      );

  /// Animation height for a screen of [size].
  double animationHeightFor(Size size) {
    final fraction = switch (sizeClassOf(size)) {
      WindowSizeClass.compact => compactHeightFraction,
      WindowSizeClass.medium => mediumHeightFraction,
      WindowSizeClass.expanded => expandedHeightFraction,
    };
    return size.height * fraction;
  }

  /// Card width cap for a screen of [size] (unbounded on phones).
  double maxWidthFor(Size size) => sizeClassOf(size) == WindowSizeClass.expanded
      ? size.width * expandedMaxWidthFraction
      : double.infinity;
}
