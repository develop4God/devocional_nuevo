@Tags(['behavioral', 'pages', 'notes'])
library;

import 'dart:async';

import 'package:bible_reader_core/bible_reader_core.dart';
import 'package:devocional_nuevo/blocs/bible_note_bloc.dart';
import 'package:devocional_nuevo/blocs/bible_note_event.dart';
import 'package:devocional_nuevo/blocs/theme/theme_bloc.dart';
import 'package:devocional_nuevo/blocs/theme/theme_state.dart';
import 'package:devocional_nuevo/pages/bible_reader_page.dart';
import 'package:devocional_nuevo/repositories/i_bible_notes_repository.dart';
import 'package:devocional_nuevo/repositories/bible_version_repository.dart';
import 'package:devocional_nuevo/repositories/i_bible_version_repository.dart';
import 'package:devocional_nuevo/models/bible_note.dart';
import 'package:devocional_nuevo/widgets/bible/bible_chapter_grid_selector.dart';
import 'package:devocional_nuevo/widgets/bible/bible_book_selector_dialog.dart';
import 'package:devocional_nuevo/widgets/bible/bible_verse_grid_selector.dart';
import 'package:devocional_nuevo/widgets/bible/bible_note_modal.dart';
import 'package:devocional_nuevo/widgets/bible/bible_note_viewer.dart';
import 'package:devocional_nuevo/widgets/bible/bible_reader_drawer.dart';
import 'package:devocional_nuevo/widgets/bible/bible_verse_note_indicator.dart';
import 'package:devocional_nuevo/widgets/floating_font_control_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:devocional_nuevo/models/spiritual_stats_model.dart';
import 'package:devocional_nuevo/services/i_spiritual_stats_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/services/localization_service.dart';
import 'package:devocional_nuevo/widgets/bible/bible_reader_selector_bar.dart';
import 'package:devocional_nuevo/widgets/bible/kjv_kj2000_banner.dart';
import 'package:devocional_nuevo/widgets/notice_banner_card.dart';
import '../helpers/test_helpers.dart';

/// Hand-written fake so the drawer download flow can be driven
/// deterministically without a real network call.
class _FakeBibleVersionRepository implements IBibleVersionRepository {
  List<BibleVersion> versionsToReturn = [];
  String? lastRequestedLanguageCode;

  @override
  Future<List<BibleVersion>> fetchRemoteVersions(String languageCode) async {
    lastRequestedLanguageCode = languageCode;
    return versionsToReturn;
  }

  @override
  Future<void> downloadVersion(
    BibleVersion version, {
    void Function(double? progress)? onProgress,
  }) async {
    // Mirrors BibleVersionRepository.downloadVersion's real guard — a
    // version passed in with no remoteUrl (e.g. because a caller spliced
    // together a BibleVersion missing that field) must fail the same way
    // production does, not silently "succeed" and mask the bug.
    if (version.remoteUrl == null) {
      throw BibleVersionDownloadException(
        BibleVersionDownloadErrorKind.network,
        'Version has no remoteUrl',
      );
    }
    onProgress?.call(1.0);
  }
}

class MockThemeBloc extends Mock implements ThemeBloc {}

class MockBibleReaderService extends Mock implements BibleReaderService {}

class MockBiblePreferencesService extends Mock
    implements BiblePreferencesService {}

class MockBibleDbService extends Mock implements BibleDbService {}

class MockLocalizationService extends Mock implements LocalizationService {}

class FakeBibleNotesRepository implements IBibleNotesRepository {
  final List<BibleNote> notes;

  FakeBibleNotesRepository([this.notes = const []]);

  @override
  Future<void> deleteNote(String noteId) async {}

  @override
  Future<List<BibleNote>> loadNotes() async => notes;

  @override
  Future<void> saveNote(BibleNote note) async {}
}

