import 'package:flutter/material.dart';

/// The route of a TTS mini-player sheet, so that closing it never pops what
/// was opened over it.
mixin TtsMiniplayerRoute {
  bool _showing = false;
  ModalRoute<Object?>? _route;

  /// True from open until close. Prevents duplicate sheets and duplicate pops.
  bool get isShowing => _showing;

  /// False when another screen or dialog covers the player.
  bool get isOnTop => _route?.isCurrent ?? true;

  /// To call before the sheet is pushed.
  @protected
  void markShowing() {
    _showing = true;
    _route = null;
  }

  /// To call from the sheet's builder.
  @protected
  void captureRoute(BuildContext sheetContext) {
    _route = ModalRoute.of(sheetContext);
  }

  /// To call when the sheet is gone or on its way out.
  void resetModalState() {
    _showing = false;
  }

  /// Closes only the player's own sheet, after the frame.
  void close() {
    if (!_showing) return;
    resetModalState();
    // Not built yet when null: read once the frame has built it.
    final known = _route;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final route = known ?? _route;
      if (route == null || !route.isActive) return;
      if (route.isCurrent) {
        route.navigator?.pop();
      } else {
        route.navigator?.removeRoute(route);
      }
    });
  }
}
