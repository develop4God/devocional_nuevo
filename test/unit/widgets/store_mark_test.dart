@Tags(['unit', 'widgets'])
library;

import 'dart:ui' as ui;

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/widgets/store_mark.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const size = 96.0;

  Future<ui.Image> paintMark(
    WidgetTester tester, {
    ShareStore store = ShareStore.googlePlay,
  }) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: key,
            child: StoreMark(
              store: store,
              size: size,
              color: const Color(0xFFFFFFFF),
            ),
          ),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(() => boundary.toImage()))!;
  }

  Future<bool> isPainted(
      WidgetTester tester, ui.Image image, int x, int y) async {
    final data = (await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!;
    final alpha = data.getUint8((y * image.width + x) * 4 + 3);
    return alpha > 0;
  }

  testWidgets('draws the Google Play glyph inside its square', (tester) async {
    final image = await paintMark(tester);

    expect(image.width, size.toInt());
    // The play body is a filled shape in the middle-left of the glyph.
    expect(await isPainted(tester, image, 30, 48), isTrue);
    // The corners of the square stay transparent.
    expect(await isPainted(tester, image, 2, 2), isFalse);
    expect(await isPainted(tester, image, 93, 2), isFalse);
  });

  testWidgets('the glyph is the Google Play logo, not a solid triangle', (
    tester,
  ) async {
    final image = await paintMark(tester);

    // A column through the logo crosses its separate facets; a plain triangle
    // would be one unbroken run.
    var runs = 0;
    var inside = false;
    for (var y = 0; y < size.toInt(); y++) {
      final painted = await isPainted(tester, image, 32, y);
      if (painted && !inside) runs++;
      inside = painted;
    }
    expect(runs, greaterThanOrEqualTo(3));
  });

  testWidgets('draws the Apple logo for the App Store, not the Play glyph', (
    tester,
  ) async {
    final apple = await paintMark(tester, store: ShareStore.appStore);

    // The apple body is solid at the centre; the Play glyph is open there.
    expect(await isPainted(tester, apple, 48, 62), isTrue);
    // The leaf sits above the body, near the top-centre of the square.
    expect(await isPainted(tester, apple, 62, 10), isTrue);
    expect(await isPainted(tester, apple, 2, 93), isFalse);
  });

  testWidgets('each store has a distinct mark', (tester) async {
    final play = await paintMark(tester);
    final apple = await paintMark(tester, store: ShareStore.appStore);

    final playBytes = (await tester.runAsync(play.toByteData))!;
    final appleBytes = (await tester.runAsync(apple.toByteData))!;
    expect(
      playBytes.buffer.asUint8List(),
      isNot(equals(appleBytes.buffer.asUint8List())),
    );
  });
}
