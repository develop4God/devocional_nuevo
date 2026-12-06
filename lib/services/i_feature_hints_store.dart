/// Persisted state of one "What's new" release.
class FeatureHintRecord {
  final bool dismissed;

  /// Launches on which the card was actually rendered.
  final int launchCount;

  const FeatureHintRecord({required this.dismissed, required this.launchCount});

  /// Used when the state cannot be read: never shows the card.
  static const unavailable = FeatureHintRecord(dismissed: true, launchCount: 0);
}

/// Persists dismissed release ids and the shown-launch count per release.
abstract class IFeatureHintsStore {
  /// Never throws; returns [FeatureHintRecord.unavailable] on read failure.
  Future<FeatureHintRecord> read(String releaseId);

  /// Idempotent. Never throws.
  Future<void> dismiss(String releaseId);

  /// Increments the shown-launch count. Never throws.
  Future<void> recordLaunch(String releaseId);

  /// Forgets the dismissal and launch count of [releaseId], so it can be
  /// shown again (debug tools). Never throws.
  Future<void> clearRelease(String releaseId);

  /// versionCode at or below which no release is shown to this user (0 for
  /// users who had the app before the feature existed); null until written.
  /// Throws on read failure so the caller hides the card.
  Future<int?> readBaselineVersionCode();

  /// Persists the baseline. Callers write it once and never recompute it.
  Future<void> writeBaselineVersionCode(int versionCode);
}
