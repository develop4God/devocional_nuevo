@Tags(['unit', 'models'])
library;

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ShareStore.forPlatform', () {
    test('Android shares Google Play', () {
      expect(
        ShareStore.forPlatform(TargetPlatform.android),
        ShareStore.googlePlay,
      );
    });

    test('iOS and macOS share the App Store', () {
      expect(ShareStore.forPlatform(TargetPlatform.iOS), ShareStore.appStore);
      expect(ShareStore.forPlatform(TargetPlatform.macOS), ShareStore.appStore);
    });

    test('other platforms default to Google Play', () {
      for (final platform in [
        TargetPlatform.fuchsia,
        TargetPlatform.linux,
        TargetPlatform.windows,
      ]) {
        expect(ShareStore.forPlatform(platform), ShareStore.googlePlay);
      }
    });
  });

  test('every store has a non-empty display name', () {
    for (final store in ShareStore.values) {
      expect(store.displayName, isNotEmpty);
    }
    expect(ShareStore.googlePlay.displayName, 'Google Play');
    expect(ShareStore.appStore.displayName, 'App Store');
  });
}
