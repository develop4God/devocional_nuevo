@Tags(['unit', 'widgets'])
library;

import 'dart:async';

import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/widgets/app_gradient_bottom_sheet.dart';
import 'package:devocional_nuevo/widgets/share_options_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_helpers.dart';

void main() {
  setUp(() {
    registerTestServices();
    ShareOptionsSheet.resetBusyForTest();
  });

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
                title: 'Share thing',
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

  testWidgets('shows a text option and an image option as emojis',
      (tester) async {
    await openSheet(tester, onText: () async {}, onImage: () async {});

    expect(find.text('📝'), findsOneWidget);
    expect(find.text('🖼️'), findsOneWidget);
  });

  testWidgets('uses the same gradient sheet and title as the add-entry sheet', (
    tester,
  ) async {
    await openSheet(tester, onText: () async {}, onImage: () async {});

    expect(find.byType(AppGradientBottomSheet), findsOneWidget);
    expect(find.text('Share thing'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('tapping text closes the sheet and runs only the text action', (
    tester,
  ) async {
    var text = 0, image = 0;
    await openSheet(tester,
        onText: () async => text++, onImage: () async => image++);

    await tester.tap(find.text('📝'));
    await tester.pumpAndSettle();

    expect((text, image), (1, 0));
    expect(find.text('🖼️'), findsNothing);
  });

  testWidgets('tapping image closes the sheet and runs only the image action',
      (tester) async {
    var text = 0, image = 0;
    await openSheet(tester,
        onText: () async => text++, onImage: () async => image++);

    await tester.tap(find.text('🖼️'));
    await tester.pumpAndSettle();

    expect((text, image), (0, 1));
    expect(find.text('📝'), findsNothing);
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

    await tester.tap(find.text('📝'));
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

  group('repeat taps and progress', () {
    late BuildContext host;

    Future<void> pumpHost(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              host = context;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      );
    }

    Future<void> showSheet(
      WidgetTester tester, {
      Future<void> Function()? onText,
      Future<void> Function()? onImage,
    }) async {
      unawaited(ShareOptionsSheet.show(
        host,
        title: 'Share thing',
        onShareText: onText ?? () async {},
        onShareImage: onImage ?? () async {},
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('shows a progress indicator while the image action runs', (
      tester,
    ) async {
      await pumpHost(tester);
      final pending = Completer<void>();
      await showSheet(tester, onImage: () => pending.future);

      await tester.tap(find.text('🖼️'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      pending.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('the text action shows no progress indicator', (tester) async {
      await pumpHost(tester);
      final pending = Completer<void>();
      await showSheet(tester, onText: () => pending.future);

      await tester.tap(find.text('📝'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(CircularProgressIndicator), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('a second share while the image action runs is ignored', (
      tester,
    ) async {
      await pumpHost(tester);
      final pending = Completer<void>();
      var image = 0;
      await showSheet(tester, onImage: () {
        image++;
        return pending.future;
      });
      await tester.tap(find.text('🖼️'));
      await tester.pump();

      unawaited(ShareOptionsSheet.show(
        host,
        title: 'Share thing',
        onShareText: () async {},
        onShareImage: () async => image++,
      ));
      // The progress spinner animates forever, so settle with a timed pump.
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Share thing'), findsNothing);
      expect(image, 1);

      pending.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('can share again after the action finishes', (tester) async {
      await pumpHost(tester);
      await showSheet(tester);
      await tester.tap(find.text('🖼️'));
      await tester.pumpAndSettle();

      await showSheet(tester);

      expect(find.text('Share thing'), findsOneWidget);
    });

    testWidgets('can share again after the sheet is dismissed', (tester) async {
      await pumpHost(tester);
      await showSheet(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await showSheet(tester);

      expect(find.text('Share thing'), findsOneWidget);
    });

    testWidgets('can share again after a failed action, progress dismissed', (
      tester,
    ) async {
      await pumpHost(tester);
      await showSheet(tester, onImage: () async => throw StateError('boom'));
      await tester.tap(find.text('🖼️'));
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      await showSheet(tester);
      expect(find.text('Share thing'), findsOneWidget);
    });

    testWidgets('closes the progress dialog when the host page is gone', (
      tester,
    ) async {
      final navKey = GlobalKey<NavigatorState>();
      late BuildContext pageContext;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          home: Builder(
            builder: (context) {
              pageContext = context;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      );
      final pageRoute = ModalRoute.of(pageContext)!;
      final pending = Completer<void>();
      unawaited(ShareOptionsSheet.show(
        pageContext,
        title: 'Share thing',
        onShareText: () async {},
        onShareImage: () => pending.future,
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('🖼️'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // The user navigates elsewhere and the page that started the share is
      // removed while the card renders.
      unawaited(navKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('elsewhere')),
      ));
      await tester.pump(const Duration(milliseconds: 400));
      navKey.currentState!.removeRoute(pageRoute);
      await tester.pump(const Duration(milliseconds: 400));
      expect(pageContext.mounted, isFalse);
      pending.complete();
      await tester.pump(const Duration(milliseconds: 400));

      expect(tester.takeException(), isNull);
      expect(
        find.byType(CircularProgressIndicator, skipOffstage: false),
        findsNothing,
      );
      expect(find.text('elsewhere'), findsOneWidget);
    });

    testWidgets('removes only its own dialog when another route is on top', (
      tester,
    ) async {
      await pumpHost(tester);
      final pending = Completer<void>();
      await showSheet(tester, onImage: () => pending.future);
      await tester.tap(find.text('🖼️'));
      await tester.pump(const Duration(milliseconds: 400));

      unawaited(showDialog<void>(
        context: host,
        builder: (_) => const Text('other route'),
      ));
      await tester.pump(const Duration(milliseconds: 400));

      pending.complete();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('other route'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('the progress dialog cannot outlive a stuck share', (
      tester,
    ) async {
      await pumpHost(tester);
      final pending = Completer<void>();
      await showSheet(tester, onImage: () => pending.future);
      await tester.tap(find.text('🖼️'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pump(ShareOptionsSheet.progressTimeout);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(CircularProgressIndicator), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
    });
  });
}
