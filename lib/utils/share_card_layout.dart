// lib/utils/share_card_layout.dart

import 'dart:math' as math;

import 'package:devocional_nuevo/models/share_card_content.dart';

/// Pure layout decisions for the share image card.
///
/// Line counts are conservative estimates (average glyph width factor) so the
/// excerpt is hidden rather than rendered as a 1-3 line fragment.
class ShareCardLayout {
  static const double cardWidth = 1080;
  static const double cardHeight = 1350;
  static const double imageBandHeight = 340;
  static const double footerHeight = 100;
  static const double horizontalPadding = 64;
  static const double bodyTopPadding = 48;
  static const double bodyBottomPadding = 40;
  static const double labelBlockHeight = 60;
  static const double secondaryFontSize = 30;
  static const double primaryLineHeight = 1.3;
  static const double secondaryLineHeight = 1.5;
  static const double _latinGlyphWidthFactor = 0.55;
  static const double _wideGlyphWidthFactor = 1.0;
  static final RegExp _wideScripts = RegExp(r'[\u3000-\u9FFF\uAC00-\uD7AF]');
  static const int minSecondaryLines = 4;

  final ShareCardContent content;

  const ShareCardLayout(this.content);

  double get primaryFontSize {
    final length = content.primaryText.length;
    if (length < 200) return 54;
    if (length < 330) return 44;
    return 36;
  }

  static const double _bodyHeight = cardHeight -
      imageBandHeight -
      footerHeight -
      bodyTopPadding -
      bodyBottomPadding;

  double get _glyphWidthFactor => _wideScripts.hasMatch(content.primaryText)
      ? _wideGlyphWidthFactor
      : _latinGlyphWidthFactor;

  int get _estimatedPrimaryLines {
    if (content.primaryText.isEmpty) return 0;
    const contentWidth = cardWidth - 2 * horizontalPadding;
    final charsPerLine = math.max(
      1,
      (contentWidth / (primaryFontSize * _glyphWidthFactor)).floor(),
    );
    return (content.primaryText.length / charsPerLine).ceil();
  }

  /// Hard cap for the primary text so it can never push past the card body.
  int get primaryMaxLines {
    final reserved = showSecondary
        ? 2 * labelBlockHeight +
            minSecondaryLines * secondaryFontSize * secondaryLineHeight
        : 0;
    final lines =
        ((_bodyHeight - reserved) / (primaryFontSize * primaryLineHeight))
            .floor();
    return math.max(1, lines);
  }

  /// Number of lines available to the excerpt after the primary text.
  int get secondaryMaxLines {
    final primaryHeight =
        _estimatedPrimaryLines * primaryFontSize * primaryLineHeight;
    const bodyHeight = _bodyHeight;
    final remaining = bodyHeight - 2 * labelBlockHeight - primaryHeight;
    return math.max(
      0,
      (remaining / (secondaryFontSize * secondaryLineHeight)).floor(),
    );
  }

  bool get showSecondary {
    final text = content.secondaryText;
    if (content.secondaryLabel == null || text == null) return false;
    if (text.trim().isEmpty) return false;
    return secondaryMaxLines >= minSecondaryLines;
  }
}
