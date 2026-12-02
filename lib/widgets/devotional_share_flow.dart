// lib/widgets/devotional_share_flow.dart

import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/services/i_share_image_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/utils/devotional_share_card_mapper.dart';
import 'package:devocional_nuevo/utils/devotional_share_helper.dart';
import 'package:devocional_nuevo/utils/localized_date_formatter.dart';
import 'package:devocional_nuevo/widgets/share_options_sheet.dart';
import 'package:flutter/widgets.dart';

/// Single entry point for sharing a [Devocional] as text or as an image card.
/// Shared by every page that offers devotional sharing.
class DevotionalShareFlow {
  DevotionalShareFlow._();

  static Future<void> show(
    BuildContext context,
    Devocional devocional, {
    String? imageUrl,
  }) {
    final shareService = getService<IShareImageService>();
    final caption = DevotionalShareHelper.generarTextoParaCompartir(devocional);
    return ShareOptionsSheet.show(
      context,
      onShareText: () => shareService.shareText(caption),
      onShareImage: () => shareService.shareCard(
        context,
        DevotionalShareCardMapper.map(
          devocional,
          dateLabel: LocalizedDateFormatter.formatForContext(
            context,
            dateTime: devocional.date,
          ),
          imageUrl: imageUrl,
          textDirection: Directionality.of(context),
        ),
        caption: caption,
      ),
    );
  }
}
