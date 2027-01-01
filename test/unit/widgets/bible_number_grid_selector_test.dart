@Tags(['unit', 'widgets'])
library;

import 'package:devocional_nuevo/utils/constants/theme_constants.dart';
import 'package:devocional_nuevo/widgets/bible/bible_chapter_grid_selector.dart';
import 'package:devocional_nuevo/widgets/bible/bible_number_grid_selector.dart';
import 'package:devocional_nuevo/widgets/bible/bible_verse_grid_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_helpers.dart';

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await registerTestServices();
  });

  Widget chapters({int? selected, String bookName = 'Éxodo'}) =>
      BibleChapterGridSelector(
        totalChapters: 40,
        selectedChapter: selected,
        bookName: bookName,
        onChapterSelected: (_) {},
      );

  Widget verses({int? selected, String bookName = 'Éxodo'}) =>
      BibleVerseGridSelector(
        totalVerses: 176,
        selectedVerse: selected,
        bookName: bookName,
        chapterNumber: 3,
        onVerseSelected: (_) {},
      );

  Future<void> pump(
    WidgetTester tester,
    Widget grid, {
    Brightness brightness = Brightness.light,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appThemeFamilies['Deep Purple']![
            brightness == Brightness.light ? 'light' : 'dark'],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: grid,
      ),
    );
    await tester.pumpAndSettle();
  }

  Color tileColor(WidgetTester tester, int number) => tester
      .widget<Material>(
        find
            .ancestor(of: find.text('$number'), matching: find.byType(Material))
            .first,
      )
      .color!;

  for (final (name, build, selected) in [
    ('chapter', chapters, 40),
    ('verse', verses, 150),
  ]) {
    testWidgets('the $name grid opens with number $selected visible', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await pump(tester, build(selected: selected));

      final viewport = tester.getRect(find.byType(GridView));
      expect(find.text('$selected'), findsOneWidget);
      expect(
        viewport.contains(tester.getCenter(find.text('$selected'))),
        isTrue,
      );
    });
  }

  for (final (name, build, title, reference) in [
    ('chapter', chapters, 'bible.select_chapter', 'Éxodo'),
    ('verse', verses, 'bible.select_verse', 'Éxodo 3'),
  ]) {
    group('$name grid', () {
      testWidgets('is full screen with the instruction and reference', (
        tester,
      ) async {
        await pump(tester, build());

        expect(find.byType(BibleNumberGridSelector), findsOneWidget);
        expect(
          find.descendant(of: find.byType(AppBar), matching: find.text(title)),
          findsOneWidget,
        );
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.byIcon(Icons.close), findsNothing);
        expect(find.text(reference), findsOneWidget);
        expect(find.textContaining('total_'), findsNothing);
        expect(
          tester.getSize(find.byType(Scaffold)),
          tester.view.physicalSize / tester.view.devicePixelRatio,
        );
      });

      for (final brightness in Brightness.values) {
        testWidgets(
            'fills every tile and marks only the selected one '
            '(${brightness.name})', (tester) async {
          await pump(tester, build(selected: 2), brightness: brightness);
          final colors =
              Theme.of(tester.element(find.byType(GridView))).colorScheme;

          expect(tileColor(tester, 1), isNot(colors.surface));
          expect(tileColor(tester, 1), isNot(colors.primary));
          expect(tileColor(tester, 2), colors.primary);

          await pump(tester, build(), brightness: brightness);

          expect(tileColor(tester, 2), tileColor(tester, 1));
        });
      }

      testWidgets('keeps tiles small on a wide screen', (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await pump(tester, build());

        expect(tester.getSize(find.byType(GridView)).width, 500);
        expect(tester.getCenter(find.byType(GridView)).dx, 640);
      });

      testWidgets('tells screen readers which tile is selected', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, build(selected: 2));

        for (final (number, selected) in [(1, false), (2, true)]) {
          expect(
            tester.getSemantics(find.text('$number')),
            isSemantics(
              label: '$number',
              isButton: true,
              isSelected: selected,
              hasTapAction: true,
            ),
          );
        }
        semantics.dispose();
      });

      testWidgets('does not overflow on a narrow screen with large text', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await pump(
          tester,
          build(bookName: '1 Tesalonicenses'),
          textScale: 3,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('1'), findsOneWidget);
      });
    });
  }
}
