@Tags(['critical', 'unit', 'services'])
library;

import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/repositories/i_feature_hints_repository.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/feature_hints_service.dart';
import 'package:devocional_nuevo/services/i_feature_hints_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockFeatureHintsRepository extends Mock
    implements IFeatureHintsRepository {}

/// In-memory store shared across "sessions" (service instances).
class FakeFeatureHintsStore implements IFeatureHintsStore {
  final Set<String> dismissed = {};
  final Map<String, int> launches = {};
  int? baseline;
  int baselineWrites = 0;
  bool failBaselineRead = false;

  @override
  Future<int?> readBaselineVersionCode() async {
    if (failBaselineRead) throw StateError('prefs unavailable');
    return baseline;
  }

  @override
  Future<void> writeBaselineVersionCode(int versionCode) async {
    baselineWrites++;
    baseline = versionCode;
  }

  @override
  Future<FeatureHintRecord> read(String releaseId) async => FeatureHintRecord(
        dismissed: dismissed.contains(releaseId),
        launchCount: launches[releaseId] ?? 0,
      );

  @override
  Future<void> dismiss(String releaseId) async => dismissed.add(releaseId);

  @override
  Future<void> recordLaunch(String releaseId) async =>
      launches[releaseId] = (launches[releaseId] ?? 0) + 1;

  @override
  Future<void> clearRelease(String releaseId) async {
    dismissed.remove(releaseId);
    launches.remove(releaseId);
  }
}

const _release = FeatureHintRelease(
  id: '1.19.0',
  minVersionCode: 167,
  hints: [
    FeatureHint(lottie: 'a.json'),
    FeatureHint(lottie: 'b.json'),
  ],
);

const _loaded = [
  LoadedFeatureHint(source: '{"layers":[]}', captions: {'en': 'a'}),
  LoadedFeatureHint(source: '{"layers":[]}', captions: {'en': 'b'}),
];

