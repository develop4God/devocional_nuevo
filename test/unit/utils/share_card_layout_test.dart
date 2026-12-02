@Tags(['unit', 'utils'])
library;

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/utils/share_card_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const excerpt = 'Excerpt text that is reasonably long.';

  ShareCardLayout layoutFor(int primaryLength, {String secondary = excerpt}) {
    return ShareCardLayout(
      ShareCardContent(
        headerLabel: 'h',
        primaryText: List.filled(primaryLength, 'a').join(),
        secondaryLabel: 'l',
        secondaryText: secondary,
        footerLeft: 'f',
        footerRight: 'r',
      ),
    );
  }

  group('primary font size', () {
    test('54 below 200 characters', () {
      expect(layoutFor(199).primaryFontSize, 54);
    });
    test('44 from 200 up to 329 characters', () {
      expect(layoutFor(200).primaryFontSize, 44);
      expect(layoutFor(329).primaryFontSize, 44);
    });
    test('36 from 330 characters', () {
      expect(layoutFor(330).primaryFontSize, 36);
    });
    test('empty primary text uses the largest size', () {
      expect(layoutFor(0).primaryFontSize, 54);
    });
  });

  group('secondary visibility', () {
    test('shown with at least 4 lines at the boundaries', () {
      for (final length in [199, 200, 329, 330]) {
        final layout = layoutFor(length);
        expect(layout.showSecondary, isTrue, reason: 'length $length');
        expect(layout.secondaryMaxLines, greaterThanOrEqualTo(4));
      }
    });
    test('540 chars uses 36 and hides the excerpt', () {
      final layout = layoutFor(540);
      expect(layout.primaryFontSize, 36);
      expect(layout.showSecondary, isFalse);
    });
    test('blank excerpt is hidden', () {
      expect(layoutFor(50, secondary: '   ').showSecondary, isFalse);
    });
    test('missing secondary label or text is hidden', () {
      const c = ShareCardContent(
        headerLabel: 'h',
        primaryText: 'p',
        secondaryText: 'text',
        footerLeft: 'f',
        footerRight: 'r',
      );
      expect(const ShareCardLayout(c).showSecondary, isFalse);
    });
  });

  group('primaryMaxLines and wide scripts', () {
    test('long primary text is capped so it cannot push past the card', () {
      final layout = ShareCardLayout(
        ShareCardContent(
          headerLabel: 'h',
          primaryText: 'word ' * 600,
          footerLeft: 'l',
          footerRight: 'r',
        ),
      );

      expect(layout.primaryMaxLines, greaterThan(0));
      final usedHeight = layout.primaryMaxLines *
          layout.primaryFontSize *
          ShareCardLayout.primaryLineHeight;
      expect(usedHeight, lessThanOrEqualTo(ShareCardLayout.cardHeight));
    });

    test('CJK text wraps with fewer chars per line than Latin', () {
      ShareCardContent make(String text) => ShareCardContent(
            headerLabel: 'h',
            primaryText: text,
            secondaryLabel: 'r',
            secondaryText: 'body ' * 100,
            footerLeft: 'l',
            footerRight: 'r',
          );
      final latin = ShareCardLayout(make('a' * 150));
      final cjk = ShareCardLayout(make('字' * 150));

      expect(cjk.secondaryMaxLines, lessThan(latin.secondaryMaxLines));
    });

    test('short primary text gets at least one line', () {
      final layout = ShareCardLayout(
        const ShareCardContent(
          headerLabel: 'h',
          primaryText: 'Short',
          footerLeft: 'l',
          footerRight: 'r',
        ),
      );

      expect(layout.primaryMaxLines, greaterThanOrEqualTo(1));
    });
  });
}
