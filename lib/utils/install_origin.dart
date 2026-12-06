import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Slack between the OS install and update timestamps. A fresh install can
/// record them a few moments apart; only a later update is a real gap.
const Duration installOriginTolerance = Duration(minutes: 1);

/// True when the app was updated after it was first installed, i.e. the user
/// had an earlier version. False for a fresh install, and when the platform
/// reports no timestamps (unknown is treated as fresh: nothing is shown).
///
/// Android: first install / last update time. iOS (best effort): Documents
/// folder creation / modification date, which a backup restore can reset, so
/// a long-time iOS user may look fresh. Clearing app data on Android that
/// keeps the package installed does not change the result.
bool isExistingInstall(DateTime? installTime, DateTime? updateTime) {
  if (installTime == null || updateTime == null) return false;
  return updateTime.difference(installTime) > installOriginTolerance;
}

/// [isExistingInstall] for this app, from the platform package info.
Future<bool> readIsExistingInstall() async {
  final info = await PackageInfo.fromPlatform();
  final existing = isExistingInstall(info.installTime, info.updateTime);
  debugPrint(
    'FeatureHints: install=${info.installTime} update=${info.updateTime} '
    'existing=$existing',
  );
  return existing;
}
