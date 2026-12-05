@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/widgets/collapsible_search_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<InputDecoration> build(
    WidgetTester tester, {
    VoidCallback? onClear,
    ThemeData? theme,
  }) async {
    late InputDecoration decoration;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? ThemeData.light(),
        home: Builder(
          builder: (context) {
            decoration = buildSearchInputDecoration(
              context,
              hintText: 'Search...',
              onClear: onClear,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    return decoration;
  }

  group('buildSearchInputDecoration', () {
    testWidgets('uses the secondary-tinted card style in light theme', (
      tester,
    ) async {
      final d = await build(tester);
      final secondary = ThemeData.light().colorScheme.secondary;

      expect(d.filled, isTrue);
      expect(d.fillColor, secondary.withValues(alpha: 0.12));
      expect(
        (d.enabledBorder as OutlineInputBorder).borderSide.color,
        secondary.withValues(alpha: 0.35),
      );
      expect(
        (d.focusedBorder as OutlineInputBorder).borderSide.color,
        secondary,
      );
    });

    testWidgets('follows the theme in dark mode', (tester) async {
      final d = await build(tester, theme: ThemeData.dark());
      final secondary = ThemeData.dark().colorScheme.secondary;

      expect(d.fillColor, secondary.withValues(alpha: 0.12));
    });

    testWidgets('shows the clear button only when onClear is given', (
      tester,
    ) async {
      expect((await build(tester)).suffixIcon, isNull);
      expect((await build(tester, onClear: () {})).suffixIcon, isNotNull);
    });
  });
}
