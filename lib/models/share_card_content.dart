// lib/models/share_card_content.dart

import 'package:flutter/painting.dart' show Color, TextDirection;

/// Content-agnostic data rendered by the share image card.
///
/// Domain objects (devotionals, Bible verses, studies) are mapped to this
/// model outside the card, so the card, renderer and service never depend on
/// any domain type.
class ShareCardContent {
  /// Label shown at the top of the card (for example "Daily devotional · date").
  final String headerLabel;

  /// Main text, the star of the card (the verse or key sentence).
  final String primaryText;

  /// Optional remote image for the background; a gradient is used when absent.
  final String? imageUrl;

  final String footerLeft;
  final String footerRight;

  /// Accent of the fallback gradient; the app theme's primary color when
  /// available.
  final Color accentColor;

  /// Reading direction of the content (set from the locale for RTL scripts).
  final TextDirection textDirection;

  const ShareCardContent({
    required this.headerLabel,
    required this.primaryText,
    this.imageUrl,
    required this.footerLeft,
    required this.footerRight,
    this.textDirection = TextDirection.ltr,
    this.accentColor = defaultAccentColor,
  });

  /// Brand purple used when no theme colors are given.
  static const Color defaultAccentColor = Color(0xFF6B4FA0);
}
