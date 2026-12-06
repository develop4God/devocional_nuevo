@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/services/localization_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/widgets/step_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await registerTestServicesWithFakes();
    await getService<LocalizationService>().changeLocale(const Locale('en'));
  });

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Column(children: [child]))),
      );

  group('StepNavigationHeader', () {
    testWidgets('shows Back and Skip and forwards taps', (tester) async {
      var back = 0;
      var skip = 0;
      await pump(
        tester,
        StepNavigationHeader(onBack: () => back++, onSkip: () => skip++),
      );

      await tester.tap(find.text('Back'));
      await tester.tap(find.text('Skip'));

      expect(back, 1);
      expect(skip, 1);
    });

    testWidgets('showBack false removes Back and keeps Skip on the right', (
      tester,
    ) async {
      await pump(
        tester,
        StepNavigationHeader(
          showBack: false,
          onSkip: () {},
        ),
      );

      expect(find.text('Back'), findsNothing);
      final screenWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(
        tester.getTopRight(find.byType(TextButton)).dx,
        greaterThan(screenWidth / 2),
      );
    });

    testWidgets('a null onBack leaves Back visible but disabled', (
      tester,
    ) async {
      await pump(tester, StepNavigationHeader(onSkip: () {}));

      final back = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Back'),
      );
      expect(back.onPressed, isNull);
    });

    testWidgets('showSkip false hides Skip', (tester) async {
      await pump(
        tester,
        StepNavigationHeader(onBack: () {}, showSkip: false),
      );

      expect(find.text('Skip'), findsNothing);
      expect(find.text('Back'), findsOneWidget);
    });

    testWidgets('skipLabelKey replaces the Skip label', (tester) async {
      await pump(
        tester,
        StepNavigationHeader(
          onBack: () {},
          onSkip: () {},
          skipLabelKey: 'onboarding.onboarding_config_later',
        ),
      );

      expect(find.text('Setup later'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
    });

    testWidgets('foregroundColor tints both buttons', (tester) async {
      await pump(
        tester,
        StepNavigationHeader(
          onBack: () {},
          onSkip: () {},
          foregroundColor: Colors.teal,
        ),
      );

      for (final button in tester.widgetList<TextButton>(
        find.byType(TextButton),
      )) {
        expect(button.style?.foregroundColor?.resolve({}), Colors.teal);
      }
    });
  });

  group('StepNavigationNextButton', () {
    testWidgets('shows Next and calls onPressed', (tester) async {
      var taps = 0;
      await pump(tester, StepNavigationNextButton(onPressed: () => taps++));

      await tester.tap(find.text('Next'));

      expect(taps, 1);
    });

    testWidgets('labelKey replaces the label', (tester) async {
      await pump(
        tester,
        StepNavigationNextButton(
          onPressed: () {},
          labelKey: 'progress.understood',
        ),
      );

      expect(find.text('Understood'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
    });

    testWidgets('a null onPressed disables the button', (tester) async {
      await pump(tester, const StepNavigationNextButton(onPressed: null));

      final button = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('default padding is 32 on every side, like the onboarding', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, StepNavigationNextButton(onPressed: () {}));

      expect(tester.getSize(find.byType(ElevatedButton)).width, 400 - 64);
    });

    testWidgets('custom padding is honored', (tester) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(
        tester,
        StepNavigationNextButton(
          onPressed: () {},
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
        ),
      );

      expect(tester.getSize(find.byType(ElevatedButton)).width, 400 - 64);
      expect(tester.getTopLeft(find.byType(ElevatedButton)).dy, 0);
    });

    testWidgets('colors override the theme', (tester) async {
      await pump(
        tester,
        StepNavigationNextButton(
          onPressed: () {},
          backgroundColor: Colors.purple,
          foregroundColor: Colors.white,
        ),
      );

      final style =
          tester.widget<ElevatedButton>(find.byType(ElevatedButton)).style!;
      expect(style.backgroundColor?.resolve({}), Colors.purple);
      expect(style.foregroundColor?.resolve({}), Colors.white);
    });
  });
}
