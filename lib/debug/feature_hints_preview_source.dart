import 'dart:async';
import 'dart:convert';

import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/utils/constants/constants.dart';
import 'package:http/http.dart' as http;

/// Readable failure of a feature-hints preview fetch.
class FeatureHintsPreviewException implements Exception {
  final String message;

  const FeatureHintsPreviewException(this.message);

  @override
  String toString() => message;
}

/// Debug-only access to the remote feature hints of the branch in
/// `DebugFlags.debugBranchFeatureHints`.
///
/// Unlike the app repository it has no cache (every call hits the branch, so
/// switching branches is immediate), never touches the app's index cache or
/// the hints store, and reports why a fetch failed.
abstract class IFeatureHintsPreviewSource {
  /// Every release of the index. Throws [FeatureHintsPreviewException].
  Future<List<FeatureHintRelease>> fetchReleases();

  /// Lottie JSON of [lottie] in release [releaseId].
  /// Throws [FeatureHintsPreviewException].
  Future<String> fetchAnimation(String releaseId, String lottie);
}

/// [IFeatureHintsPreviewSource] reading raw files from Devocionales-assets.
class FeatureHintsPreviewSource implements IFeatureHintsPreviewSource {
  final http.Client httpClient;
  final Duration networkTimeout;

  FeatureHintsPreviewSource({
    required this.httpClient,
    this.networkTimeout = const Duration(seconds: 10),
  });

  @override
  Future<List<FeatureHintRelease>> fetchReleases() async {
    final body = await _get(Constants.getFeatureHintsIndexUrl(), 'index.json');
    try {
      return parseFeatureHintIndex(body);
    } on FormatException catch (e) {
      throw FeatureHintsPreviewException('Malformed index: ${e.message}');
    }
  }

  @override
  Future<String> fetchAnimation(String releaseId, String lottie) async {
    final body = await _get(
      Constants.getFeatureHintAnimationUrl(releaseId, lottie),
      lottie,
    );
    if (!_isLottie(body)) {
      throw FeatureHintsPreviewException('Not a Lottie animation: $lottie');
    }
    return body;
  }

  Future<String> _get(String url, String name) async {
    final http.Response response;
    try {
      response = await httpClient.get(Uri.parse(url)).timeout(networkTimeout);
    } catch (e) {
      throw FeatureHintsPreviewException('Network error loading $name: $e');
    }
    if (response.statusCode == 404) {
      throw FeatureHintsPreviewException('Not found (404): $name');
    }
    if (response.statusCode != 200) {
      throw FeatureHintsPreviewException(
        'HTTP ${response.statusCode} loading $name',
      );
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  static bool _isLottie(String source) {
    try {
      final json = jsonDecode(source);
      return json is Map && json['layers'] is List;
    } catch (_) {
      return false;
    }
  }
}
