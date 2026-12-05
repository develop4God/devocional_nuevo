import 'package:devocional_nuevo/utils/search_query_matcher.dart';
import 'package:flutter/material.dart';

/// Builds text spans for [text] with every occurrence of the terms in [query]
/// highlighted, case- and accent-insensitively (the same rules as
/// [matchesSearchQuery]). The original text is preserved in the spans.
///
/// [baseStyle] styles plain and highlighted spans; when omitted, the Bible
/// reader style (15px, `onSurface`, 1.4 line height) is used. Matches get a
/// light translucent secondary tint with a secondary underline. Shared by the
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
  final terms = searchTermsOf(query);
  if (terms.isEmpty) return [TextSpan(text: text, style: plainStyle)];

  final folded = _FoldedText.of(text);
  final spans = <TextSpan>[];
  var lastIndex = 0; // position in the original text

  while (lastIndex < text.length) {
    var matchStart = -1; // positions in the folded text
    var matchEnd = -1;
    final searchFrom = folded.foldedIndexAtOrAfter(lastIndex);

    for (final term in terms) {
      final index = folded.text.indexOf(term, searchFrom);
      if (index != -1 && (matchStart == -1 || index < matchStart)) {
        matchStart = index;
        matchEnd = index + term.length;
      }
    }

    if (matchStart == -1) {
      spans.add(TextSpan(text: text.substring(lastIndex), style: plainStyle));
      break;
    }

    final origStart = folded.origStart[matchStart];
    final origEnd = folded.origEnd[matchEnd - 1];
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

/// Folded (accent- and case-insensitive) text. For every folded code unit it
/// keeps the original start and end offsets of the character it came from.
/// Folding works per character (per rune), so characters outside the basic
/// plane, which are surrogate pairs in UTF-16, fold correctly too.
class _FoldedText {
  final String text;
  final List<int> origStart;
  final List<int> origEnd;

  _FoldedText(this.text, this.origStart, this.origEnd);

  factory _FoldedText.of(String source) {
    final buffer = StringBuffer();
    final starts = <int>[];
    final ends = <int>[];
    var offset = 0;
    for (final rune in source.runes) {
      final char = String.fromCharCodes([rune]);
      final folded = foldSearchText(char);
      buffer.write(folded);
      for (var j = 0; j < folded.length; j++) {
        starts.add(offset);
        ends.add(offset + char.length);
      }
      offset += char.length;
    }
    return _FoldedText(buffer.toString(), starts, ends);
  }

  /// First folded position whose original character starts at or after
  /// [orig].
  int foldedIndexAtOrAfter(int orig) {
    // origStart is non-decreasing, so binary search keeps this O(log n).
    var low = 0;
    var high = origStart.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (origStart[mid] >= orig) {
        high = mid;
      } else {
        low = mid + 1;
      }
    }
    return low;
  }
}
