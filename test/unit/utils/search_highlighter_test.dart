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

    test('empty text yields no spans', () {
      expect(buildHighlightedTextSpans('', 'a', scheme), isEmpty);
    });
  });
}
