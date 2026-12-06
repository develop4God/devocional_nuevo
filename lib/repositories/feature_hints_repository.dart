import 'dart:async';
import 'dart:convert';

import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/repositories/i_feature_hints_repository.dart';
import 'package:devocional_nuevo/utils/constants/constants.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// [IFeatureHintsRepository] backed by the Devocionales-assets repo.
///
/// Same shape as DevotionalImageRepository: injected http client and cache
/// manager, a network timeout, and the index cached in SharedPreferences so
/// it is fetched at most once per session (and still usable offline).
class FeatureHintsRepository implements IFeatureHintsRepository {
  final http.Client httpClient;
  final BaseCacheManager cacheManager;
  final Duration networkTimeout;

  static const String _indexCacheKey = 'feature_hints_index_cache';

  /// Instance (not static) state: registered as a lazy singleton, so this is
  /// per app session without leaking between tests.
  bool _indexFetchedThisSession = false;

  final Future<SharedPreferences> Function() _prefsFactory;

  FeatureHintsRepository({
    required this.httpClient,
    required this.cacheManager,
    this.networkTimeout = const Duration(seconds: 10),
    Future<SharedPreferences> Function()? prefsFactory,
  }) : _prefsFactory = prefsFactory ?? SharedPreferences.getInstance;

  @override
  Future<FeatureHintRelease?> fetchRelease(int installedVersionCode) async {
    final releases = await fetchReleases();
    return selectFeatureHintRelease(releases, installedVersionCode);
  }

  @override
  Future<List<FeatureHintRelease>> fetchReleases() async {
    try {
      return await _fetchReleases();
    } catch (e) {
      debugPrint('⚠️ FeatureHints: index unavailable: $e');
      return const [];
    }
  }

  Future<List<FeatureHintRelease>> _fetchReleases() async {
    final prefs = await _prefsFactory();
    final cached = prefs.getString(_indexCacheKey);
    if (_indexFetchedThisSession && cached != null) {
      return parseFeatureHintIndex(cached);
    }

    try {
      final response = await httpClient
          .get(Uri.parse(Constants.getFeatureHintsIndexUrl()))
          .timeout(networkTimeout);
      if (response.statusCode != 200) {
        throw Exception('Server error: ${response.statusCode}');
      }
      // Decoded explicitly: captions are non-Latin and the server's charset
      // header must not decide how they are read.
      final body = utf8.decode(response.bodyBytes);
      final releases = parseFeatureHintIndex(body);
      await prefs.setString(_indexCacheKey, body);
      _indexFetchedThisSession = true;
      return releases;
    } catch (e) {
      if (cached == null) rethrow;
      debugPrint('⚠️ FeatureHints: using cached index after: $e');
      return parseFeatureHintIndex(cached);
    }
  }

  @override
  Future<List<LoadedFeatureHint>> downloadHints(
    FeatureHintRelease release,
  ) async {
    final loaded = <LoadedFeatureHint>[];
    for (final hint in release.hints) {
      final url = Constants.getFeatureHintAnimationUrl(release.id, hint.lottie);
      final source = await _load(url);
      if (source != null) {
        loaded.add(
          LoadedFeatureHint(captions: hint.captions, source: source),
        );
      }
    }
    return loaded;
  }

  /// Animation JSON from the disk cache, else downloaded (bounded by
  /// [networkTimeout]); null when unavailable or not a Lottie animation.
  Future<String?> _load(String url) async {
    try {
      final info = await cacheManager.getFileFromCache(url) ??
          await cacheManager.downloadFile(url).timeout(networkTimeout);
      if (!await info.file.exists()) return null;
      final source = await info.file.readAsString();
      if (_isLottie(source)) return source;
      debugPrint('⚠️ FeatureHints: not a Lottie animation, evicting $url');
      await cacheManager.removeFile(url);
    } catch (e) {
      debugPrint('⚠️ FeatureHints: failed to load $url: $e');
    }
    return null;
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
