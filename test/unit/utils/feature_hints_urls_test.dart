@Tags(['unit', 'utils'])
library;

import 'package:devocional_nuevo/debug/debug_flags.dart';
import 'package:devocional_nuevo/utils/constants/constants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    DebugFlags.debugBranchFeatureHints = 'main';
    DebugFlags.debugBranchDevotionals = 'main';
  });

  test('feature hints branch defaults to main', () {
    expect(DebugFlags.debugBranchFeatureHints, 'main');
    expect(
      Constants.getFeatureHintsIndexUrl(),
      contains('/refs/heads/main/images/feature_hints/'),
    );
  });

  test('index URL uses the feature hints debug branch', () {
    DebugFlags.debugBranchFeatureHints = 'feat/feature-hints-1.19.0';
    expect(
      Constants.getFeatureHintsIndexUrl(),
      'https://raw.githubusercontent.com/develop4God/Devocionales-assets/refs/heads/feat/feature-hints-1.19.0/images/feature_hints/devotional_releases/index.json',
    );
  });

  test('animation URL uses the feature hints debug branch', () {
    DebugFlags.debugBranchFeatureHints = 'feat/x';
    expect(
      Constants.getFeatureHintAnimationUrl('1.19.0', 'a.json'),
      'https://raw.githubusercontent.com/develop4God/Devocionales-assets/refs/heads/feat/x/images/feature_hints/devotional_releases/1.19.0/a.json',
    );
  });

  test('devotionals branch no longer drives feature hints URLs', () {
    DebugFlags.debugBranchDevotionals = 'other';
    expect(Constants.getFeatureHintsIndexUrl(), isNot(contains('other')));
  });
}
