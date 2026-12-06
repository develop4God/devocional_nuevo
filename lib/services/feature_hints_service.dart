import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/repositories/i_feature_hints_repository.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/i_feature_hints_service.dart';
import 'package:devocional_nuevo/services/i_feature_hints_store.dart';
import 'package:flutter/foundation.dart';

/// [IFeatureHintsService]: shows the release matching the installed version,
/// until dismissed or shown on [FeatureHintsConfig.maxLaunches] launches.
///
/// Only releases newer than the user's stored baseline are shown. The
/// baseline is persisted once: 0 when onboarding was already complete on the
/// first run (an existing user updating), else the installed versionCode (a
/// fresh install, which must not see "What's new" for what it installed).
class FeatureHintsService implements IFeatureHintsService {
  final IFeatureHintsRepository _repository;
  final IFeatureHintsStore _store;
  final Future<bool> Function() _isOnboardingComplete;
  final Future<int?> Function() _installedVersionCode;
  final FeatureHintsConfig _config;

  final ValueNotifier<FeatureHintSelection?> _selection = ValueNotifier(null);
  Future<void>? _loadFuture;
  Future<int?>? _baselineFuture;
  bool _launchRecorded = false;

  FeatureHintsService({
    required IFeatureHintsRepository repository,
    required IFeatureHintsStore store,
    required Future<bool> Function() isOnboardingComplete,
    required Future<int?> Function() installedVersionCode,
    required FeatureHintsConfig config,
  })  : _repository = repository,
        _store = store,
        _isOnboardingComplete = isOnboardingComplete,
        _installedVersionCode = installedVersionCode,
        _config = config;

  @override
  ValueListenable<FeatureHintSelection?> get selection => _selection;

  @override
  Future<void> prepareBaseline() => _baseline().then((_) {});

  /// The stored baseline, writing it on the first ever run; null (hidden)
  /// when it cannot be determined.
  Future<int?> _baseline() => _baselineFuture ??= _readOrWriteBaseline();

  Future<int?> _readOrWriteBaseline() async {
    try {
      final stored = await _store.readBaselineVersionCode();
      if (stored != null) return stored;
      final versionCode = await _installedVersionCode();
      if (versionCode == null) return null;
      final baseline = await _isOnboardingComplete() ? 0 : versionCode;
      await _store.writeBaselineVersionCode(baseline);
      debugPrint('FeatureHints: baseline versionCode set to $baseline');
      return baseline;
    } catch (e) {
      debugPrint('⚠️ FeatureHints: baseline unavailable: $e');
      return null;
    }
  }

  @override
  Future<void> load() => _loadFuture ??= _decide();

  Future<void> _decide() async {
    try {
      final baseline = await _baseline();
      if (baseline == null) return _hidden('baseline unavailable');
      final versionCode = await _installedVersionCode();
      if (versionCode == null) return _hidden('unreadable version code');
      if (versionCode <= baseline) {
        return _hidden('installed $versionCode <= baseline $baseline');
      }
      final release = await _repository.fetchRelease(versionCode);
      if (release == null) return _hidden('no release for code $versionCode');
      if (release.minVersionCode <= baseline) {
        return _hidden('release ${release.id} <= baseline $baseline');
      }
      final record = await _store.read(release.id);
      if (record.dismissed || record.launchCount >= _config.maxLaunches) {
        return _hidden(
          'release ${release.id} dismissed=${record.dismissed} '
          'launches=${record.launchCount}',
        );
      }
      final hints = await _repository.downloadHints(release);
      if (hints.isEmpty) return _hidden('no hint downloaded for ${release.id}');
      _selection.value =
          FeatureHintSelection(releaseId: release.id, hints: hints);
      debugPrint('FeatureHints: showing ${release.id} (${hints.length} hints)');
    } catch (e) {
      debugPrint('⚠️ FeatureHints: decision failed, hiding: $e');
    }
  }

  void _hidden(String reason) => debugPrint('FeatureHints: hidden, $reason');

  @override
  Future<void> recordLaunch() async {
    final current = _selection.value;
    if (current == null || _launchRecorded) return;
    _launchRecorded = true;
    await _store.recordLaunch(current.releaseId);
  }

  @override
  Future<void> dismiss() async {
    final current = _selection.value;
    if (current == null) return;
    _selection.value = null;
    await _store.dismiss(current.releaseId);
  }
}
