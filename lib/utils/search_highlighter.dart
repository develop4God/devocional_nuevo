import 'package:devocional_nuevo/utils/search_query_matcher.dart';
import 'package:flutter/material.dart';

/// Builds text spans for [text] with every occurrence of the words in [query]
/// highlighted, case- and accent-insensitively (the same rules as
/// [matchesSearchQuery]). The original text is preserved in the spans.
///
/// [baseStyle] styles plain and highlighted spans; when omitted, the Bible
/// reader style (15px, `onSurface`, 1.4 line height) is used. Shared by the
/// Bible search overlay and the prayers lists.
List<TextSpan> buildHighlightedTextSpans(
  String text,
  String query,
  ColorScheme colorScheme, {
  TextStyle? baseStyle,
}) {
  final plainStyle = baseStyle ??
      TextStyle(fontSize: 15, color: colorScheme.onSurface, height: 1.4);
  final highlightStyle = plainStyle.copyWith(
    fontWeight: FontWeight.bold,
    backgroundColor: colorScheme.secondary.withValues(alpha: 0.25),
    decoration: TextDecoration.underline,
    decorationColor: colorScheme.secondary,
  );

  if (text.isEmpty) return [];
  final queryWords = splitSearchWords(query).map(foldSearchText).toList();
  if (queryWords.isEmpty) return [TextSpan(text: text, style: plainStyle)];

  final folded = _foldWithIndexMap(text);
  final spans = <TextSpan>[];
  var lastIndex = 0; // position in the original text

  while (lastIndex < text.length) {
    var matchStart = -1; // positions in the folded text
    var matchEnd = -1;
    final searchFrom = folded.foldedIndexOf(lastIndex);

    for (final word in queryWords) {
      final index = folded.text.indexOf(word, searchFrom);
      if (index != -1 && (matchStart == -1 || index < matchStart)) {
        matchStart = index;
        matchEnd = index + word.length;
      }
    }

    if (matchStart == -1) {
      spans.add(TextSpan(text: text.substring(lastIndex), style: plainStyle));
      break;
    }

    final origStart = folded.origIndex[matchStart];
    final origEnd = folded.origIndex[matchEnd - 1] + 1;
    if (origStart > lastIndex) {
      spans.add(
        TextSpan(text: text.substring(lastIndex, origStart), style: plainStyle),
      );
    }
    spans.add(
      TextSpan(
        text: text.substring(origStart, origEnd),
        style: highlightStyle,
      ),
    );
    lastIndex = origEnd;
  }

  return spans;
}

/// Text that renders [text] with the words of [query] highlighted, in [style].
class HighlightedSearchText extends StatelessWidget {
  final String text;
  final String query;
  final TextStyle? style;

  const HighlightedSearchText({
    super.key,
    required this.text,
    required this.query,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final base = DefaultTextStyle.of(context).style.merge(style);
    return Text.rich(
      TextSpan(
        children: buildHighlightedTextSpans(
          text,
          query,
          colorScheme,
          baseStyle: base,
        ),
      ),
    );
  }
}

/// Folded (accent- and case-insensitive) text with, for every folded code
/// unit, the index of the original code unit it came from.
class _FoldedText {
  final String text;
  final List<int> origIndex;

  _FoldedText(this.text, this.origIndex);

  /// First folded position that maps to an original index >= [orig].
  int foldedIndexOf(int orig) {
    final i = origIndex.indexWhere((o) => o >= orig);
    return i == -1 ? text.length : i;
  }
}

_FoldedText _foldWithIndexMap(String text) {
  final buffer = StringBuffer();
  final origIndex = <int>[];
  for (var i = 0; i < text.length; i++) {
    final folded = foldSearchText(text[i]);
    buffer.write(folded);
    for (var j = 0; j < folded.length; j++) {
      origIndex.add(i);
    }
  }
  return _FoldedText(buffer.toString(), origIndex);
}