void main() {
  setUpAll(() => registerFallbackValue(_release));

  late MockFeatureHintsRepository repository;
  late bool existingInstall;
  late FakeFeatureHintsStore store;
  int? installed;

  FeatureHintsService newSession({
    FeatureHintsConfig config = const FeatureHintsConfig(),
  }) =>
      FeatureHintsService(
        repository: repository,
        store: store,
        isExistingInstall: () async => existingInstall,
        installedVersionCode: () async => installed,
        config: config,
      );

  setUp(() {
    repository = MockFeatureHintsRepository();
    existingInstall = true;
    store = FakeFeatureHintsStore();
    installed = 167;
    when(() => repository.fetchRelease(any()))
        .thenAnswer((_) async => _release);
    when(() => repository.downloadHints(any()))
        .thenAnswer((_) async => _loaded);
  });

  /// Runs one app session: load, and record a launch when the card shows.
  Future<FeatureHintSelection?> runSession({
    FeatureHintsConfig config = const FeatureHintsConfig(),
  }) async {
    final service = newSession(config: config);
    await service.load();
    final shown = service.selection.value;
    if (shown != null) await service.recordLaunch();
    return shown;
  }

  test('existing user on a matching version sees the release', () async {
    final service = newSession();
    await service.load();

    final selection = service.selection.value;
    expect(selection, isNotNull);
    expect(selection!.releaseId, '1.19.0');
    expect(selection.hints, _loaded);
    verify(() => repository.fetchRelease(167)).called(1);
  });

  test('existing user (updated install at first run) + release 167 => shown',
      () async {
    final service = newSession();
    await service.load();

    expect(service.selection.value?.releaseId, '1.19.0');
    expect(store.baseline, 0);
  });

  test('fresh install at 167 => hidden for 167', () async {
    existingInstall = false;

    final service = newSession();
    await service.load();

    expect(service.selection.value, isNull);
    expect(store.baseline, 167);
    verifyNever(() => repository.downloadHints(any()));
  });

  test('fresh install at 167 => shown for a later release 168', () async {
    existingInstall = false;
    await newSession().prepareBaseline();

    installed = 168;
    when(() => repository.fetchRelease(any())).thenAnswer(
      (_) async => const FeatureHintRelease(
        id: '1.20.0',
        minVersionCode: 168,
        hints: [FeatureHint(lottie: 'a.json')],
      ),
    );
    final service = newSession();
    await service.load();

    expect(service.selection.value?.releaseId, '1.20.0');
  });

  test('baseline is written once and never recomputed', () async {
    existingInstall = false;
    await newSession().prepareBaseline();

    // The signal flips, then the page loads in a later run.
    existingInstall = true;
    final service = newSession();
    await service.prepareBaseline();
    await service.load();

    expect(store.baseline, 167);
    expect(store.baselineWrites, 1);
    expect(service.selection.value, isNull);
  });

  test('prepareBaseline at startup is reused by load in the same run',
      () async {
    existingInstall = false;
    final service = newSession();
    await service.prepareBaseline();
    existingInstall = true; // later signal change must not matter
    await service.load();

    expect(store.baseline, 167);
    expect(service.selection.value, isNull);
  });

  test('baseline read failure => hidden, nothing written', () async {
    store.failBaselineRead = true;

    final service = newSession();
    await service.load();

    expect(service.selection.value, isNull);
    expect(store.baselineWrites, 0);
    verifyNever(() => repository.fetchRelease(any()));
  });

  test('install-origin check failure => hidden, nothing written', () async {
    final service = FeatureHintsService(
      repository: repository,
      store: store,
      isExistingInstall: () async => throw StateError('prefs'),
      installedVersionCode: () async => installed,
      config: const FeatureHintsConfig(),
    );
    await service.load();

    expect(service.selection.value, isNull);
    expect(store.baselineWrites, 0);
  });

  test('version code null => hidden, no baseline written', () async {
    installed = null;

    final service = newSession();
    await service.load();

    expect(service.selection.value, isNull);
    expect(store.baselineWrites, 0);
  });

  test('no matching release => hidden', () async {
    when(() => repository.fetchRelease(any())).thenAnswer((_) async => null);

    final service = newSession();
    await service.load();

    expect(service.selection.value, isNull);
  });

  test('dismissed => hidden', () async {
    store.dismissed.add('1.19.0');

    final service = newSession();
    await service.load();

    expect(service.selection.value, isNull);
    verifyNever(() => repository.downloadHints(any()));
  });

  test('launch 1 shown, 2 hidden (default maxLaunches = 1)', () async {
    expect(const FeatureHintsConfig().maxLaunches, 1);
    expect(await runSession(), isNotNull);
    expect(await runSession(), isNull);
    expect(store.launches['1.19.0'], 1);
  });

  test('a different maxLaunches from config is honored', () async {
    const config = FeatureHintsConfig(maxLaunches: 3);
    expect(await runSession(config: config), isNotNull);
    expect(await runSession(config: config), isNotNull);
    expect(await runSession(config: config), isNotNull);
    expect(await runSession(config: config), isNull);
  });

  test('failed hint download does not count a launch', () async {
    when(() => repository.downloadHints(any())).thenAnswer((_) async => []);

    expect(await runSession(), isNull);
    expect(await runSession(), isNull);

    expect(store.launches, isEmpty);
    when(() => repository.downloadHints(any()))
        .thenAnswer((_) async => _loaded);
    expect(await runSession(), isNotNull);
  });

  test('repository throwing => hidden, never crashes', () async {
    when(() => repository.fetchRelease(any())).thenThrow(Exception('boom'));

    final service = newSession();
    await expectLater(service.load(), completes);
    expect(service.selection.value, isNull);
  });

  test('recordLaunch without a selection does nothing', () async {
    when(() => repository.fetchRelease(any())).thenAnswer((_) async => null);
    final service = newSession();
    await service.load();

    await service.recordLaunch();

    expect(store.launches, isEmpty);
  });

  test('a launch counts once per session and the card stays visible', () async {
    final service = newSession();
    await service.load();

    await service.recordLaunch();
    await service.recordLaunch();
    await service.load();

    expect(store.launches['1.19.0'], 1);
    expect(service.selection.value, isNotNull);
  });

  test('load is decided once per session', () async {
    final service = newSession();
    await Future.wait([service.load(), service.load()]);
    await service.load();

    verify(() => repository.fetchRelease(any())).called(1);
  });

  test('dismiss hides the card and persists', () async {
    final service = newSession();
    await service.load();

    await service.dismiss();

    expect(service.selection.value, isNull);
    expect(store.dismissed, {'1.19.0'});
    expect(await runSession(), isNull);
  });

  test('dismiss without a selection does nothing', () async {
    final service = newSession();
    await service.dismiss();
    expect(store.dismissed, isEmpty);
  });
}
