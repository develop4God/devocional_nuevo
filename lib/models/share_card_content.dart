// lib/models/share_card_content.dart

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/painting.dart' show Color, TextDirection;

/// App store a card points to: its name and mark are shown in the footer.
/// To support another store add a case here and its path in `StoreMark`.
enum ShareStore {
  googlePlay('Google Play'),
  appStore('App Store');

  /// Store brand name; intentionally not localized.
  final String displayName;

  const ShareStore(this.displayName);

  /// The store of the sharer's platform; Google Play unless on Apple's.
  static ShareStore forPlatform(TargetPlatform platform) {
    switch (platform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return ShareStore.appStore;
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return ShareStore.googlePlay;
    }
  }
}

/// Content-agnostic data rendered by the share image card.
///
/// Domain objects (devotionals, Bible verses, studies) are mapped to this
/// model outside the card, so the card, renderer and service never depend on
/// any domain type.
class ShareCardContent {
  /// Title centered at the top of the card (for example "Daily devotional").
  final String headerLabel;

  /// Optional second header line under [headerLabel] (for example the date).
  final String? headerSubLabel;

  /// Main text, the star of the card (the verse or key sentence).
  final String primaryText;

  /// Optional remote image for the background; a gradient is used when absent.
  final String? imageUrl;

  final String footerLeft;
  final String footerRight;

  /// Store whose mark is drawn before [footerRight]; none when null.
  final ShareStore? footerRightStore;

  /// Accent of the fallback gradient; the app theme's primary color when
  /// available.
  final Color accentColor;

  /// Reading direction of the content (set from the locale for RTL scripts).
  final TextDirection textDirection;

  const ShareCardContent({
    required this.headerLabel,
    this.headerSubLabel,
    required this.primaryText,
    this.imageUrl,
    required this.footerLeft,
    required this.footerRight,
    this.footerRightStore,
    this.textDirection = TextDirection.ltr,
    this.accentColor = defaultAccentColor,
  });

  /// Brand purple used when no theme colors are given.
  static const Color defaultAccentColor = Color(0xFF6B4FA0);
}
