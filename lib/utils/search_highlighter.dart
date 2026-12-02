import 'package:devocional_nuevo/utils/search_query_matcher.dart';
import 'package:flutter/material.dart';

/// Builds text spans for [text] with every occurrence of the words in [query]
/// highlighted. Extracted from the Bible search overlay so other searchable
/// lists can reuse it.
List<TextSpan> buildHighlightedTextSpans(
  String text,
  String query,
  ColorScheme colorScheme,
) {
  if (query.trim().isEmpty) {
    return [
      TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 15,
          color: colorScheme.onSurface,
          height: 1.4,
        ),
      ),
    ];
  }

  final List<TextSpan> spans = [];
  final lowerText = text.toLowerCase();
  final queryWords = splitSearchWords(query);

  int lastIndex = 0;

  while (lastIndex < text.length) {
    int matchIndex = -1;
    int matchLength = 0;

    for (final word in queryWords) {
      if (word.isEmpty) continue;
      final index = lowerText.indexOf(word, lastIndex);
      if (index != -1 && (matchIndex == -1 || index < matchIndex)) {
        matchIndex = index;
        matchLength = word.length;
      }
    }

    if (matchIndex == -1) {
      spans.add(
        TextSpan(
          text: text.substring(lastIndex),
          style: TextStyle(
            fontSize: 15,
            color: colorScheme.onSurface,
            height: 1.4,
          ),
        ),
      );
      break;
    }

    if (matchIndex > lastIndex) {
      spans.add(
        TextSpan(
          text: text.substring(lastIndex, matchIndex),
          style: TextStyle(
            fontSize: 15,
            color: colorScheme.onSurface,
            height: 1.4,
          ),
        ),
      );
    }

    spans.add(
      TextSpan(
        text: text.substring(matchIndex, matchIndex + matchLength),
        style: TextStyle(
          fontSize: 15,
          color: colorScheme.onSurface,
          height: 1.4,
          fontWeight: FontWeight.bold,
          backgroundColor: colorScheme.primaryContainer,
          decoration: TextDecoration.underline,
          decorationColor: colorScheme.primary,
        ),
      ),
    );

    lastIndex = matchIndex + matchLength;
  }

  return spans;
}
