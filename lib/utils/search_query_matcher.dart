import 'package:diacritic/diacritic.dart';

/// Splits a search query into lowercase, non-empty words.
///
/// Shared by the match highlighter and the list filter so word splitting is
/// defined once.
List<String> splitSearchWords(String query) {
  return query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
}

/// Lowercases [text] and strips accents, so "Sanación" becomes "sanacion".
/// The single folding rule shared by the list filter and the highlighter.
String foldSearchText(String text) => removeDiacritics(text).toLowerCase();

/// The folded search terms of [query]. Words that fold to nothing (for example
/// a lone accent mark) are dropped, so they never match or highlight anything.
List<String> searchTermsOf(String query) {
  return splitSearchWords(query)
      .map(foldSearchText)
      .where((term) => term.isNotEmpty)
      .toList();
}

/// Returns true when [text] contains every term of [query] (AND,
/// case- and accent-insensitive: "sanacion" matches "Sanación"). An empty or
/// whitespace-only query matches everything.
bool matchesSearchQuery(String text, String query) {
  final terms = searchTermsOf(query);
  if (terms.isEmpty) return true;
  final foldedText = foldSearchText(text);
  return terms.every(foldedText.contains);
}

/// Filters [items] keeping those whose [textOf] value matches [query].
List<T> filterBySearchQuery<T>(
  List<T> items,
  String query,
  String Function(T item) textOf,
) {
  return items
      .where((item) => matchesSearchQuery(textOf(item), query))
      .toList();
}
