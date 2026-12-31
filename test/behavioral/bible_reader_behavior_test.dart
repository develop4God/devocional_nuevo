@Tags(['behavioral', 'pages'])
library;

// test/behavioral/bible_reader_behavior_test.dart

import 'dart:async';

import 'package:bible_reader_core/bible_reader_core.dart';
import 'package:devocional_nuevo/blocs/bible_note_bloc.dart';
import 'package:devocional_nuevo/blocs/bible_note_event.dart';
import 'package:devocional_nuevo/blocs/bible_note_state.dart';
import 'package:devocional_nuevo/blocs/theme/theme_bloc.dart';
import 'package:devocional_nuevo/blocs/theme/theme_event.dart';
import 'package:devocional_nuevo/pages/bible_reader_page.dart';
import 'package:devocional_nuevo/services/i_analytics_service.dart';
import 'package:devocional_nuevo/services/localization_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/services/tts/voice_settings_service.dart';
import 'package:devocional_nuevo/widgets/floating_font_control_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_helpers.dart';
import '../helpers/widget_pump_helper.dart';

class MockLocalizationService extends Mock implements LocalizationService {}

class MockFlutterTts extends Mock implements FlutterTts {}

class MockVoiceSettingsService extends Mock implements VoiceSettingsService {}

class MockBibleNoteBloc extends Mock implements BibleNoteBloc {
  @override
  Stream<BibleNoteState> get stream => Stream.value(BibleNoteLoaded(notes: []));
  @override
  BibleNoteState get state => BibleNoteLoaded(notes: []);
  @override
  void add(BibleNoteEvent event) {}
  @override
  Future<void> close() async {}
}

class RecordingAnalyticsService extends FakeAnalyticsService {
  final bibleOpens = <(String?, String?, int?)>[];
  final passageSelects = <(String?, String?, int?)>[];
  final ttsBiblePlays = <(String?, String?, int?)>[];
  int devotionalPlays = 0;

  /// How the Bible log calls should fail, if at all.
  Future<void> Function() result = () async {};

  @override
  Future<void> logBibleOpen({String? translation, String? book, int? chapter}) {
    bibleOpens.add((translation, book, chapter));
    return result();
  }

  @override
  Future<void> logBiblePassageSelect({
    String? translation,
    String? book,
    int? chapter,
  }) {
    passageSelects.add((translation, book, chapter));
    return result();
  }

  @override
  Future<void> logTtsPlay() async => devotionalPlays++;

  @override
  Future<void> logTtsBiblePlay({
    String? translation,
    String? book,
    int? chapter,
  }) {
    ttsBiblePlays.add((translation, book, chapter));
    return result();
  }
}

/// Holds chapter loading open (when [gate] is set) or returns no books.
class ControllableBibleDbService extends FakeBibleDbService {
  Completer<void>? gate;
  bool noBooks = false;

  @override
  Future<List<Map<String, dynamic>>> getAllBooks() async {
    await gate?.future;
    return noBooks ? [] : await super.getAllBooks();
  }
}

/// The same books as [FakeBibleDbService], named the way an English Bible does.
class EnglishNamesBibleDbService extends FakeBibleDbService {
  @override
  Future<List<Map<String, dynamic>>> getAllBooks() async => [
        {'book_number': 470, 'short_name': 'John', 'long_name': 'John'},
        {'book_number': 10, 'short_name': 'Gen', 'long_name': 'Genesis'},
      ];
}

class FakeBibleDbService extends Fake implements BibleDbService {
  @override
  Future<void> initDb(String assetPath, String dbFileName) async {}

  @override
  Future<List<Map<String, dynamic>>> getAllBooks() async => [
        {'book_number': 470, 'short_name': 'Jn', 'long_name': 'Juan'},
        {'book_number': 10, 'short_name': 'Gn', 'long_name': 'Génesis'},
      ];
  @override
  Future<int> getMaxChapter(int bookNumber) async => 21;
  @override
  Future<List<Map<String, dynamic>>> getChapterVerses(
    int bookNumber,
    int chapter,
  ) async =>
      [
        {'verse': 1, 'text': 'Verse 1 text'},
        {'verse': 2, 'text': 'Verse 2 text'},
      ];
  @override
  Future<Map<String, dynamic>?> findBookByName(String name) async => {
        'book_number': 470,
        'short_name': 'Jn',
        'long_name': 'Juan',
      };

