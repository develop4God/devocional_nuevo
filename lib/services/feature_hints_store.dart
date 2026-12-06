import 'package:devocional_nuevo/services/i_feature_hints_store.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [IFeatureHintsStore] backed by SharedPreferences.
class FeatureHintsStore implements IFeatureHintsStore {
  static const String dismissedIdsKey = 'feature_hints_dismissed_ids';
  static const String _launchCountPrefix = 'feature_hints_launches_';
  static const String baselineVersionCodeKey =
      'feature_hints_baseline_version_code';

  final Future<SharedPreferences> Function() _prefsFactory;

  FeatureHintsStore(
      {required Future<SharedPreferences> Function() prefsFactory})
      : _prefsFactory = prefsFactory;

  @override
  Future<FeatureHintRecord> read(String releaseId) async {
    try {
      final prefs = await _prefsFactory();
      return FeatureHintRecord(
        dismissed: (prefs.getStringList(dismissedIdsKey) ?? const [])
            .contains(releaseId),
        launchCount: prefs.getInt('$_launchCountPrefix$releaseId') ?? 0,
      );
    } catch (e) {
      debugPrint('⚠️ FeatureHints: store read failed: $e');
      return FeatureHintRecord.unavailable;
    }
  }

  @override
  Future<void> dismiss(String releaseId) async {
    try {
      final prefs = await _prefsFactory();
      final ids = prefs.getStringList(dismissedIdsKey) ?? const [];
      if (ids.contains(releaseId)) return;
      await prefs.setStringList(dismissedIdsKey, [...ids, releaseId]);
    } catch (e) {
      debugPrint('⚠️ FeatureHints: store dismiss failed: $e');
    }
  }

  @override
  Future<void> recordLaunch(String releaseId) async {
    try {
      final prefs = await _prefsFactory();
      final key = '$_launchCountPrefix$releaseId';
      await prefs.setInt(key, (prefs.getInt(key) ?? 0) + 1);
    } catch (e) {
      debugPrint('⚠️ FeatureHints: store recordLaunch failed: $e');
    }
  }

  @override
  Future<void> clearRelease(String releaseId) async {
    try {
      final prefs = await _prefsFactory();
      final ids = prefs.getStringList(dismissedIdsKey) ?? const [];
      if (ids.contains(releaseId)) {
        await prefs.setStringList(
          dismissedIdsKey,
          ids.where((id) => id != releaseId).toList(),
        );
      }
      await prefs.remove('$_launchCountPrefix$releaseId');
    } catch (e) {
      debugPrint('⚠️ FeatureHints: store clearRelease failed: $e');
    }
  }

  @override
  Future<int?> readBaselineVersionCode() async {
    final prefs = await _prefsFactory();
    return prefs.getInt(baselineVersionCodeKey);
  }

  @override
  Future<void> writeBaselineVersionCode(int versionCode) async {
    final prefs = await _prefsFactory();
    await prefs.setInt(baselineVersionCodeKey, versionCode);
  }
}
