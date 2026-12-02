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

/// Returns true when [text] contains every word of [query] (AND,
/// case-insensitive). An empty or whitespace-only query matches everything.
bool matchesSearchQuery(String text, String query) {
  final words = splitSearchWords(query);
  if (words.isEmpty) return true;
  final lowerText = text.toLowerCase();
  return words.every(lowerText.contains);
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
