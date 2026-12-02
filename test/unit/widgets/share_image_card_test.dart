@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/widgets/share_image_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpCard(
    WidgetTester tester,
    ShareCardContent content, {
    ImageProvider? image,
  }) async {
    tester.view.physicalSize = const Size(1080, 1350);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ShareImageCard(content: content, image: image),
      ),
    );
  }

  ShareCardContent content(
    String primary, {
    String? secondary = 'Body text',
  }) =>
      ShareCardContent(
        headerLabel: 'Header',
        primaryText: primary,
        secondaryLabel: secondary == null ? null : 'Label',
        secondaryText: secondary,
        footerLeft: 'Left',
        footerRight: 'Right',
      );

  testWidgets('shows primary and secondary text with null image', (
    tester,
  ) async {
    await pumpCard(tester, content('John 3:16'));
    expect(find.text('John 3:16'), findsOneWidget);
    expect(find.text('Body text'), findsOneWidget);
    expect(find.text('Left'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides secondary for a very long primary text', (tester) async {
    await pumpCard(tester, content(List.filled(540, 'a').join()));
    expect(find.text('Body text'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long secondary text does not overflow', (tester) async {
    await pumpCard(
      tester,
      content('Short', secondary: List.filled(400, 'word').join(' ')),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('works for non-devotional content (Bible verse)', (tester) async {
    await pumpCard(
      tester,
      const ShareCardContent(
        headerLabel: 'Bible',
        primaryText: 'In the beginning God created the heavens and the earth.',
        footerLeft: 'Genesis 1:1',
        footerRight: 'Google Play',
      ),
    );
    expect(find.text('Genesis 1:1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('has fixed 1080x1350 size', (tester) async {
    await pumpCard(tester, content('v'));
    expect(tester.getSize(find.byType(ShareImageCard)), const Size(1080, 1350));
  });

  testWidgets('secondary label keeps its original casing', (tester) async {
    await pumpCard(
      tester,
      const ShareCardContent(
        headerLabel: 'h',
        primaryText: 'Verse',
        secondaryLabel: 'Reflexión',
        secondaryText: 'Body text',
        footerLeft: 'l',
        footerRight: 'r',
      ),
    );

    expect(find.text('Reflexión'), findsOneWidget);
    expect(find.text('REFLEXIÓN'), findsNothing);
  });

  testWidgets('rtl content renders with an rtl text direction', (tester) async {
    await pumpCard(
      tester,
      const ShareCardContent(
        headerLabel: 'h',
        primaryText: 'آية',
        footerLeft: 'l',
        footerRight: 'r',
        textDirection: TextDirection.rtl,
      ),
    );

    final directionality = tester.widget<Directionality>(
      find
          .ancestor(
            of: find.text('آية'),
            matching: find.byType(Directionality),
          )
          .first,
    );
    expect(directionality.textDirection, TextDirection.rtl);
  });

  testWidgets('very long CJK primary text does not overflow', (tester) async {
    await pumpCard(
      tester,
      ShareCardContent(
        headerLabel: 'h',
        primaryText: '字' * 700,
        secondaryLabel: 'r',
        secondaryText: 'body ' * 100,
        footerLeft: 'l',
        footerRight: 'r',
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
