// lib/widgets/devotional_share_flow.dart

import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/services/i_share_image_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/utils/devotional_share_card_mapper.dart';
import 'package:devocional_nuevo/utils/devotional_share_helper.dart';
import 'package:devocional_nuevo/utils/localized_date_formatter.dart';
import 'package:devocional_nuevo/widgets/share_options_sheet.dart';
import 'package:flutter/material.dart' show Theme;
import 'package:flutter/widgets.dart';

/// Single entry point for sharing a [Devocional] as text or as an image card.
/// Shared by every page that offers devotional sharing.
class DevotionalShareFlow {
  DevotionalShareFlow._();

  static Future<void> show(
    BuildContext context,
    Devocional devocional, {
    String? imageUrl,
    DateTime? today,
  }) {
    final shareService = getService<IShareImageService>();
    final text = DevotionalShareHelper.generarTextoParaCompartir(devocional);
    final imageCaption = DevotionalShareHelper.generarTextoParaCompartir(
      devocional,
      includeVerse: false,
    );
    final colors = Theme.of(context).colorScheme;
    return ShareOptionsSheet.show(
      context,
      title: 'devotionals.share_devotional'.tr(),
      onShareText: () => shareService.shareText(text),
      onShareImage: () => shareService.shareCard(
        context,
        DevotionalShareCardMapper.map(
          devocional,
          dateLabel: LocalizedDateFormatter.formatForContext(
            context,
            dateTime: today ?? DateTime.now(),
          ),
          imageUrl: imageUrl,
          textDirection: Directionality.of(context),
          accentColor: colors.primary,
          store: ShareStore.forPlatform(Theme.of(context).platform),
        ),
        caption: imageCaption,
        fallbackText: text,
      ),
    );
  }
}
