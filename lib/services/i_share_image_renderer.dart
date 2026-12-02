// lib/services/i_share_image_renderer.dart

import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Renders a widget off-screen into PNG bytes.
abstract class IShareImageRenderer {
  /// Returns PNG bytes, or null when the widget could not be captured.
  Future<Uint8List?> render(Widget card, BuildContext context);
}
