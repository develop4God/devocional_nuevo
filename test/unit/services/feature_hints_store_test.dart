@Tags(['critical', 'unit', 'services'])
library;

import 'package:devocional_nuevo/services/feature_hints_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late FeatureHintsStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = FeatureHintsStore(prefsFactory: SharedPreferences.getInstance);
  });

  test('unknown release reads as not dismissed with zero launches', () async {
    final record = await store.read('1.19.0');
    expect(record.dismissed, isFalse);
    expect(record.launchCount, 0);
  });

  test('dismiss persists across store instances', () async {
    await store.dismiss('1.19.0');

    final reopened =
        FeatureHintsStore(prefsFactory: SharedPreferences.getInstance);
    expect((await reopened.read('1.19.0')).dismissed, isTrue);
    expect((await reopened.read('1.20.0')).dismissed, isFalse);
  });

  test('dismissing twice is idempotent', () async {
    await store.dismiss('1.19.0');
    await store.dismiss('1.19.0');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('feature_hints_dismissed_ids'), ['1.19.0']);
    expect((await store.read('1.19.0')).dismissed, isTrue);
  });

  test('recordLaunch increments the count per release', () async {
    await store.recordLaunch('1.19.0');
    await store.recordLaunch('1.19.0');
    await store.recordLaunch('1.20.0');

    expect((await store.read('1.19.0')).launchCount, 2);
    expect((await store.read('1.20.0')).launchCount, 1);
  });

  test('prefs read failure => safe default that is never shown', () async {
    final broken = FeatureHintsStore(
      prefsFactory: () async => throw StateError('prefs unavailable'),
    );

    final record = await broken.read('1.19.0');

    expect(record.dismissed, isTrue);
  });

  test('prefs write failure never throws', () async {
    final broken = FeatureHintsStore(
      prefsFactory: () async => throw StateError('prefs unavailable'),
    );

    await expectLater(broken.dismiss('1.19.0'), completes);
    await expectLater(broken.recordLaunch('1.19.0'), completes);
  });

  test('baseline is absent until written, then persists', () async {
    expect(await store.readBaselineVersionCode(), isNull);

    await store.writeBaselineVersionCode(0);

    final reopened =
        FeatureHintsStore(prefsFactory: SharedPreferences.getInstance);
    expect(await reopened.readBaselineVersionCode(), 0);
  });

  test('baseline read failure throws so the caller can hide the card',
      () async {
    final broken = FeatureHintsStore(
      prefsFactory: () async => throw StateError('prefs unavailable'),
    );

    await expectLater(broken.readBaselineVersionCode(), throwsStateError);
  });

  test('clearRelease removes dismissal and launches of that release only',
      () async {
    await store.dismiss('1.19.0');
    await store.recordLaunch('1.19.0');
    await store.dismiss('1.20.0');
    await store.recordLaunch('1.20.0');

    await store.clearRelease('1.19.0');

    final cleared = await store.read('1.19.0');
    expect(cleared.dismissed, isFalse);
    expect(cleared.launchCount, 0);
    final other = await store.read('1.20.0');
    expect(other.dismissed, isTrue);
    expect(other.launchCount, 1);
  });

  test('clearRelease on an unknown release is a no-op', () async {
    await expectLater(store.clearRelease('nope'), completes);
    expect((await store.read('nope')).dismissed, isFalse);
  });

  test('clearRelease never throws on prefs failure', () async {
    final broken = FeatureHintsStore(
      prefsFactory: () async => throw StateError('prefs unavailable'),
    );
    await expectLater(broken.clearRelease('1.19.0'), completes);
  });
}
