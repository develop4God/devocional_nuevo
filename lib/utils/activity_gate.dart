import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// On Android, completes once an activity is attached to this engine.
///
/// The media service also starts the app's engine with no activity, for
/// instance when a push wakes the process. Startup must not run then.
Future<void> waitForActivity() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final binding = WidgetsBinding.instance;
  if (_hasActivity(binding.lifecycleState)) return;
  final observer = _ActivityObserver();
  binding.addObserver(observer);
  await observer.attached.future;
  binding.removeObserver(observer);
}

/// Only an activity sends a lifecycle state other than detached.
bool _hasActivity(AppLifecycleState? state) =>
    state != null && state != AppLifecycleState.detached;

class _ActivityObserver with WidgetsBindingObserver {
  final attached = Completer<void>();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_hasActivity(state) && !attached.isCompleted) attached.complete();
  }
}
