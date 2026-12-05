@Tags(['critical', 'unit', 'utils'])
library;

import 'package:devocional_nuevo/utils/search_query_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('matchesSearchQuery', () {
    test('matches decomposed (NFD) accents in text and query', () {
      expect(matchesSearchQuery('Sanacio\u0301n', 'sanacion'), isTrue);
      expect(matchesSearchQuery('Sanación', 'sanacio\u0301n'), isTrue);
      expect(matchesSearchQuery('Sanacio\u0301n', 'paz'), isFalse);
    });

    test('empty query matches everything', () {
      expect(matchesSearchQuery('Any text', ''), isTrue);
    });

    test('whitespace-only query matches everything', () {
      expect(matchesSearchQuery('Any text', '   \t '), isTrue);
    });

    test('matches case-insensitively', () {
      expect(matchesSearchQuery('Thank You Lord', 'thank YOU'), isTrue);
    });

    test('matches without typing accents (query without, text with)', () {
      expect(matchesSearchQuery('Gracias por la sanación', 'sanacion'), isTrue);
      expect(matchesSearchQuery('Louange et café', 'cafe'), isTrue);
      expect(
          matchesSearchQuery('Oração pela família', 'oracao familia'), isTrue);
    });

    test('matches when the query has accents and the text does not', () {
      expect(matchesSearchQuery('sanacion de mi madre', 'sanación'), isTrue);
    });

    test('folds uppercase accented letters and ñ / ç', () {
      expect(matchesSearchQuery('SANACIÓN', 'sanacion'), isTrue);
      expect(matchesSearchQuery('El niño', 'nino'), isTrue);
      expect(matchesSearchQuery('Ação de graças', 'acao'), isTrue);
    });

    test('accent folding does not create false matches', () {
      expect(matchesSearchQuery('Gracias por la sanación', 'salud'), isFalse);
      expect(matchesSearchQuery('el niño', 'nina'), isFalse);
    });

    test('non-Latin scripts still match themselves', () {
      expect(matchesSearchQuery('प्रभु का धन्यवाद', 'धन्यवाद'), isTrue);
      expect(matchesSearchQuery('神に感謝します', '感謝'), isTrue);
      expect(matchesSearchQuery('प्रभु का धन्यवाद', 'प्रार्थना'), isFalse);
    });

    test('requires all words (AND), in any order', () {
      expect(
        matchesSearchQuery('healing for my mother', 'mother healing'),
        isTrue,
      );
      expect(
        matchesSearchQuery('healing for my mother', 'healing father'),
        isFalse,
      );
    });

    test('matches partial words', () {
      expect(matchesSearchQuery('gratitude', 'grati'), isTrue);
    });

    test('returns false when nothing matches', () {
      expect(matchesSearchQuery('hello world', 'xyz'), isFalse);
    });

    test('returns false for empty text with a non-empty query', () {
      expect(matchesSearchQuery('', 'a'), isFalse);
    });

    test('a query that folds to nothing (accent mark only) matches everything',
        () {
      expect(matchesSearchQuery('hello world', '́'), isTrue);
    });

    test('extra whitespace between words is ignored', () {
      expect(
        matchesSearchQuery('hello big world', '  hello    world '),
        isTrue,
      );
    });
  });

  group('filterBySearchQuery', () {
    final items = ['Alpha healing', 'Beta family', 'Gamma Healing job'];

    test('returns all items for an empty query', () {
      expect(filterBySearchQuery<String>(items, '', (s) => s), items);
    });

    test('keeps only matching items, preserving order', () {
      expect(
        filterBySearchQuery<String>(items, 'healing', (s) => s),
        ['Alpha healing', 'Gamma Healing job'],
      );
    });

    test('uses the supplied text extractor', () {
      final pairs = [(1, 'one'), (2, 'two')];
      expect(
        filterBySearchQuery<(int, String)>(pairs, 'two', (p) => p.$2),
        [(2, 'two')],
      );
    });

    test('returns an empty list when nothing matches or input is empty', () {
      expect(filterBySearchQuery<String>(items, 'zzz', (s) => s), isEmpty);
      expect(filterBySearchQuery<String>([], 'a', (s) => s), isEmpty);
    });
  });
}
