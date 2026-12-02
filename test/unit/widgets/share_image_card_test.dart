@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/utils/share_card_layout.dart';
import 'package:devocional_nuevo/widgets/share_image_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpCard(
    WidgetTester tester,
    ShareCardContent content, {
    ImageProvider? image,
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
          child: ShareImageCard(content: content, image: image),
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
}