  @override
  Future<List<Map<String, dynamic>>> getSectionTitles({
    required int bookNumber,
    required int chapter,
  }) async =>
      [];

  @override
  Future<List<Map<String, dynamic>>> searchVerses(String query) async => [
        {
          'book_number': 10,
          'short_name': 'Gn',
          'long_name': 'Génesis',
          'chapter': 7,
          'verse': 1,
          'text': 'Verse 1 text',
        },
      ];

  @override
  Future<Map<String, dynamic>?> getVerse({
    required int bookNumber,
    required int chapter,
    required int verse,
  }) async =>
      {'verse': verse, 'text': 'Verse $verse text'};
}

void main() {
  late MockLocalizationService mockLocalization;
  late MockFlutterTts mockTts;
  late MockVoiceSettingsService mockVoiceService;
  late ThemeBloc themeBloc;
  late BibleVersion testVersion;
  late BibleVersion otherVersion;
  late BibleReaderService readerService;

  setUpAll(() {
    registerFallbackValue(const Locale('es'));
    registerFallbackValue(FlutterTts());
  });

  setUp(() async {
    await registerTestServicesWithFakes();
    mockLocalization = MockLocalizationService();
    mockTts = MockFlutterTts();
    mockVoiceService = MockVoiceSettingsService();
    themeBloc = ThemeBloc()..add(InitializeThemeDefaults());

    when(() => mockLocalization.translate(any()))
        .thenAnswer((i) => i.positionalArguments[0]);
    when(() => mockLocalization.translate(any(), any()))
        .thenAnswer((i) => i.positionalArguments[0]);

    // TTS mocks
    when(() => mockTts.setStartHandler(any())).thenAnswer((_) async {});
    when(() => mockTts.setCompletionHandler(any())).thenAnswer((_) async {});
    when(() => mockTts.setErrorHandler(any())).thenAnswer((_) async {});
    when(() => mockTts.setProgressHandler(any())).thenAnswer((_) async {});
    when(() => mockTts.setPauseHandler(any())).thenAnswer((_) async {});
    when(() => mockTts.setCancelHandler(any())).thenAnswer((_) async {});
    when(() => mockTts.setLanguage(any())).thenAnswer((_) async => 1);
    when(() => mockTts.setSpeechRate(any())).thenAnswer((_) async => 1);
    when(() => mockTts.setVolume(any())).thenAnswer((_) async => 1);
    when(() => mockTts.setPitch(any())).thenAnswer((_) async => 1);
    when(() => mockTts.stop()).thenAnswer((_) async => 1);
    when(() => mockTts.getVoices).thenAnswer((_) async => []);
    when(() => mockTts.speak(any())).thenAnswer((_) async => 1);
    when(() => mockTts.awaitSpeakCompletion(any())).thenAnswer((_) async => 1);

    // Voice Service mocks
    when(() => mockVoiceService.getSavedSpeechRate())
        .thenAnswer((_) async => 0.5);
    when(() => mockVoiceService.hasUserSavedVoice(any()))
        .thenAnswer((_) async => true);
    when(() => mockVoiceService.loadSavedVoice(any()))
        .thenAnswer((_) async => 'Test Voice');
    when(() => mockVoiceService.applyVoiceToInstance(any(), any()))
        .thenAnswer((_) async {});

    final locator = ServiceLocator();
    locator.unregister<LocalizationService>();
    locator.registerSingleton<LocalizationService>(mockLocalization);
    locator.unregister<VoiceSettingsService>();
    locator.registerSingleton<VoiceSettingsService>(mockVoiceService);

    final fakeDb = FakeBibleDbService();
    readerService = BibleReaderService(
      dbService: fakeDb,
      positionService: BibleReadingPositionService(),
    );

    testVersion = BibleVersion(
      name: 'Reina Valera 1960 (RVR1960)',
      language: 'Español',
      languageCode: 'es',
      assetPath: 'assets/fake.db',
      dbFileName: 'RVR1960_es.SQLite3',
    );
    testVersion.service = fakeDb;

    otherVersion = BibleVersion(
      name: 'King James Version (KJV)',
      language: 'English',
      languageCode: 'en',
      assetPath: 'assets/kjv.db',
      dbFileName: 'KJV_en.SQLite3',
    );
    otherVersion.service = fakeDb;
  });

  Widget createWidgetUnderTest({
    ({String bookName, int chapter, int verse})? initialReference,
    List<BibleVersion>? versions,
    bool logOpen = true,
  }) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ThemeBloc>.value(value: themeBloc),
        BlocProvider<BibleNoteBloc>(create: (_) => MockBibleNoteBloc()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: DefaultAssetBundle(
          bundle: TestAssetBundle(),
          child: BibleReaderPage(
            versions: versions ?? [testVersion, otherVersion],
            readerService: readerService,
            flutterTts: mockTts,
            initialReference: initialReference,
            logOpen: logOpen,
          ),
        ),
      ),
    );
  }

  Future<void> waitForReader(WidgetTester tester) async {
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final richTextFinder = find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('Verse 1 text'),
      );
      if (tester.any(richTextFinder)) {
        return;
      }
    }
  }

  testWidgets('BibleReaderPage navigates to initialReference on load', (
    tester,
  ) async {
    await tester.pumpWidget(
      createWidgetUnderTest(
        initialReference: (bookName: 'Jn', chapter: 3, verse: 16),
      ),
    );

    await waitForReader(tester);

    expect(find.textContaining('Juan'), findsWidgets);
    expect(find.textContaining('3'), findsWidgets);

    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('BibleReaderPage toggles font controls overlay', (tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await waitForReader(tester);

    final appBar = find.byType(AppBar);
    final actions = find.descendant(
      of: appBar,
      matching: find.byType(IconButton),
    );

    await tester.tap(actions.at(1));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(FloatingFontControlButtons), findsOneWidget);
    expect(find.byKey(FloatingFontControlButtons.decreaseButtonKey),
        findsOneWidget);
    expect(find.byKey(FloatingFontControlButtons.increaseButtonKey),
        findsOneWidget);

    await tester.tap(find.descendant(
      of: find.byType(FloatingFontControlButtons),
      matching: find.byIcon(Icons.close),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(FloatingFontControlButtons), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('BibleReaderPage shows book selector dialog', (tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await waitForReader(tester);

    final juanText = find.textContaining('Juan');
    expect(juanText, findsWidgets);

    await tester.tap(juanText.first);
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('bible.search_book'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('BibleReaderPage shows search overlay', (tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await waitForReader(tester);

    final appBar = find.byType(AppBar);
    final actions = find.descendant(
      of: appBar,
      matching: find.byType(IconButton),
    );

    await tester.tap(actions.at(0)); // Search
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(TextField), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets(
    'BibleReaderPage workflow: TTS play from bottom bar triggers miniplayer',
    (tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await waitForReader(tester);

      final playBtn = find.byIcon(Icons.play_arrow);
      expect(playBtn, findsWidgets);

      await tester.tap(playBtn.last);

      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (tester.any(find.byIcon(Icons.pause))) break;
      }

      expect(find.byIcon(Icons.pause), findsWidgets);

      await tester.pump(const Duration(milliseconds: 500));
    },
  );

  testWidgets('BibleReaderPage workflow: Next/Previous chapter', (
    tester,
  ) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await waitForReader(tester);

    expect(find.text('Juan 1'), findsWidgets);

    final nextBtn = find.byTooltip('bible.next_chapter');
    await tester.tap(nextBtn);
    await tester.pump(const Duration(milliseconds: 500));
    await waitForReader(tester);

    expect(find.text('Juan 2'), findsWidgets);
    expect(find.text('Juan 1'), findsNothing);

    final prevBtn = find.byTooltip('bible.previous_chapter');
    await tester.tap(prevBtn);
    await tester.pump(const Duration(milliseconds: 500));
    await waitForReader(tester);

    expect(find.text('Juan 1'), findsWidgets);
    expect(find.text('Juan 2'), findsNothing);
  });

  group('Bible analytics', () {
    late RecordingAnalyticsService analytics;

    setUp(() {
      analytics = RecordingAnalyticsService();
      final locator = ServiceLocator();
      locator.unregister<IAnalyticsService>();
      locator.registerSingleton<IAnalyticsService>(analytics);
      when(() => mockTts.pause()).thenAnswer((_) async => 1);
      when(() => mockVoiceService.setUserSavedVoice(any()))
          .thenAnswer((_) async {});
    });

    Future<void> settle(WidgetTester tester) async {
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> openReader(
      WidgetTester tester, {
      ({String bookName, int chapter, int verse})? initialReference,
    }) async {
      await tester.pumpWidget(createWidgetUnderTest(
        versions: [testVersion],
        initialReference: initialReference,
      ));
      await waitForReader(tester);
      await settle(tester);
    }

    Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await settle(tester);
    }

    testWidgets('logs bible_open without the default page nobody chose', (
      tester,
    ) async {
      await openReader(tester);
      // The default page is now the saved position; it is still nobody's pick.
      await tester.pumpWidget(const SizedBox());
      await openReader(tester);

      expect(analytics.bibleOpens, [
        ('RVR1960_es', null, null),
        ('RVR1960_es', null, null),
      ]);
      expect(analytics.passageSelects, isEmpty);
    });

    testWidgets('logs bible_open with the position the user left off at', (
      tester,
    ) async {
      await openReader(tester);
      await tapAndSettle(tester, find.byTooltip('bible.next_chapter'));
      analytics.bibleOpens.clear();

      await tester.pumpWidget(const SizedBox());
      await openReader(tester);

      expect(analytics.bibleOpens, [('RVR1960_es', '470', 2)]);
    });

    testWidgets('logs bible_open with a book left at its first chapter', (
      tester,
    ) async {
      await openReader(tester);
      await tapAndSettle(tester, find.text('Juan').first);
      await tapAndSettle(tester, find.text('Génesis').last);
      analytics.bibleOpens.clear();

      await tester.pumpWidget(const SizedBox());
      await openReader(tester);

      expect(analytics.bibleOpens, [('RVR1960_es', '10', 1)]);
    });

    testWidgets('logs bible_open with the default page when a note asks for it',
        (tester) async {
      await openReader(
        tester,
        initialReference: (bookName: 'Jn', chapter: 1, verse: 2),
      );

      expect(analytics.bibleOpens, [('RVR1960_es', '470', 1)]);
    });

    testWidgets('logs bible_open without a page when the note is not found', (
      tester,
    ) async {
      await openReader(
        tester,
        initialReference: (bookName: 'Unknown', chapter: 1, verse: 1),
      );

      expect(analytics.bibleOpens, [('RVR1960_es', null, null)]);
    });

    testWidgets('logs the book, then the chapter, that the user picks', (
      tester,
    ) async {
      await openReader(tester);

      await tapAndSettle(tester, find.text('Juan').first);
      await tapAndSettle(tester, find.text('Génesis').last);
      expect(analytics.passageSelects, [('RVR1960_es', '10', null)]);

      await tapAndSettle(tester, find.byIcon(Icons.format_list_numbered).first);
      await tapAndSettle(tester, find.text('5'));
      expect(analytics.passageSelects, [
        ('RVR1960_es', '10', null),
        ('RVR1960_es', '10', 5),
      ]);
      expect(find.text('Génesis 5'), findsWidgets);
    });

    testWidgets('logs the passage of a tapped search result', (tester) async {
      await openReader(tester);

      await tapAndSettle(tester, find.byIcon(Icons.search));
      await tester.enterText(find.byType(TextField), 'verse');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      await tapAndSettle(tester, find.text('Génesis 7:1'));

      expect(analytics.passageSelects, [('RVR1960_es', '10', 7)]);
    });

    testWidgets('logs each reference typed in the search, not a closed search',
        (
      tester,
    ) async {
      await openReader(tester);

      await tapAndSettle(tester, find.byIcon(Icons.search));
      await tapAndSettle(tester, find.byTooltip('bible.close'));
      expect(analytics.passageSelects, isEmpty);

      await tapAndSettle(tester, find.byIcon(Icons.search));
      for (final reference in ['Juan 4', 'Juan 1']) {
        await tester.enterText(find.byType(TextField), reference);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
      }
      await tapAndSettle(tester, find.byTooltip('bible.close'));

      expect(analytics.passageSelects, [
        ('RVR1960_es', '470', 4),
        ('RVR1960_es', '470', 1),
      ]);
    });

    testWidgets('does not log a pick when the search opens before the reader', (
      tester,
    ) async {
      final db = ControllableBibleDbService()..gate = Completer<void>();
      testVersion.service = db;
      await tester.pumpWidget(createWidgetUnderTest(versions: [testVersion]));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pump(const Duration(milliseconds: 300));
      db.gate!.complete();
      await settle(tester);
      await tapAndSettle(tester, find.byTooltip('bible.close'));

      expect(find.text('Juan 1'), findsWidgets);
      expect(analytics.passageSelects, isEmpty);
    });

    testWidgets('does not log a pick when paging to the next chapter', (
      tester,
    ) async {
      await openReader(tester);

      await tapAndSettle(tester, find.byTooltip('bible.next_chapter'));

      expect(find.text('Juan 2'), findsWidgets);
      expect(analytics.passageSelects, isEmpty);
    });

    testWidgets('logs the same book value whatever the Bible calls the book', (
      tester,
    ) async {
      otherVersion.service = EnglishNamesBibleDbService();

      for (final (version, bookName) in [
        (testVersion, 'Jn'),
        (otherVersion, 'John'),
      ]) {
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(createWidgetUnderTest(
          versions: [version],
          initialReference: (bookName: bookName, chapter: 3, verse: 1),
        ));
        await waitForReader(tester);
        await settle(tester);
        await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      }

      expect(analytics.bibleOpens,
          [('RVR1960_es', '470', 3), ('KJV_en', '470', 3)]);
      expect(analytics.ttsBiblePlays, analytics.bibleOpens);
    });

    testWidgets('logs bible_open with the initialReference destination', (
      tester,
    ) async {
      await openReader(
        tester,
        initialReference: (bookName: 'Jn', chapter: 3, verse: 2),
      );

      expect(analytics.bibleOpens, [('RVR1960_es', '470', 3)]);
    });

    testWidgets('does not log bible_open again on chapter change or rebuild', (
      tester,
    ) async {
      await openReader(tester);

      await tapAndSettle(tester, find.byTooltip('bible.next_chapter'));
      await openReader(tester);

      expect(find.text('Juan 2'), findsWidgets);
      expect(analytics.bibleOpens, hasLength(1));
    });

    testWidgets('skips bible_open when disposed before loading ends', (
      tester,
    ) async {
      final db = ControllableBibleDbService()..gate = Completer<void>();
      testVersion.service = db;
      await tester.pumpWidget(createWidgetUnderTest(versions: [testVersion]));
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      db.gate!.complete();
      await settle(tester);

      expect(analytics.bibleOpens, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('logs bible_open without book data when there are no books', (
      tester,
    ) async {
      testVersion.service = ControllableBibleDbService()..noBooks = true;

      await openReader(tester);

      expect(analytics.bibleOpens, [('RVR1960_es', null, null)]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('logs tts_bible_play on start and resume, not on pause', (
      tester,
    ) async {
      await openReader(tester);

      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      expect(analytics.ttsBiblePlays, [('RVR1960_es', '470', 1)]);

      await tapAndSettle(tester, find.byIcon(Icons.pause_rounded));
      expect(analytics.ttsBiblePlays, hasLength(1));

      await tapAndSettle(tester, find.byIcon(Icons.play_arrow_rounded));
      expect(analytics.ttsBiblePlays, [
        ('RVR1960_es', '470', 1),
        ('RVR1960_es', '470', 1),
      ]);
    });

    testWidgets('logs tts_bible_play only after the voice dialog continues', (
      tester,
    ) async {
      when(() => mockVoiceService.hasUserSavedVoice(any()))
          .thenAnswer((_) async => false);
      await openReader(tester);

      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      expect(analytics.ttsBiblePlays, isEmpty);

      await tapAndSettle(tester, find.text('app.skip'));
      expect(analytics.ttsBiblePlays, [('RVR1960_es', '470', 1)]);
    });

    testWidgets('does not log bible_open when the visit is already logged', (
      tester,
    ) async {
      await tester.pumpWidget(
        createWidgetUnderTest(versions: [testVersion], logOpen: false),
      );
      await waitForReader(tester);
      await settle(tester);

      expect(analytics.bibleOpens, isEmpty);
    });

    testWidgets('logs the loaded passage when resuming after navigating away', (
      tester,
    ) async {
      await openReader(tester);
      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      await tapAndSettle(tester, find.byIcon(Icons.pause_rounded));
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      await tapAndSettle(tester, find.text('Juan').first);
      await tapAndSettle(tester, find.text('Génesis').last);
      expect(find.text('Génesis 1'), findsWidgets);

      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);

      expect(analytics.ttsBiblePlays, [
        ('RVR1960_es', '470', 1),
        ('RVR1960_es', '470', 1),
      ]);
    });

    testWidgets('logs a quick double tap on play once', (tester) async {
      final gate = Completer<bool>();
      when(() => mockVoiceService.hasUserSavedVoice(any()))
          .thenAnswer((_) => gate.future);
      await openReader(tester);
      final play = find.byIcon(Icons.play_arrow).last;

      // Both taps land before the first one reaches play().
      await tester.tap(play);
      await tester.tap(play);
      gate.complete(true);
      await settle(tester);

      expect(analytics.ttsBiblePlays, hasLength(1));
    });

    // The next two tests hold play() at its first engine call: it has accepted
    // the first tap but has not reached the loading state yet.
    testWidgets('logs once when the page is tapped again as play() starts', (
      tester,
    ) async {
      await openReader(tester);
      final gate = Completer<dynamic>();
      when(() => mockTts.awaitSpeakCompletion(any()))
          .thenAnswer((_) => gate.future);

      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      gate.complete(1);
      await settle(tester);

      expect(analytics.ttsBiblePlays, hasLength(1));
    });

    testWidgets('logs a quick double tap on the miniplayer once', (
      tester,
    ) async {
      await openReader(tester);
      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      await tapAndSettle(tester, find.byIcon(Icons.pause_rounded));
      analytics.ttsBiblePlays.clear();
      final gate = Completer<dynamic>();
      when(() => mockTts.awaitSpeakCompletion(any()))
          .thenAnswer((_) => gate.future);

      await tapAndSettle(tester, find.byIcon(Icons.play_arrow_rounded));
      await tapAndSettle(tester, find.byIcon(Icons.play_arrow_rounded));
      gate.complete(1);
      await settle(tester);

      expect(analytics.ttsBiblePlays, hasLength(1));
    });

    testWidgets('does not count Bible audio as a devotional play', (
      tester,
    ) async {
      await openReader(tester);

      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      await tapAndSettle(tester, find.byIcon(Icons.pause_rounded));
      await tapAndSettle(tester, find.byIcon(Icons.play_arrow_rounded));

      expect(analytics.ttsBiblePlays, hasLength(2));
      expect(analytics.devotionalPlays, 0);
    });

    // The two unmount tests resume from pause: a first play would hit the
    // disposed controller in setText before reaching the log.
    Future<void> playThenPause(WidgetTester tester) async {
      await openReader(tester);
      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      await tapAndSettle(tester, find.byIcon(Icons.pause_rounded));
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      analytics.ttsBiblePlays.clear();
      // Pre-existing: play() still runs after unmount and would write to a
      // disposed notifier. Hold it at its first await.
      when(() => mockVoiceService.getSavedSpeechRate())
          .thenAnswer((_) => Completer<double>().future);
    }

    testWidgets('does not log play when unmounted while loading the voice', (
      tester,
    ) async {
      await playThenPause(tester);
      final gate = Completer<String>();
      when(() => mockVoiceService.loadSavedVoice(any()))
          .thenAnswer((_) => gate.future);
      await tester.tap(find.byIcon(Icons.play_arrow).last);
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      gate.complete('Test Voice');
      await settle(tester);

      expect(analytics.ttsBiblePlays, isEmpty);
    });

    testWidgets('does not log play when unmounted after the voice dialog', (
      tester,
    ) async {
      await playThenPause(tester);
      final gate = Completer<void>();
      when(() => mockVoiceService.hasUserSavedVoice(any()))
          .thenAnswer((_) async => false);
      when(() => mockVoiceService.setUserSavedVoice(any()))
          .thenAnswer((_) => gate.future);
      await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);
      await tapAndSettle(tester, find.text('app.skip'));

      await tester.pumpWidget(const SizedBox());
      gate.complete();
      await settle(tester);

      expect(analytics.ttsBiblePlays, isEmpty);
    });

    for (final (name, failure) in <(String, Future<void> Function())>[
      ('throws', () => throw StateError('analytics down')),
      ('fails asynchronously', () => Future.error(StateError('analytics'))),
    ]) {
      testWidgets('picking and playing work when analytics $name', (
        tester,
      ) async {
        analytics.result = failure;
        await openReader(tester);

        await tapAndSettle(tester, find.byTooltip('bible.next_chapter'));
        await tapAndSettle(tester, find.text('Juan').first);
        await tapAndSettle(tester, find.text('Génesis').last);
        expect(find.text('Génesis 1'), findsWidgets);
        expect(analytics.passageSelects, hasLength(1));

        await tapAndSettle(tester, find.byIcon(Icons.play_arrow).last);

        expect(analytics.ttsBiblePlays, hasLength(1));
        verify(() => mockTts.speak(any())).called(greaterThan(0));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
