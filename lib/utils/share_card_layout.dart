// lib/utils/share_card_layout.dart

import 'package:devocional_nuevo/models/share_card_content.dart';

/// Layout constants and sizing decisions for the share image card.
///
/// The card is a fixed 4:5 portrait post, so it stays readable when a chat app
/// scales it to the screen width. The full text travels as the share caption.
class ShareCardLayout {
  /// Logical size. Kept narrow on purpose so text is large relative to the
  /// image; [pixelRatio] scales it up to [outputWidth].
  static const double cardWidth = 720;
  static const double cardHeight = 900;

  /// Width in pixels of the shared PNG.
  static const double outputWidth = 1080;

  /// Capture scale that turns [cardWidth] logical px into [outputWidth] px.
  static const double pixelRatio = outputWidth / cardWidth;

  static const double horizontalPadding = 52;
  static const double verticalPadding = 44;
  static const double primaryLineHeight = 1.35;

  final ShareCardContent content;

  const ShareCardLayout(this.content);

  /// Larger text for short verses; the card scales the rest down to fit.
  double get primaryFontSize {
    final length = content.primaryText.length;
    if (length < 120) return 56;
    if (length < 220) return 46;
    if (length < 330) return 38;
    return 32;
  }
}
