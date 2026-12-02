@Tags(['unit', 'utils'])
library;

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/utils/share_card_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ShareCardLayout layoutFor(int primaryLength) {
    return ShareCardLayout(
      ShareCardContent(
        headerLabel: 'h',
        primaryText: List.filled(primaryLength, 'a').join(),
        footerLeft: 'f',
        footerRight: 'r',
      ),
    );
  }

  group('card size', () {
    test('output stays 1080 px wide whatever the logical width', () {
      expect(ShareCardLayout.cardWidth * ShareCardLayout.pixelRatio,
          ShareCardLayout.outputWidth);
    });
    test('card is a 4:5 portrait post', () {
      expect(ShareCardLayout.cardHeight / ShareCardLayout.cardWidth, 1.25);
    });
  });

  group('primary font size', () {
    test('56 below 120 characters', () {
      expect(layoutFor(119).primaryFontSize, 56);
    });
    test('46 from 120 up to 219 characters', () {
      expect(layoutFor(120).primaryFontSize, 46);
      expect(layoutFor(219).primaryFontSize, 46);
    });
    test('38 from 220 up to 329 characters', () {
      expect(layoutFor(220).primaryFontSize, 38);
      expect(layoutFor(329).primaryFontSize, 38);
    });
    test('32 from 330 characters', () {
      expect(layoutFor(330).primaryFontSize, 32);
    });
    test('empty primary text uses the largest size', () {
      expect(layoutFor(0).primaryFontSize, 56);
    });
  });
}
