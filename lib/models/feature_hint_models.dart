import 'dart:convert';

/// One hint of a release, as listed in the remote feature-hints index.
class FeatureHint {
  /// Animation file name, relative to the release folder.
  final String lottie;

  /// Caption per language code (e.g. `en`, `es`); may be empty.
  final Map<String, String> captions;

  const FeatureHint({required this.lottie, this.captions = const {}});
}

/// A "What's new" release from the remote feature-hints index.
class FeatureHintRelease {
  final String id;

  /// Lowest installed versionCode this release applies to.
  final int minVersionCode;
  final List<FeatureHint> hints;

  const FeatureHintRelease({
    required this.id,
    required this.minVersionCode,
    required this.hints,
  });
}

/// A hint whose animation was downloaded and is ready to render.
class LoadedFeatureHint {
  /// Caption per language code; may be empty.
  final Map<String, String> captions;

  /// Lottie animation JSON.
  final String source;

  const LoadedFeatureHint({required this.source, this.captions = const {}});
}

/// The release the user should see now, with its ready-to-render hints.
class FeatureHintSelection {
  final String releaseId;
  final List<LoadedFeatureHint> hints;

  const FeatureHintSelection({required this.releaseId, required this.hints});
}

/// The release with the highest `minVersionCode` <= [installedVersionCode],
/// or null when none applies. Pure, so the app and debug tools share it.
FeatureHintRelease? selectFeatureHintRelease(
  Iterable<FeatureHintRelease> releases,
  int installedVersionCode,
) {
  FeatureHintRelease? best;
  for (final release in releases) {
    if (release.minVersionCode <= installedVersionCode &&
        (best == null || release.minVersionCode > best.minVersionCode)) {
      best = release;
    }
  }
  return best;
}

/// Caption for [languageCode], falling back to English; null when neither
/// exists (the card then shows no caption).
String? resolveFeatureHintCaption(
  Map<String, String>? captions,
  String languageCode,
) =>
    captions?[languageCode] ?? captions?['en'];

/// Parses the feature-hints index JSON. Throws [FormatException] when the
/// index is malformed. A missing or invalid `caption` map leaves the hint
/// valid, with no captions.
List<FeatureHintRelease> parseFeatureHintIndex(String json) {
  try {
    final root = jsonDecode(json) as Map<String, dynamic>;
    return [
      for (final r in root['releases'] as List)
        FeatureHintRelease(
          id: (r as Map)['id'] as String,
          minVersionCode: (r['minVersionCode'] as num).toInt(),
          hints: [
            for (final h in r['hints'] as List)
              FeatureHint(
                lottie: (h as Map)['lottie'] as String,
                captions: _parseCaptions(h['caption']),
              ),
          ],
        ),
    ];
  } on FormatException {
    rethrow;
  } catch (e) {
    throw FormatException('Invalid feature hints index: $e');
  }
}

Map<String, String> _parseCaptions(Object? raw) {
  if (raw is! Map) return const {};
  final captions = <String, String>{};
  raw.forEach((key, value) {
    if (key is String && value is String) captions[key] = value;
  });
  return captions;
}
