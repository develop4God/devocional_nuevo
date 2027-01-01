@Tags(['unit', 'widgets'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source-level regression tests for the TTS modal close-on-completion logic.
///
/// These tests assert directly against the production source files to catch
/// regressions if the fix is accidentally reverted.
///
/// ## Bug History
/// 1. Originally BOTH the modal builder AND
///    [BibleReaderPage._handleTtsStateChange] popped on TTS completion,
///    producing a double pop that dismissed BibleReaderPage itself.
/// 2. The first fix removed the page-side pop entirely, relying on the
///    modal builder to close itself. But the page listener is registered
///    first on the state ValueNotifier, so its resetModalState() cleared
///    _shouldAutoCloseOnCompletion BEFORE the builder's listener ran,
///    defusing the builder's auto-close — the miniplayer never closed.
///
/// ## Current contract (mirrors devocionales_page)
/// - `_handleTtsStateChange` calls the presenter's `close()`, which resets the
///   showing flag (a single closer) and then, in a post-frame callback, takes
///   away the player's own route, never whatever is on top of it.
void main() {
  late String pageSource;
  late String presenterSource;
  late String routeSource;

  setUpAll(() async {
    pageSource = await File('lib/pages/bible_reader_page.dart').readAsString();
    presenterSource = await File(
      'lib/widgets/bible/bible_reader_tts_miniplayer_presenter.dart',
    ).readAsString();
    routeSource = await File(
      'lib/widgets/tts_miniplayer_route.dart',
    ).readAsString();
  });

  group('BibleReader TTS modal close-on-completion', () {
    late String methodSection;

    setUpAll(() {
      final methodStart = pageSource.indexOf('void _handleTtsStateChange()');
      expect(
        methodStart,
        greaterThan(0),
        reason: '_handleTtsStateChange must exist in bible_reader_page.dart',
      );
      // Inspect enough source after the method declaration to cover the
      // full body (~2 500 characters is well beyond the method length).
      methodSection = pageSource.substring(methodStart, methodStart + 2500);
    });

    test('_handleTtsStateChange closes through the presenter', () {
      expect(
        methodSection.contains('_ttsMiniplayerPresenter.close()'),
        isTrue,
        reason: 'The page is the single closer on completion.',
      );
    });

    test('close() resets the flag and removes only its own route', () {
      final close = routeSource.substring(routeSource.indexOf('void close()'));

      expect(close.contains('resetModalState()'), isTrue);
      expect(close.contains('addPostFrameCallback'), isTrue);
      // A pop only while the player is on top, else its route is removed.
      expect(close.contains('route.isCurrent'), isTrue);
      expect(close.contains('removeRoute(route)'), isTrue);
    });

    test(
        'Presenter showMiniplayerModal uses the modal context (ctx) — not the '
        'page context — to close the bottom sheet', () {
      final methodStart = presenterSource.indexOf('void showMiniplayerModal(');
      expect(
        methodStart,
        greaterThan(0),
        reason: 'showMiniplayerModal must exist in '
            'bible_reader_tts_miniplayer_presenter.dart',
      );

      final methodSection = presenterSource.substring(methodStart);

      // The builder's context variable is `ctx`; closing must use it.
      expect(
        methodSection.contains('Navigator.of(ctx).pop()'),
        isTrue,
        reason: 'showMiniplayerModal must close via Navigator.of(ctx).pop() '
            'using the modal builder context (ctx), not the page context, '
            'to dismiss only the bottom sheet.',
      );
    });

    test(
      'isShowing flag is reset via whenComplete callback after modal closes',
      () {
        expect(
          presenterSource.contains('whenComplete(resetModalState)'),
          isTrue,
          reason: 'A dismissed sheet must let the next playback open one.',
        );
      },
    );
  });
}
