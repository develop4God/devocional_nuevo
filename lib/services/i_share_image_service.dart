// lib/services/i_share_image_service.dart

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:flutter/widgets.dart';

/// Shares content either as plain text or as a rendered image card.
abstract class IShareImageService {
  /// Shares [text] only, with no image.
  Future<void> shareText(String text);

  /// Renders [content] to an image and shares it with [caption]. Falls back to
  /// a text-only share when rendering fails. Errors from the share itself
  /// propagate to the caller.
  Future<void> shareCard(
    BuildContext context,
    ShareCardContent content, {
    required String caption,
  });
}
