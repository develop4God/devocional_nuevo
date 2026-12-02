// lib/utils/devotional_share_card_mapper.dart

import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:flutter/painting.dart' show TextDirection;

/// Maps a [Devocional] to the content-agnostic [ShareCardContent].
class DevotionalShareCardMapper {
  /// Store brand name; intentionally not localized (the app ships on Google
  /// Play only).
  static const String _playStoreLabel = 'Google Play';
  static final RegExp _trailingColon = RegExp(r'\s*[:\uFF1A]\s*$');

  static ShareCardContent map(
    Devocional devocional, {
    required String dateLabel,
    String? imageUrl,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    final reflection = devocional.reflexion.trim();
    final hasReflection = reflection.isNotEmpty;
    return ShareCardContent(
      headerLabel: '${'devotionals.devotional_of_the_day'.tr()} · $dateLabel',
      primaryText: devocional.versiculo,
      secondaryLabel: hasReflection
          ? 'devotionals.reflection'.tr().replaceFirst(_trailingColon, '')
          : null,
      secondaryText: hasReflection ? reflection : null,
      imageUrl: imageUrl ?? devocional.imageUrl,
      footerLeft: 'app.title'.tr(),
      footerRight: _playStoreLabel,
      textDirection: textDirection,
    );
  }
}
