import 'package:devocional_nuevo/models/feature_hint_models.dart';

/// Loads the remote "What's new" feature-hints index and its animations.
abstract class IFeatureHintsRepository {
  /// The release with the highest `minVersionCode` <= [installedVersionCode],
  /// or null when none matches or the index cannot be loaded. Never throws.
  Future<FeatureHintRelease?> fetchRelease(int installedVersionCode);

  /// Every release in the index; empty when it cannot be loaded. Never throws.
  Future<List<FeatureHintRelease>> fetchReleases();

  /// Downloads (or reads from the disk cache) every hint animation of
  /// [release]. Hints that fail to load or are not Lottie JSON are dropped.
  /// Never throws.
  Future<List<LoadedFeatureHint>> downloadHints(FeatureHintRelease release);
}
