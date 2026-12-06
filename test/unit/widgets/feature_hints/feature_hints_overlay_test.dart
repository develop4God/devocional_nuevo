@Tags(['unit', 'widgets'])
library;

import 'dart:io';

import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/localization_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hint_animation.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hints_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/test_helpers.dart';

String _fixture(String name) =>
    File('test/fixtures/feature_hints/1.19.0/$name').readAsStringSync();

FeatureHintSelection _selection({int pages = 2}) => FeatureHintSelection(
      releaseId: '1.19.0',
      hints: [
        LoadedFeatureHint(
          source: _fixture('share_as_image.json'),
          captions: const {'en': 'Share devotional', 'ar': 'مشاركة التأمل'},
        ),
        if (pages > 1)
          LoadedFeatureHint(
            source: _fixture('search_all_tabs.json'),
            captions: const {
              'en': 'Search your prayers, thanksgivings and testimonies',
            },
          ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await registerTestServicesWithFakes();
    await getService<LocalizationService>().changeLocale(const Locale('en'));
  });

  late int shownCalls;
  late int closeCalls;

  Future<void> pumpOverlay(
    WidgetTester tester,
    FeatureHintSelection selection, {
    TextDirection direction = TextDirection.ltr,
    Locale locale = const Locale('en'),
  }) async {
    shownCalls = 0;
    closeCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Directionality(
          textDirection: direction,
          child: FeatureHintsOverlay(
            selection: selection,
            config: const FeatureHintsConfig(),
            onShown: () => shownCalls++,
            onClose: () => closeCalls++,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder dot(int i) => find.byKey(ValueKey('feature_hint_dot_$i'));
  final skip = find.byKey(FeatureHintsOverlay.skipKey);
  final back = find.byKey(FeatureHintsOverlay.backKey);
  final primary = find.byKey(FeatureHintsOverlay.primaryKey);

  testWidgets('renders title, first caption, dots, Skip and Next', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection());

    expect(find.text("What's new in the update"), findsOneWidget);
    expect(find.text('Share devotional'), findsOneWidget);
    expect(dot(0), findsOneWidget);
    expect(dot(1), findsOneWidget);
    expect(skip, findsOneWidget);
    expect(find.descendant(of: primary, matching: find.text('Next')),
        findsOneWidget);
  });

  testWidgets('reports it was shown once the first frame is rendered', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection());

    expect(shownCalls, 1);
  });

  testWidgets('Next advances the page, caption, dots and turns into Got it', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection());
    final inactiveWidth = tester.getSize(dot(1)).width;
    expect(tester.getSize(dot(0)).width, greaterThan(inactiveWidth));

    await tester.tap(primary);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Share devotional'), findsNothing);
    expect(find.text('Search your prayers, thanksgivings and testimonies'),
        findsOneWidget);
    expect(tester.getSize(dot(1)).width, greaterThan(inactiveWidth));
    expect(find.descendant(of: primary, matching: find.text('Understood')),
        findsOneWidget);
    expect(closeCalls, 0);
  });

  testWidgets('swiping also changes the page', (tester) async {
    await pumpOverlay(tester, _selection());

    await tester.fling(
      find.byType(PageView),
      const Offset(-400, 0),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Share devotional'), findsNothing);
    expect(find.text('Search your prayers, thanksgivings and testimonies'),
        findsOneWidget);
  });

  testWidgets('the primary button uses the theme secondary color', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection());

    final context = tester.element(find.byType(FeatureHintsOverlay));
    final style =
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).style!;
    expect(
      style.backgroundColor?.resolve({}),
      Theme.of(context).colorScheme.secondary,
    );
  });

  testWidgets('renders in a dark theme without errors', (tester) async {
    shownCalls = 0;
    closeCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        supportedLocales: const [Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: FeatureHintsOverlay(
          selection: _selection(),
          config: const FeatureHintsConfig(),
          onShown: () {},
          onClose: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('Share devotional'), findsOneWidget);
  });

  testWidgets('a fast second tap on Next never skips the last page', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection());

    await tester.tap(primary);
    // Past the halfway point of the page animation, where the page index
    // already reads as the last page but the animation is still running.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(primary);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));

    expect(closeCalls, 0);
    expect(find.text('Search your prayers, thanksgivings and testimonies'),
        findsOneWidget);
  });

  testWidgets('320x568 with 2x text scale does not overflow', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: const [Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: child!,
        ),
        home: FeatureHintsOverlay(
          selection: _selection(),
          config: const FeatureHintsConfig(),
          onShown: () {},
          onClose: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(PageView)).height, greaterThan(0));
  });

  testWidgets('Back is hidden on the first page', (tester) async {
    await pumpOverlay(tester, _selection());

    expect(back, findsNothing);
  });

  testWidgets('Back returns to the previous page and hides again on page 1', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection());
    await tester.tap(primary);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(back, findsOneWidget);
    expect(
        find.descendant(of: back, matching: find.text('Back')), findsOneWidget);

    await tester.tap(back);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Share devotional'), findsOneWidget);
    expect(back, findsNothing);
    expect(closeCalls, 0);
  });

  testWidgets('Skip is available on every page and closes', (tester) async {
    await pumpOverlay(tester, _selection());
    await tester.tap(primary);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
        find.descendant(of: skip, matching: find.text('Skip')), findsOneWidget);
    await tester.tap(skip);
    await tester.pump();

    expect(closeCalls, 1);
  });

  testWidgets('Got it on the last page closes', (tester) async {
    await pumpOverlay(tester, _selection());

    await tester.tap(primary);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(primary);
    await tester.pump();

    expect(closeCalls, 1);
  });

  testWidgets('Skip closes from the first page', (tester) async {
    await pumpOverlay(tester, _selection());

    await tester.tap(skip);
    await tester.pump();

    expect(closeCalls, 1);
  });

  testWidgets('a double tap on Skip reports the close only once', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection());

    await tester.tap(skip);
    await tester.tap(skip);
    await tester.pump();

    expect(closeCalls, 1);
  });

  testWidgets('a single hint shows Got it immediately and closes', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection(pages: 1));

    expect(find.descendant(of: primary, matching: find.text('Understood')),
        findsOneWidget);
    await tester.tap(primary);
    await tester.pump();

    expect(closeCalls, 1);
  });

  testWidgets('an empty hint list renders nothing and closes without error', (
    tester,
  ) async {
    await pumpOverlay(
      tester,
      const FeatureHintSelection(releaseId: '1.19.0', hints: []),
    );

    expect(tester.takeException(), isNull);
    expect(primary, findsNothing);
    expect(shownCalls, 0);
    expect(closeCalls, 1);
  });

  testWidgets('falls back to English and shows no caption when missing', (
    tester,
  ) async {
    await pumpOverlay(
      tester,
      FeatureHintSelection(
        releaseId: '1.19.0',
        hints: [LoadedFeatureHint(source: _fixture('share_as_image.json'))],
      ),
    );

    expect(find.text('Share devotional'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('passes the app translator to the animation text layers', (
    tester,
  ) async {
    await pumpOverlay(tester, _selection());

    final animation = tester.widget<FeatureHintAnimation>(
      find.byType(FeatureHintAnimation).first,
    );
    expect(animation.translate!('prayer.prayers'), 'Prayers');
  });

  testWidgets('RTL (ar) renders without errors', (tester) async {
    await tester.runAsync(
      () => getService<LocalizationService>().changeLocale(const Locale('ar')),
    );
    await pumpOverlay(
      tester,
      _selection(),
      direction: TextDirection.rtl,
      locale: const Locale('ar'),
    );

    expect(find.text('مشاركة التأمل'), findsWidgets);
    expect(find.text('التالي'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(320, 568), Size(411, 891), Size(800, 1280)]) {
    testWidgets(
        'at ${size.width}x${size.height}: no overflow and the '
        'controls stay on screen', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpOverlay(tester, _selection());

      expect(tester.takeException(), isNull);
      final screen = Offset.zero & size;
      expect(screen.contains(tester.getCenter(skip)), isTrue);
      expect(screen.contains(tester.getCenter(primary)), isTrue);
      expect(tester.getRect(skip).top, lessThan(tester.getRect(primary).top));
      expect(tester.getRect(primary).bottom, lessThanOrEqualTo(size.height));
    });
  }
}
