// lib/services/share_image_renderer.dart

import 'dart:typed_data';

import 'package:devocional_nuevo/services/i_share_image_renderer.dart';
import 'package:devocional_nuevo/utils/share_card_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:screenshot/screenshot.dart';

/// [IShareImageRenderer] backed by [ScreenshotController.captureFromWidget].
class ShareImageRenderer implements IShareImageRenderer {
  final ScreenshotController _controller = ScreenshotController();

  @override
  Future<Uint8List?> render(Widget card, BuildContext context) {
    // The card has a fixed logical size; pixelRatio scales it up to the
    // output width.
    return _controller.captureFromWidget(
      card,
      context: context,
      pixelRatio: ShareCardLayout.pixelRatio,
      delay: const Duration(milliseconds: 100),
      targetSize: const Size(
        ShareCardLayout.cardWidth,
        ShareCardLayout.cardHeight,
      ),
    );
  }
}
