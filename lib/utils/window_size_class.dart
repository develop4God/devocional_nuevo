import 'dart:ui' show Size;

/// Shortest side (logical pixels) from which a device is treated as a tablet.
const double kTabletShortestSide = 600;

/// Coarse device size class, decided by the shortest screen side.
enum WindowSizeClass {
  compact,
  medium,
  expanded;

  /// [mediumShortestSide] separates compact from medium phones;
  /// [tabletShortestSide] separates phones from tablets (expanded).
  static WindowSizeClass of(
    Size size, {
    required double mediumShortestSide,
    double tabletShortestSide = kTabletShortestSide,
  }) {
    final side = size.shortestSide;
    if (side >= tabletShortestSide) return WindowSizeClass.expanded;
    if (side >= mediumShortestSide) return WindowSizeClass.medium;
    return WindowSizeClass.compact;
  }
}

/// True when [size] belongs to a tablet.
bool isTabletSize(Size size,
        {double tabletShortestSide = kTabletShortestSide}) =>
    size.shortestSide >= tabletShortestSide;
