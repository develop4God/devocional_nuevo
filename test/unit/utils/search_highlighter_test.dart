@Tags(['unit', 'utils'])
library;

import 'package:devocional_nuevo/utils/search_highlighter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final scheme = ColorScheme.fromSeed(seedColor: Colors.blue);

  String joined(List<TextSpan> spans) => spans.map((s) => s.text).join();

  List<String> highlighted(List<TextSpan> spans) => spans
      .where((s) => s.style?.fontWeight == FontWeight.bold)
      .map((s) => s.text!)
      .toList();

  group('buildHighlightedTextSpans', () {
    test('empty or whitespace query returns the text as one plain span', () {
      for (final query in ['', '   ']) {
        final spans =
            buildHighlightedTextSpans('In the beginning', query, scheme);
        expect(spans, hasLength(1));
        expect(spans.single.text, 'In the beginning');
        expect(highlighted(spans), isEmpty);
      }
    });

    test('highlights each query word case-insensitively, keeps text intact',
        () {
      final spans = buildHighlightedTextSpans(
          'God so loved the World', 'GOD world', scheme);
      expect(highlighted(spans), ['God', 'World']);
      expect(joined(spans), 'God so loved the World');
    });

    test('highlights repeated occurrences', () {
      final spans = buildHighlightedTextSpans('love and love', 'love', scheme);
      expect(highlighted(spans), ['love', 'love']);
      expect(joined(spans), 'love and love');
    });

    test('no match returns the full text without highlights', () {
      final spans = buildHighlightedTextSpans('grace and peace', 'zzz', scheme);
      expect(highlighted(spans), isEmpty);
      expect(joined(spans), 'grace and peace');
    });

    test('highlight is a translucent secondary tint, not a solid fill', () {
      // The app themes use ColorScheme.fromSwatch, where secondaryContainer
      // is the full-strength secondary color and would hide the text.
      final swatchScheme = ColorScheme.fromSwatch(
        primarySwatch: Colors.deepPurple,
        accentColor: Colors.deepPurpleAccent,
      );
      final span =
          buildHighlightedTextSpans('grace', 'grace', swatchScheme).single;
      final background = span.style!.backgroundColor!;
      expect(background.toARGB32() & 0x00FFFFFF,
          swatchScheme.secondary.toARGB32() & 0x00FFFFFF);
      expect(background.a, lessThan(0.5));
      expect(span.style?.decorationColor, swatchScheme.secondary);
    });

    test('empty text yields no spans', () {
      expect(buildHighlightedTextSpans('', 'a', scheme), isEmpty);
    });

    test('is accent-insensitive in both directions, keeps original text', () {
      final spans = buildHighlightedTextSpans(
          'Oración de sanación', 'oracion SANACION', scheme);
      expect(highlighted(spans), ['Oración', 'sanación']);
      expect(joined(spans), 'Oración de sanación');

      final reverse =
          buildHighlightedTextSpans('Oracion y sanacion', 'sanación', scheme);
      expect(highlighted(reverse), ['sanacion']);
      expect(joined(reverse), 'Oracion y sanacion');
    });

    test('baseStyle is applied to plain and highlighted spans', () {
      const base = TextStyle(fontSize: 22, color: Colors.green);
      final spans = buildHighlightedTextSpans(
          'grace and peace', 'peace', scheme,
          baseStyle: base);
      expect(spans, hasLength(2));
      for (final span in spans) {
        expect(span.style?.fontSize, 22);
      }
      expect(spans.first.style?.color, Colors.green);
      expect(spans.last.style?.fontWeight, FontWeight.bold);
    });

    test('default style is unchanged when baseStyle is omitted', () {
      final spans = buildHighlightedTextSpans('a b', 'zzz', scheme);
      expect(spans.single.style?.fontSize, 15);
      expect(spans.single.style?.height, 1.4);
    });
  });
}