void main() {
  group('BibleReaderPage Behavioral Tests', () {
    late MockThemeBloc mockThemeBloc;
    late MockBibleReaderService mockReaderService;
    late MockBiblePreferencesService mockPreferencesService;
    late MockBibleDbService mockDbService;
    late MockLocalizationService mockLocalizationService;
    late List<BibleVersion> mockVersions;
    late _FakeBibleVersionRepository fakeVersionRepository;

    setUpAll(() {
      registerFallbackValue(const BibleReaderState());
    });

    setUp(() async {
      await registerTestServicesWithFakes();

      // Override LocalizationService with mock
      mockLocalizationService = MockLocalizationService();
      if (ServiceLocator().isRegistered<LocalizationService>()) {
        ServiceLocator().unregister<LocalizationService>();
      }
      ServiceLocator().registerSingleton<LocalizationService>(
        mockLocalizationService,
      );

      // Override the remote-version repository so the drawer's downloadable
      // list and download flow are driven deterministically, without a
      // real network call.
      fakeVersionRepository = _FakeBibleVersionRepository();
      if (ServiceLocator().isRegistered<IBibleVersionRepository>()) {
        ServiceLocator().unregister<IBibleVersionRepository>();
      }
      ServiceLocator().registerSingleton<IBibleVersionRepository>(
        fakeVersionRepository,
      );

      when(
        () => mockLocalizationService.translate(any(), any()),
      ).thenAnswer((invocation) => invocation.positionalArguments[0] as String);

      mockThemeBloc = MockThemeBloc();
      mockReaderService = MockBibleReaderService();
      mockPreferencesService = MockBiblePreferencesService();
      mockDbService = MockBibleDbService();

      // Setup BibleDbService mock
      when(
        () => mockDbService.initDb(any(), any()),
      ).thenAnswer((_) async => {});
      when(() => mockDbService.close()).thenAnswer((_) async {});

      // Explicit <String, dynamic> is required — Dart infers map literals with
      // mixed int/String values as Map<String, Object>.  getAllBooks() returns
      // List<Map<String, dynamic>> in production (SQLite), so the mock must
      // match to avoid a runtime _TypeError in firstWhere's orElse check.
      final books = [
        <String, dynamic>{
          'book_number': 1,
          'short_name': 'GN',
          'long_name': 'Génesis',
        },
      ];
      when(() => mockDbService.getAllBooks()).thenAnswer((_) async => books);
      when(
        () => mockDbService.getMaxChapter(any()),
      ).thenAnswer((_) async => 50);
      when(() => mockDbService.getChapterVerses(any(), any())).thenAnswer(
        (_) async => [
          <String, dynamic>{
            'verse': 1,
            'text': 'En el principio creó Dios los cielos y la tierra.',
          },
          <String, dynamic>{
            'verse': 2,
            'text': 'Y la tierra estaba desordenada y vacía.',
          },
        ],
      );
      when(
        () => mockDbService.getSectionTitles(
          bookNumber: any(named: 'bookNumber'),
          chapter: any(named: 'chapter'),
        ),
      ).thenAnswer((_) async => []);

      final mockVersion = BibleVersion(
        name: 'Reina Valera 1960 (RVR1960)',
        language: 'Español',
        languageCode: 'es',
        assetPath: 'assets/biblia/RVR1960_es.SQLite3',
        dbFileName: 'RVR1960_es.SQLite3',
        service: mockDbService,
      );
      mockVersions = [mockVersion];

      when(() => mockThemeBloc.state).thenReturn(
        ThemeLoaded.withThemeData(
          themeFamily: 'Deep Purple',
          brightness: Brightness.light,
        ),
      );
      when(() => mockThemeBloc.stream).thenAnswer((_) => const Stream.empty());

      // Mock BibleReaderService calls
      when(() => mockReaderService.dbService).thenReturn(mockDbService);
      when(
        () => mockReaderService.getLastPosition(),
      ).thenAnswer((_) async => null);
      when(
        () => mockReaderService.saveReadingPosition(
          bookName: any(named: 'bookName'),
          bookNumber: any(named: 'bookNumber'),
          chapter: any(named: 'chapter'),
          verse: any(named: 'verse'),
          version: any(named: 'version'),
          languageCode: any(named: 'languageCode'),
        ),
      ).thenAnswer((_) async => {});

      // Mock BiblePreferencesService calls
      when(
        () => mockPreferencesService.getFontSize(),
      ).thenAnswer((_) async => 18.0);
      when(
        () => mockPreferencesService.getMarkedVerses(),
      ).thenAnswer((_) async => <String>{});
      when(
        () => mockPreferencesService.saveFontSize(any()),
      ).thenAnswer((_) async => {});
    });

    Future<void> pumpBiblePage(
      WidgetTester tester, {
      ({String bookName, int chapter, int verse})? initialReference,
      List<BibleNote> notes = const [],
      bool pushed = false,
      ValueNotifier<bool>? bibleTabActive,
    }) async {
      final page = BibleReaderPage(
        versions: mockVersions,
        readerService: mockReaderService,
        preferencesService: mockPreferencesService,
        initialReference: initialReference,
      );
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<ThemeBloc>.value(value: mockThemeBloc),
            BlocProvider<BibleNoteBloc>(
              create: (_) => BibleNoteBloc(
                bibleNotesRepository: FakeBibleNotesRepository(notes),
              )..add(LoadBibleNotes()),
            ),
          ],
          // Providers must wrap MaterialApp (not sit inside `home:`), matching
          // main.dart's tree — otherwise a modal route opened from within
          // another modal route (viewer -> editor) lands as a sibling route
          // without these ancestors, throwing ProviderNotFoundException.
          child: MaterialApp(
            home: bibleTabActive != null
                // Mirrors AppNavigationShell: leaving the Bible tab replaces
                // the page in its IndexedStack slot, which disposes it.
                ? ValueListenableBuilder<bool>(
                    valueListenable: bibleTabActive,
                    builder: (_, active, __) => IndexedStack(
                      index: active ? 1 : 0,
                      children: [
                        const Scaffold(),
                        active ? page : const SizedBox.shrink(),
                      ],
                    ),
                  )
                : pushed
                    ? const Scaffold()
                    : page,
          ),
        ),
      );
      if (pushed) {
        unawaited(
          tester.state<NavigatorState>(find.byType(Navigator)).push(
                MaterialPageRoute<void>(builder: (_) => page),
              ),
        );
      }
      // First pump to let initState run
      await tester.pump();
      // Second pump to let BibleReaderController.initialize finish (it's async)
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
    }

    group('book picker auto-opens chapter and verse grids', () {
      Map<String, dynamic> book(int number, String short, String long) =>
          <String, dynamic>{
            'book_number': number,
            'short_name': short,
            'long_name': long,
          };

      List<Map<String, dynamic>> verseRows(String label, int count) => [
            for (var v = 1; v <= count; v++)
              <String, dynamic>{
                'verse': v,
                'text': '$label verse $v. ${'A long line of text. ' * 6}',
              },
          ];

      /// Exodus has 3 chapters (chapter 1: 10 verses, chapter 2: 30);
      /// Obadiah has a single chapter of 21 verses.
      setUp(() {
        when(() => mockDbService.getAllBooks()).thenAnswer(
          (_) async => [
            book(1, 'GN', 'Génesis'),
            book(2, 'EX', 'Éxodo'),
            book(31, 'OB', 'Abdías'),
          ],
        );
        when(() => mockDbService.getMaxChapter(2)).thenAnswer((_) async => 3);
        when(() => mockDbService.getMaxChapter(31)).thenAnswer((_) async => 1);
        when(() => mockDbService.getChapterVerses(2, 1))
            .thenAnswer((_) async => verseRows('Exodus one', 10));
        when(() => mockDbService.getChapterVerses(2, 2))
            .thenAnswer((_) async => verseRows('Exodus two', 30));
        when(() => mockDbService.getChapterVerses(31, 1))
            .thenAnswer((_) async => verseRows('Obadiah', 21));
      });

      final chapterGrid = find.byType(BibleChapterGridSelector);
      final verseGrid = find.byType(BibleVerseGridSelector);

      Finder verseText(String text) =>
          find.textContaining(text, findRichText: true);

      Future<void> pickBook(WidgetTester tester, String longName) async {
        tester
            .widget<BibleReaderSelectorBar>(find.byType(BibleReaderSelectorBar))
            .onBookTap();
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(BibleBookSelectorDialog),
            matching: find.text(longName),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tapNumber(
        WidgetTester tester,
        Finder grid,
        int number,
      ) async {
        await tester.tap(
          find.descendant(of: grid, matching: find.text('$number')),
        );
        await tester.pumpAndSettle();
      }

      Future<void> closeGrid(WidgetTester tester, Finder grid) async {
        await tester.tap(
          find.descendant(of: grid, matching: find.byType(BackButton)),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('picking a book opens its chapter grid once it is loaded', (
        tester,
      ) async {
        final load = Completer<List<Map<String, dynamic>>>();
        when(() => mockDbService.getChapterVerses(2, 1))
            .thenAnswer((_) => load.future);
        await pumpBiblePage(tester);

        await pickBook(tester, 'Éxodo');
        expect(chapterGrid, findsNothing);

        load.complete(verseRows('Exodus one', 10));
        await tester.pumpAndSettle();

        expect(
          tester.widget<BibleChapterGridSelector>(chapterGrid).totalChapters,
          3,
        );
      });

      testWidgets('picking a chapter opens the verse grid of that chapter', (
        tester,
      ) async {
        final load = Completer<List<Map<String, dynamic>>>();
        when(() => mockDbService.getChapterVerses(2, 2))
            .thenAnswer((_) => load.future);
        await pumpBiblePage(tester);
        await pickBook(tester, 'Éxodo');

        await tester.tap(
          find.descendant(of: chapterGrid, matching: find.text('2')),
        );
        // pump(), not pumpAndSettle(): the loading Lottie repeats forever.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(verseGrid, findsNothing);

        load.complete(verseRows('Exodus two', 30));
        await tester.pumpAndSettle();

        final grid = tester.widget<BibleVerseGridSelector>(verseGrid);
        expect(grid.totalVerses, 30);
        expect(grid.chapterNumber, 2);
      });

      testWidgets('picking a verse selects it and scrolls the list to it', (
        tester,
      ) async {
        await pumpBiblePage(tester);
        await pickBook(tester, 'Éxodo');
        await tapNumber(tester, chapterGrid, 2);
        expect(verseText('Exodus two verse 25.'), findsNothing);

        await tapNumber(tester, verseGrid, 25);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();
        // Catch a late jump back to the top.
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        expect(verseGrid, findsNothing);
        expect(verseText('Exodus two verse 25.'), findsOneWidget);
        tester
            .widget<BibleReaderSelectorBar>(find.byType(BibleReaderSelectorBar))
            .onVerseTap();
        await tester.pumpAndSettle();
        expect(
          tester.widget<BibleVerseGridSelector>(verseGrid).selectedVerse,
          25,
        );
      });

      testWidgets('dismissing the chapter grid keeps the loaded book', (
        tester,
      ) async {
        await pumpBiblePage(tester);
        await pickBook(tester, 'Éxodo');

        await closeGrid(tester, chapterGrid);

        expect(verseGrid, findsNothing);
        expect(verseText('Exodus one verse 1.'), findsOneWidget);
      });

      for (final way in ['back arrow', 'system back']) {
        testWidgets(
          'leaving the chained verse grid by $way returns to the chapter grid',
          (tester) async {
            await pumpBiblePage(tester);
            await pickBook(tester, 'Éxodo');
            await tapNumber(tester, chapterGrid, 2);

            if (way == 'back arrow') {
              await closeGrid(tester, verseGrid);
            } else {
              await tester.binding.handlePopRoute();
              await tester.pumpAndSettle();
            }

            expect(verseGrid, findsNothing);
            expect(chapterGrid, findsOneWidget);
            expect(
              tester
                  .widget<BibleChapterGridSelector>(chapterGrid)
                  .selectedChapter,
              2,
            );
            // Still chained: a chapter pick opens the verse grid again.
            await tapNumber(tester, chapterGrid, 2);
            expect(verseGrid, findsOneWidget);
            await closeGrid(tester, verseGrid);
            await closeGrid(tester, chapterGrid);
            expect(verseText('Exodus two verse 1.'), findsOneWidget);
          },
        );
      }

      testWidgets('both grids fill the screen and keep clear of system bars', (
        tester,
      ) async {
        const top = 40.0;
        const bottom = 30.0;
        final ratio = tester.view.devicePixelRatio;
        final insets =
            FakeViewPadding(top: top * ratio, bottom: bottom * ratio);
        tester.view.padding = insets;
        tester.view.viewPadding = insets;
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
        final screen = tester.view.physicalSize / ratio;
        await pumpBiblePage(tester);
        await pickBook(tester, 'Éxodo');

        void expectFullScreen(Finder grid) {
          Finder inGrid(Type type) =>
              find.descendant(of: grid, matching: find.byType(type));
          expect(
            tester.getRect(inGrid(Scaffold)),
            Offset.zero & screen,
          );
          expect(
            tester.getTopLeft(inGrid(BackButton)).dy,
            greaterThanOrEqualTo(top),
          );
          expect(
            tester.getBottomLeft(inGrid(GridView)).dy,
            lessThanOrEqualTo(screen.height - bottom),
          );
        }

        expectFullScreen(chapterGrid);
        await tapNumber(tester, chapterGrid, 2);
        expectFullScreen(verseGrid);
      });

      testWidgets('grids opened by a book pick pre-select no number', (
        tester,
      ) async {
        await pumpBiblePage(tester);
        await pickBook(tester, 'Éxodo');
        expect(
          tester.widget<BibleChapterGridSelector>(chapterGrid).selectedChapter,
          isNull,
        );

        await tapNumber(tester, chapterGrid, 2);

        expect(
          tester.widget<BibleVerseGridSelector>(verseGrid).selectedVerse,
          isNull,
        );
      });

      testWidgets('the chapter and verse buttons highlight the current one', (
        tester,
      ) async {
        await pumpBiblePage(tester);
        final bar = tester.widget<BibleReaderSelectorBar>(
          find.byType(BibleReaderSelectorBar),
        );

        bar.onChapterTap();
        await tester.pumpAndSettle();
        expect(
          tester.widget<BibleChapterGridSelector>(chapterGrid).selectedChapter,
          1,
        );
        await closeGrid(tester, chapterGrid);

        bar.onVerseTap();
        await tester.pumpAndSettle();
        expect(
          tester.widget<BibleVerseGridSelector>(verseGrid).selectedVerse,
          1,
        );
        await closeGrid(tester, verseGrid);
        expect(chapterGrid, findsNothing);
      });

      testWidgets('leaving the page from the verse grid reopens nothing', (
        tester,
      ) async {
        await pumpBiblePage(tester, pushed: true);
        await pickBook(tester, 'Éxodo');
        await tapNumber(tester, chapterGrid, 2);

        tester
            .state<NavigatorState>(find.byType(Navigator))
            .popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();

        expect(chapterGrid, findsNothing);
        expect(verseGrid, findsNothing);
      });

      testWidgets('a one-chapter book goes straight to the verse grid', (
        tester,
      ) async {
        await pumpBiblePage(tester);

        await pickBook(tester, 'Abdías');

        expect(chapterGrid, findsNothing);
        expect(
          tester.widget<BibleVerseGridSelector>(verseGrid).totalVerses,
          21,
        );
        expect(
          tester.widget<BibleVerseGridSelector>(verseGrid).selectedVerse,
          isNull,
        );

        await closeGrid(tester, verseGrid);
        expect(chapterGrid, findsNothing);
      });

      testWidgets('the chapter button alone does not open the verse grid', (
        tester,
      ) async {
        await pumpBiblePage(tester);
        await pickBook(tester, 'Éxodo');
        await closeGrid(tester, chapterGrid);
        tester
            .widget<BibleReaderSelectorBar>(find.byType(BibleReaderSelectorBar))
            .onChapterTap();
        await tester.pumpAndSettle();

        await tapNumber(tester, chapterGrid, 2);

        expect(verseGrid, findsNothing);
        expect(chapterGrid, findsNothing);
        expect(verseText('Exodus two verse 1.'), findsOneWidget);
      });

      /// Picks Éxodo (and chapter 2 for the chapter step) with that load held.
      Future<Completer<List<Map<String, dynamic>>>> holdLoad(
        WidgetTester tester,
        int chapter, {
        bool pushed = false,
        ValueNotifier<bool>? bibleTabActive,
      }) async {
        final load = Completer<List<Map<String, dynamic>>>();
        when(() => mockDbService.getChapterVerses(2, chapter))
            .thenAnswer((_) => load.future);
        await pumpBiblePage(
          tester,
          pushed: pushed,
          bibleTabActive: bibleTabActive,
        );
        await pickBook(tester, 'Éxodo');
        if (chapter == 2) {
          await tester.tap(
            find.descendant(of: chapterGrid, matching: find.text('2')),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        }
        return load;
      }

      testWidgets('a replaced book pick opens no grid, the new one does', (
        tester,
      ) async {
        final exodus = await holdLoad(tester, 1);
        final obadiah = Completer<List<Map<String, dynamic>>>();
        when(() => mockDbService.getChapterVerses(31, 1))
            .thenAnswer((_) => obadiah.future);
        await pickBook(tester, 'Abdías');

        exodus.complete(verseRows('Exodus one', 10));
        await tester.pumpAndSettle();
        expect(chapterGrid, findsNothing);
        expect(verseGrid, findsNothing);

        obadiah.complete(verseRows('Obadiah', 21));
        await tester.pumpAndSettle();
        expect(
          tester.widget<BibleVerseGridSelector>(verseGrid).totalVerses,
          21,
        );
      });

      testWidgets('next chapter tapped while the book loads opens no grid', (
        tester,
      ) async {
        when(
          () => mockReaderService.navigateToNextChapter(
            currentBookNumber: any(named: 'currentBookNumber'),
            currentChapter: any(named: 'currentChapter'),
            books: any(named: 'books'),
          ),
        ).thenAnswer((_) async => {'bookNumber': 2, 'chapter': 2});
        final load = await holdLoad(tester, 1);

        await tester.tap(find.byIcon(Icons.arrow_forward_ios));
        await tester.pumpAndSettle();
        load.complete(verseRows('Exodus one', 10));
        await tester.pumpAndSettle();

        expect(chapterGrid, findsNothing);
        expect(verseGrid, findsNothing);
      });

      testWidgets('another chapter picked while one loads opens no grid', (
        tester,
      ) async {
        when(() => mockDbService.getChapterVerses(2, 3))
            .thenAnswer((_) async => verseRows('Exodus three', 12));
        final load = await holdLoad(tester, 2);

        tester
            .widget<BibleReaderSelectorBar>(find.byType(BibleReaderSelectorBar))
            .onChapterTap();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(
          find.descendant(of: chapterGrid, matching: find.text('3')),
        );
        await tester.pumpAndSettle();
        load.complete(verseRows('Exodus two', 30));
        await tester.pumpAndSettle();

        expect(verseGrid, findsNothing);
      });

      for (final (step, chapter) in [('book', 1), ('chapter', 2)]) {
        testWidgets('leaving the page while the $step loads does not throw', (
          tester,
        ) async {
          final load = await holdLoad(tester, chapter);

          await tester.pumpWidget(const SizedBox.shrink());
          load.complete(verseRows('Late', 5));
          await tester.pump(const Duration(milliseconds: 200));

          expect(tester.takeException(), isNull);
        });
      }

      for (final (step, chapter) in [('book', 1), ('chapter', 2)]) {
        testWidgets('going back while the $step loads opens no grid', (
          tester,
        ) async {
          final load = await holdLoad(tester, chapter, pushed: true);

          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pump();
          // The page is still mounted: its exit transition is running.
          expect(find.byType(BibleReaderPage), findsOneWidget);
          load.complete(verseRows('Late', 5));
          await tester.pumpAndSettle();

          expect(chapterGrid, findsNothing);
          expect(verseGrid, findsNothing);
        });

        testWidgets('switching tabs while the $step loads opens no grid', (
          tester,
        ) async {
          final tab = ValueNotifier<bool>(true);
          addTearDown(tab.dispose);
          final load = await holdLoad(tester, chapter, bibleTabActive: tab);

          tab.value = false;
          await tester.pump();
          load.complete(verseRows('Late', 5));
          await tester.pumpAndSettle();
          // Drain the disposed page's delayed scroll-to-top.
          await tester.pump(const Duration(milliseconds: 200));

          expect(
            find.byType(BibleReaderPage, skipOffstage: false),
            findsNothing,
          );
          expect(chapterGrid, findsNothing);
          expect(verseGrid, findsNothing);
        });

        testWidgets(
          'versions drawer opened while the $step loads gets no grid on top',
          (tester) async {
            final load = await holdLoad(tester, chapter);

            await tester.tap(find.byIcon(Icons.menu));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            load.complete(verseRows('Late', 5));
            await tester.pumpAndSettle();

            expect(find.byType(BibleReaderDrawer), findsOneWidget);
            expect(chapterGrid, findsNothing);
            expect(verseGrid, findsNothing);
          },
        );

        testWidgets(
          'a dialog opened while the $step loads gets no grid on top',
          (tester) async {
            final load = await holdLoad(tester, chapter);

            tester
                .widget<BibleReaderSelectorBar>(
                  find.byType(BibleReaderSelectorBar),
                )
                .onBookTap();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            load.complete(verseRows('Late', 5));
            await tester.pumpAndSettle();

            expect(find.byType(BibleBookSelectorDialog), findsOneWidget);
            expect(chapterGrid, findsNothing);
            expect(verseGrid, findsNothing);
          },
        );
      }
    });

    testWidgets(
      'BibleReaderPage displays verses and allows font size adjustment',
      (WidgetTester tester) async {
        // GIVEN: BibleReaderPage is loaded
        await pumpBiblePage(tester);

        // THEN: It should display the book and chapter
        expect(find.textContaining('Génesis 1'), findsAtLeast(1));

        // THEN: It should display the verse text
        // findRichText: true is required — verse content is rendered via
        // RichText (TextSpan), which is NOT searched by find.textContaining()
        // when the default findRichText: false is used.
        expect(
          find.textContaining('En el principio creó Dios', findRichText: true),
          findsOneWidget,
        );

        // WHEN: User taps the font size adjustment button in AppBar
        final fontSettingsButton = find.byIcon(Icons.text_increase_outlined);
        expect(fontSettingsButton, findsOneWidget);
        await tester.tap(fontSettingsButton);
        // pump() instead of pumpAndSettle(): FloatingFontControlButtons contains
        // a Lottie animation with repeat:true that keeps the widget perpetually
        // dirty, so pumpAndSettle() would time out.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // THEN: Font size adjustment buttons should be visible
        expect(find.byType(FloatingFontControlButtons), findsOneWidget);

        // WHEN: User increases font size
        final increaseButton =
            find.byKey(FloatingFontControlButtons.increaseButtonKey);
        await tester.tap(increaseButton);
        // Same reason as above — no pumpAndSettle(), use pump() instead
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // THEN: Preferences service should be called to save new font size (18.0 + 2.0 = 20.0)
        verify(() => mockPreferencesService.saveFontSize(20.0)).called(1);
      },
    );

    testWidgets('BibleReaderPage allows navigation between chapters', (
      WidgetTester tester,
    ) async {
      // GIVEN: BibleReaderPage is loaded
      await pumpBiblePage(tester);

      // Setup for next chapter
      when(
        () => mockReaderService.navigateToNextChapter(
          currentBookNumber: any(named: 'currentBookNumber'),
          currentChapter: any(named: 'currentChapter'),
          books: any(named: 'books'),
        ),
      ).thenAnswer(
        (_) async => {'bookNumber': 1, 'chapter': 2, 'scrollToTop': true},
      );

      when(() => mockDbService.getChapterVerses(1, 2)).thenAnswer(
        (_) async => [
          <String, dynamic>{
            'verse': 1,
            'text': 'Fueron, pues, acabados los cielos y la tierra.',
          },
        ],
      );

      // WHEN: User taps next chapter button
      final nextButton = find.byIcon(Icons.arrow_forward_ios);
      await tester.tap(nextButton);
      await tester.pumpAndSettle();

      // THEN: It should display chapter 2
      expect(find.textContaining('Génesis 2'), findsAtLeast(1));
      // findRichText: true — verse content is in RichText widgets
      expect(
        find.textContaining('Fueron, pues, acabados', findRichText: true),
        findsOneWidget,
      );

      verify(
        () => mockReaderService.navigateToNextChapter(
          currentBookNumber: 1,
          currentChapter: 1,
          books: any(named: 'books'),
        ),
      ).called(1);
    });

    testWidgets(
      'tapping a downloadable version in the drawer downloads it and '
      'switches the reader to it',
      (WidgetTester tester) async {
        // GIVEN: a remote version not yet downloaded is available
        final remoteVersion = BibleVersion(
          name: 'KJ2000',
          language: 'Español',
          languageCode: 'es',
          assetPath: '',
          dbFileName: 'KJ2000_es.SQLite3',
          isDownloaded: false,
          remoteUrl: 'https://example.com/KJ2000_es.SQLite3.gz',
          disclaimer: 'Public domain — KJ2000',
          service: mockDbService,
        );
        fakeVersionRepository.versionsToReturn = [remoteVersion];

        await pumpBiblePage(tester);
        await tester.pump(const Duration(milliseconds: 50));

        // WHEN: the user opens the drawer
        expect(find.byIcon(Icons.menu), findsOneWidget);
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        expect(find.byType(BibleReaderDrawer), findsOneWidget);

        // THEN: the not-yet-downloaded version is listed with a download icon
        final downloadTileFinder = find.byKey(
          const Key('bible_reader_drawer_downloadable_KJ2000_es.SQLite3'),
        );
        expect(downloadTileFinder, findsOneWidget);
        expect(
          find.descendant(
            of: downloadTileFinder,
            matching: find.byIcon(Icons.file_download_outlined),
          ),
          findsOneWidget,
        );

        // WHEN: the user taps it to download
        await tester.tap(downloadTileFinder);
        await tester.pumpAndSettle();

        // THEN: the reader switches to the newly downloaded version
        expect(find.byType(BibleReaderDrawer), findsNothing);
        // Called twice: once for the version's own service, once for
        // readerService.dbService — see _initializeVersionService.
        verify(
          () => mockDbService.initDb(any(), 'KJ2000_es.SQLite3'),
        ).called(2);

        // AND: reopening the drawer shows KJ2000 as the current selection
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        final currentTile = tester.widget<ListTile>(
          find.byKey(
            const Key('bible_reader_drawer_version_KJ2000_es.SQLite3'),
          ),
        );
        expect((currentTile.leading as Icon).icon, Icons.radio_button_checked);
      },
    );

    testWidgets(
      'tapping the update action on an outdated downloaded version '
      're-downloads it and clears the update badge',
      (WidgetTester tester) async {
        // GIVEN: the already-downloaded RVR1960 has a newer file available
        // per the remote index (hasUpdate: true, matching dbFileName).
        final outdatedRemoteEntry = BibleVersion(
          name: 'Reina Valera 1960 (RVR1960)',
          language: 'Español',
          languageCode: 'es',
          assetPath: '',
          dbFileName: 'RVR1960_es.SQLite3',
          isDownloaded: true,
          remoteUrl: 'https://example.com/RVR1960_es.SQLite3.gz',
          hasUpdate: true,
          remoteHash: 'new-hash',
          service: mockDbService,
        );
        fakeVersionRepository.versionsToReturn = [outdatedRemoteEntry];

        await pumpBiblePage(tester);
        await tester.pump(const Duration(milliseconds: 50));

        // WHEN: the user opens the drawer
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        expect(find.byType(BibleReaderDrawer), findsOneWidget);

        // THEN: the downloaded version shows an update action
        final updateButtonFinder = find.byKey(
          const Key('bible_reader_drawer_update_RVR1960_es.SQLite3'),
        );
        expect(updateButtonFinder, findsOneWidget);

        // WHEN: the user taps it to re-download
        await tester.tap(updateButtonFinder);
        await tester.pumpAndSettle();

        // THEN: the drawer closes and the version is re-initialized
        expect(find.byType(BibleReaderDrawer), findsNothing);
        verify(
          () => mockDbService.initDb(any(), 'RVR1960_es.SQLite3'),
        ).called(greaterThanOrEqualTo(2));
      },
    );

    testWidgets(
      'BibleReaderPage requests remote versions for the content language, '
      'not the device locale',
      (WidgetTester tester) async {
        // GIVEN: BibleReaderPage is loaded with Spanish-language versions
        // (mockVersions is 'es' — see setUp), while the test harness's
        // platform locale defaults to 'en'.
        await pumpBiblePage(tester);

        // THEN: the versions bloc fetched remote versions for 'es' (the
        // language of the content actually being read), not the device
        // locale.
        expect(fakeVersionRepository.lastRequestedLanguageCode, 'es');
      },
    );

    testWidgets(
      'BibleReaderPage jumps to the initialReference verse after loading',
      (WidgetTester tester) async {
        // GIVEN: BibleReaderPage is loaded with an initialReference
        await pumpBiblePage(
          tester,
          initialReference: (bookName: 'GN', chapter: 1, verse: 2),
        );

        // THEN: The verse selector button reflects the referenced verse
        expect(find.text('V. 2'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping the verse note indicator opens the read-only viewer, '
      'and Edit opens the note editor',
      (WidgetTester tester) async {
        // GIVEN: verse 1 already has a saved note
        final note = BibleNote(
          bookName: 'GN',
          chapter: 1,
          startVerse: 1,
          endVerse: 1,
          text: 'My reflection on creation',
          lastModifiedDate: DateTime(2026, 1, 1),
        );
        await pumpBiblePage(tester, notes: [note]);

        // WHEN: user taps the note indicator badge next to verse 1
        await tester.tap(find.byType(BibleVerseNoteIndicator));
        await tester.pumpAndSettle();

        // THEN: the read-only viewer opens with the note text, not the editor
        expect(find.byType(BibleNoteViewer), findsOneWidget);
        expect(find.byType(BibleNoteModal), findsNothing);
        expect(
          find.descendant(
            of: find.byType(BibleNoteViewer),
            matching: find.text('My reflection on creation'),
          ),
          findsOneWidget,
        );

        // WHEN: user taps Edit inside the viewer
        await tester.tap(find.text('notes.edit'));
        await tester.pumpAndSettle();

        // THEN: the editor opens pre-filled with the existing note
        expect(find.byType(BibleNoteModal), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(BibleNoteModal),
            matching: find.text('My reflection on creation'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'tapping the note icon in the verse selection action sheet opens the '
      'read-only viewer when a note already exists',
      (WidgetTester tester) async {
        // GIVEN: verse 1 already has a saved note
        final note = BibleNote(
          bookName: 'GN',
          chapter: 1,
          startVerse: 1,
          endVerse: 1,
          text: 'My reflection on creation',
          lastModifiedDate: DateTime(2026, 1, 1),
        );
        await pumpBiblePage(tester, notes: [note]);

        // WHEN: user taps verse 1 to select it, opening the action sheet
        await tester.tap(
          find.textContaining(
            'En el principio creó Dios',
            findRichText: true,
          ),
        );
        await tester.pumpAndSettle();

        // THEN: the action sheet shows the filled note icon (hasNote: true)
        expect(find.byIcon(Icons.chat_bubble), findsOneWidget);

        // WHEN: user taps the note icon
        await tester.tap(find.byIcon(Icons.chat_bubble));
        await tester.pumpAndSettle();

        // THEN: the read-only viewer opens instead of the editor
        expect(find.byType(BibleNoteViewer), findsOneWidget);
        expect(find.byType(BibleNoteModal), findsNothing);
        expect(
          find.descendant(
            of: find.byType(BibleNoteViewer),
            matching: find.text('My reflection on creation'),
          ),
          findsOneWidget,
        );
      },
    );

    group('KJV/KJ2000 banner visibility', () {
      Future<void> pumpEnglishBiblePage(
        WidgetTester tester, {
        required int totalDevocionalesRead,
      }) async {
        if (ServiceLocator().isRegistered<ISpiritualStatsService>()) {
          ServiceLocator().unregister<ISpiritualStatsService>();
        }
        ServiceLocator().registerSingleton<ISpiritualStatsService>(
          _FakeStatsServiceWithCount(totalDevocionalesRead),
        );

        final englishVersion = BibleVersion(
          name: 'King James Version',
          language: 'English',
          languageCode: 'en',
          assetPath: 'assets/biblia/KJV_en.SQLite3',
          dbFileName: 'KJV_en.SQLite3',
          service: mockDbService,
        );

        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider<ThemeBloc>.value(value: mockThemeBloc),
              BlocProvider<BibleNoteBloc>(
                create: (_) => BibleNoteBloc(
                  bibleNotesRepository: FakeBibleNotesRepository(),
                )..add(LoadBibleNotes()),
              ),
            ],
            child: MaterialApp(
              home: BibleReaderPage(
                versions: [englishVersion],
                readerService: mockReaderService,
                preferencesService: mockPreferencesService,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
      }

      testWidgets(
        'is shown to an existing user (5+ devotionals read) reading '
        'an English version',
        (tester) async {
          await pumpEnglishBiblePage(tester, totalDevocionalesRead: 5);

          expect(find.byType(KjvKj2000Banner), findsOneWidget);
        },
      );

      testWidgets(
        'leaves a gap between the banner card and the selector bar',
        (tester) async {
          await pumpEnglishBiblePage(tester, totalDevocionalesRead: 5);

          final bannerBottom =
              tester.getBottomLeft(find.byType(NoticeBannerCard)).dy;
          final selectorTop =
              tester.getTopLeft(find.byType(BibleReaderSelectorBar)).dy;

          expect(selectorTop - bannerBottom, greaterThanOrEqualTo(8));
        },
      );

      testWidgets(
        'is not shown to a new user (under 5 devotionals read) reading '
        'an English version',
        (tester) async {
          await pumpEnglishBiblePage(tester, totalDevocionalesRead: 0);

          expect(find.byType(KjvKj2000Banner), findsNothing);
        },
      );
    });
  });
}

/// Fake stats service with a settable devotional read count, used to drive
/// the KJV/KJ2000 banner's existing-user gate deterministically.
class _FakeStatsServiceWithCount extends FakeSpiritualStatsService {
  _FakeStatsServiceWithCount(this.totalDevocionalesRead);

  final int totalDevocionalesRead;

  @override
  Future<SpiritualStats> getStats() async =>
      SpiritualStats(totalDevocionalesRead: totalDevocionalesRead);
}
