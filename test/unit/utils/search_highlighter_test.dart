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

    test('default highlight is a light secondary tint, not a solid fill', () {
      // ColorScheme.fromSwatch makes *Container colors fully saturated, which
      // hides the text, so the highlight must stay translucent.
      final swatchScheme = ColorScheme.fromSwatch(
        primarySwatch: Colors.deepPurple,
        accentColor: Colors.deepPurpleAccent,
      );
      final span =
          buildHighlightedTextSpans('grace', 'grace', swatchScheme).single;
      final background = span.style!.backgroundColor!;
      expect(background.a, lessThan(0.5));
      expect(background.toARGB32() & 0x00FFFFFF,
          swatchScheme.secondary.toARGB32() & 0x00FFFFFF);
      expect(span.style?.decorationColor, swatchScheme.secondary);
    });

    test('a query of only an accent mark does not throw or highlight', () {
      // U+0301 (combining acute) folds to nothing, so it must not become an
      // empty search term.
      late List<TextSpan> spans;
      expect(() {
        spans = buildHighlightedTextSpans('grace', '́', scheme);
      }, returnsNormally);
      expect(highlighted(spans), isEmpty);
      expect(joined(spans), 'grace');
    });

    test('an accent-only word next to a real word still highlights the word',
        () {
      final spans =
          buildHighlightedTextSpans('oración hoy', '́ oracion', scheme);
      expect(highlighted(spans), ['oración']);
      expect(joined(spans), 'oración hoy');
    });

    test('highlights characters outside the basic plane', () {
      // U+10400 (Deseret capital long I) lowercases to U+10428.
      final spans =
          buildHighlightedTextSpans('x \u{10400} y', '\u{10428}', scheme);
      expect(highlighted(spans), ['\u{10400}']);
      expect(joined(spans), 'x \u{10400} y');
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
    test('matches decomposed (NFD) accents and keeps the mark in the span', () {
      const nfd = 'Sanacio\u0301n del alma'; // "Sanación" with a combining mark
      final spans = buildHighlightedTextSpans(nfd, 'sanacion', scheme);
      expect(joined(spans), nfd);
      expect(highlighted(spans), ['Sanacio\u0301n']);
    });

    test('a decomposed query matches precomposed text', () {
      final spans = buildHighlightedTextSpans(
        'Sanación',
        'sanacio\u0301n',
        scheme,
      );
      expect(highlighted(spans), ['Sanación']);
    });

    test('highlights every match in a long text', () {
      final text = List.filled(5000, 'paz').join(' ');
      final spans = buildHighlightedTextSpans(text, 'paz', scheme);
      expect(joined(spans), text);
      expect(highlighted(spans), hasLength(5000));
    });
  });
}
