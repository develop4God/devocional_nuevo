@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/widgets/share_options_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_helpers.dart';

void main() {
  setUp(registerTestServices);

  Future<void> openSheet(
    WidgetTester tester, {
    required Future<void> Function() onText,
    required Future<void> Function() onImage,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => ShareOptionsSheet.show(
                context,
                onShareText: onText,
                onShareImage: onImage,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows a text option and an image option', (tester) async {
    await openSheet(tester, onText: () async {}, onImage: () async {});

    expect(find.byIcon(Icons.text_fields_rounded), findsOneWidget);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });

  testWidgets('tapping text closes the sheet and runs only the text action', (
    tester,
  ) async {
    var text = 0, image = 0;
    await openSheet(tester,
        onText: () async => text++, onImage: () async => image++);

    await tester.tap(find.byIcon(Icons.text_fields_rounded));
    await tester.pumpAndSettle();

    expect((text, image), (1, 0));
    expect(find.byIcon(Icons.image_outlined), findsNothing);
  });

  testWidgets('tapping image closes the sheet and runs only the image action',
      (tester) async {
    var text = 0, image = 0;
    await openSheet(tester,
        onText: () async => text++, onImage: () async => image++);

    await tester.tap(find.byIcon(Icons.image_outlined));
    await tester.pumpAndSettle();

    expect((text, image), (0, 1));
    expect(find.byIcon(Icons.text_fields_rounded), findsNothing);
  });

  testWidgets('dismissing the sheet runs no action', (tester) async {
    var calls = 0;
    await openSheet(tester,
        onText: () async => calls++, onImage: () async => calls++);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(calls, 0);
  });

  testWidgets('a failing action shows an error snackbar and does not throw', (
    tester,
  ) async {
    await openSheet(
      tester,
      onText: () async => throw StateError('share failed'),
      onImage: () async {},
    );

    await tester.tap(find.byIcon(Icons.text_fields_rounded));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('options expose a single semantics label each', (tester) async {
    final handle = tester.ensureSemantics();
    await openSheet(tester, onText: () async {}, onImage: () async {});

    final label = 'tooltips.share_as_text'.tr();
    expect(find.bySemanticsLabel(label), findsOneWidget);
    handle.dispose();
  });
}
