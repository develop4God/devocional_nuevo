// lib/utils/devotional_share_card_mapper.dart

import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:flutter/painting.dart' show Color, TextDirection;

/// Maps a [Devocional] to the content-agnostic [ShareCardContent].
class DevotionalShareCardMapper {
  static ShareCardContent map(
    Devocional devocional, {
    required String dateLabel,
    String? imageUrl,
    TextDirection textDirection = TextDirection.ltr,
    Color accentColor = ShareCardContent.defaultAccentColor,
    ShareStore store = ShareStore.googlePlay,
  }) {
    return ShareCardContent(
      headerLabel: 'devotionals.devotional_of_the_day'.tr(),
      headerSubLabel: dateLabel,
      primaryText: devocional.versiculo,
      imageUrl: imageUrl ?? devocional.imageUrl,
      footerLeft: 'app.title'.tr(),
      footerRight: store.displayName,
      footerRightStore: store,
      textDirection: textDirection,
      accentColor: accentColor,
    );
  }
}
