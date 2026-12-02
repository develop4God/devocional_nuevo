@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/utils/share_card_layout.dart';
import 'package:devocional_nuevo/widgets/share_image_card.dart';
import 'package:devocional_nuevo/widgets/store_mark.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 1x1 transparent PNG, enough for a decodable in-memory logo.
final Uint8List kTransparentImage = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

void main() {
  Future<void> pumpCard(
    WidgetTester tester,
    ShareCardContent content, {
    ImageProvider? image,
    ImageProvider? logo,
  }) async {
    tester.view.physicalSize = const Size(
      ShareCardLayout.cardWidth,
      ShareCardLayout.cardHeight,
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: ShareImageCard(content: content, image: image, logo: logo),
        ),
      ),
    );
  }

  ShareCardContent content(
    String verse, {
    Color accent = ShareCardContent.defaultAccentColor,
    TextDirection direction = TextDirection.ltr,
  }) =>
      ShareCardContent(
        headerLabel: 'Header',
        primaryText: verse,
        footerLeft: 'Left',
        footerRight: 'Right',
        accentColor: accent,
        textDirection: direction,
      );

  testWidgets('shows verse, header and footers with a null image', (
    tester,
  ) async {
    await pumpCard(tester, content('John 3:16'));

    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.text('Header'), findsOneWidget);
    expect(find.text('Left'), findsOneWidget);
    expect(find.text('Right'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('card is always the fixed 4:5 size, short or very long verse', (
    tester,
  ) async {
    await pumpCard(tester, content('v'));
    final short = tester.getSize(find.byType(ShareImageCard));
    await pumpCard(tester, content('A long verse. ' * 150));
    final long = tester.getSize(find.byType(ShareImageCard));

    const expected =
        Size(ShareCardLayout.cardWidth, ShareCardLayout.cardHeight);
    expect(short, expected);
    expect(long, expected);
    expect(tester.takeException(), isNull);
  });

  testWidgets('very long CJK verse does not overflow', (tester) async {
    await pumpCard(tester, content('神爱世人' * 200));

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(ShareImageCard)).height,
      ShareCardLayout.cardHeight,
    );
  });

  testWidgets('rtl card builds without errors', (tester) async {
    await pumpCard(
      tester,
      content('آية طويلة ' * 30, direction: TextDirection.rtl),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('verse is never truncated with an ellipsis', (tester) async {
    await pumpCard(tester, content('Verse ' * 60));

    final verse = tester.widget<Text>(find.textContaining('Verse'));
    expect(verse.overflow, isNot(TextOverflow.ellipsis));
    expect(verse.maxLines, isNull);
  });

  testWidgets('fallback gradient follows the accent color', (tester) async {
    List<Color> gradientColors() => tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((box) => box.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.gradient)
        .whereType<LinearGradient>()
        .expand((g) => g.colors)
        .toList();

    await pumpCard(tester, content('v', accent: const Color(0xFF00838F)));
    final teal = gradientColors();
    await pumpCard(tester, content('v', accent: const Color(0xFFB71C1C)));
    final red = gradientColors();

    expect(teal, isNot(red));
  });

  testWidgets('logo is shown before the app name in the footer',
      (tester) async {
    await pumpCard(
      tester,
      content('v'),
      logo: MemoryImage(kTransparentImage),
    );

    final logo = find.byType(Image);
    expect(logo, findsOneWidget);
    expect(
      tester.getTopLeft(logo).dx,
      lessThan(tester.getTopLeft(find.text('Left')).dx),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('no logo means no image in the footer', (tester) async {
    await pumpCard(tester, content('v'));

    expect(find.byType(Image), findsNothing);
  });

  testWidgets('header title is centered with the date on a second line', (
    tester,
  ) async {
    await pumpCard(
      tester,
      const ShareCardContent(
        headerLabel: 'Devotional of the day',
        headerSubLabel: 'December 2, 2026',
        primaryText: 'John 3:16',
        footerLeft: 'Left',
        footerRight: 'Right',
      ),
    );

    final title = tester.getRect(find.text('Devotional of the day'));
    final date = tester.getRect(find.text('December 2, 2026'));
    expect(date.top, greaterThanOrEqualTo(title.bottom));
    expect(title.center.dx, closeTo(ShareCardLayout.cardWidth / 2, 1));
    expect(date.center.dx, closeTo(ShareCardLayout.cardWidth / 2, 1));
  });

  testWidgets('without a sub label only the centered title shows', (
    tester,
  ) async {
    await pumpCard(tester, content('John 3:16'));

    final title = tester.getRect(find.text('Header'));
    expect(title.center.dx, closeTo(ShareCardLayout.cardWidth / 2, 1));
  });

  testWidgets('shows the store mark just before the store name', (
    tester,
  ) async {
    await pumpCard(
      tester,
      const ShareCardContent(
        headerLabel: 'Header',
        primaryText: 'John 3:16',
        footerLeft: 'Left',
        footerRight: 'Google Play',
        footerRightStore: ShareStore.googlePlay,
      ),
    );

    final mark = tester.getRect(find.byType(StoreMark));
    final name = tester.getRect(find.text('Google Play'));
    expect(mark.right, lessThanOrEqualTo(name.left));
    expect((mark.center.dy - name.center.dy).abs(), lessThan(4));
  });

  testWidgets('no store mark when the content names no store', (tester) async {
    await pumpCard(tester, content('John 3:16'));

    expect(find.byType(StoreMark), findsNothing);
  });
}
