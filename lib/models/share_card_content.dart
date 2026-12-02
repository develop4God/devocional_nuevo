// lib/models/share_card_content.dart

import 'package:flutter/painting.dart' show TextDirection;

/// Content-agnostic data rendered by the share image card.
///
/// Domain objects (devotionals, Bible verses, studies) are mapped to this
/// model outside the card, so the card, renderer and service never depend on
/// any domain type.
class ShareCardContent {
  /// Label shown over the image band (for example "Daily devotional · date").
  final String headerLabel;

  /// Main highlighted text (the verse or key sentence).
  final String primaryText;

  /// Small label above [secondaryText]. Both must be set to show an excerpt.
  final String? secondaryLabel;

  /// Optional excerpt shown below the primary text when space allows.
  final String? secondaryText;

  /// Optional remote image for the top band; a gradient is used when absent.
  final String? imageUrl;

  final String footerLeft;
  final String footerRight;

  /// Reading direction of the content (set from the locale for RTL scripts).
  final TextDirection textDirection;

  const ShareCardContent({
    required this.headerLabel,
    required this.primaryText,
    this.secondaryLabel,
    this.secondaryText,
    this.imageUrl,
    required this.footerLeft,
    required this.footerRight,
    this.textDirection = TextDirection.ltr,
  });
}
