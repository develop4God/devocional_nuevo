@Tags(['behavioral', 'pages'])
library;

import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:bible_reader_core/bible_reader_core.dart';
import 'package:devocional_nuevo/blocs/bible_note_bloc.dart';
import 'package:devocional_nuevo/blocs/bible_note_state.dart';
import 'package:devocional_nuevo/blocs/theme/theme_bloc.dart';
import 'package:devocional_nuevo/blocs/theme/theme_event.dart';
import 'package:devocional_nuevo/controllers/tts_audio_controller.dart';
import 'package:devocional_nuevo/pages/bible_reader_page.dart';
import 'package:devocional_nuevo/services/i_tts_media_session.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/services/tts_media_handler.dart';
import 'package:devocional_nuevo/widgets/tts_miniplayer_modal.dart';
import 'package:devocional_nuevo/widgets/voice_selector_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_helpers.dart';
import '../helpers/widget_pump_helper.dart';

class _FakeBibleNoteBloc extends Fake implements BibleNoteBloc {
  @override
  Stream<BibleNoteState> get stream => const Stream.empty();
  @override
  BibleNoteState get state => BibleNoteLoaded(notes: []);
  @override
  Future<void> close() async {}
}

/// Two books of three chapters. The text names its book and chapter.
class _FakeBibleDbService extends Fake implements BibleDbService {
  int versesPerChapter = 2;
  Completer<void>? chapterGate;

  @override
  Future<void> initDb(String assetPath, String dbFileName) async {}
  @override
  Future<List<Map<String, dynamic>>> getAllBooks() async => [
        {'book_number': 500, 'short_name': 'Jn', 'long_name': 'Juan'},
        {'book_number': 510, 'short_name': 'Hch', 'long_name': 'Hechos'},
      ];
  @override
  Future<int> getMaxChapter(int bookNumber) async => 3;
  @override
  Future<List<Map<String, dynamic>>> getChapterVerses(
    int bookNumber,
    int chapter,
  ) async {
    await chapterGate?.future;
    return [
      for (var verse = 1; verse <= versesPerChapter; verse++)
        {'verse': verse, 'text': 'Texto $bookNumber-$chapter'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getSectionTitles({
    required int bookNumber,
    required int chapter,
  }) async =>
      [];
}

/// The phone's voice engine, reached through the real flutter_tts channel, so
/// its events only arrive at the instance that owns the channel.
class _FakeEngine {
  final spoken = <String>[];
  bool _awaitCompletion = false;
  Completer<int>? _utterance;

  /// Hold the engine's answer to a stop or an awaitSpeakCompletion request.
  Completer<void>? stopGate;
  Completer<void>? awaitGate;

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'awaitSpeakCompletion':
        await awaitGate?.future;
        _awaitCompletion = call.arguments as bool;
        return 1;
      case 'speak':
        final arguments = call.arguments;
        spoken.add(
          arguments is Map ? arguments['text'] as String : arguments as String,
        );
        if (!_awaitCompletion) return 1;
        return (_utterance = Completer<int>()).future;
      case 'stop':
      case 'pause':
        await stopGate?.future;
        release(0);
        return 1;
      case 'getVoices':
        return [
          {'name': 'voz-es', 'locale': 'es-ES'},
        ];
      default:
        return 1;
    }
  }

  Future<void> send(String event, [Object? arguments]) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'flutter_tts',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(event, arguments),
        ),
        (_) {},
      );

  /// The voice reaches the end of what it was given. The plugin returns from
  /// speak() first and sends the event after.
  Future<void> finish() async {
    release(1);
    for (var i = 0; i < 20; i++) {
      await null;
    }
    await send('speak.onComplete');
  }

  void release(int result) {
    _utterance?.complete(result);
    _utterance = null;
  }
}

void main() {
  const channel = MethodChannel('flutter_tts');
  late _FakeEngine engine;
  late _FakeBibleDbService db;
  late ThemeBloc themeBloc;

  setUp(() async {
    await registerTestServicesWithFakes();
    // A listener who already chose a voice: pressing play then loads it through
    // the voice service, whose own FlutterTts takes over the engine's events.
    SharedPreferences.setMockInitialValues({
      'tts_voice_es': 'voz-es (es-ES)',
      'tts_voice_user_saved_es': true,
    });
    engine = _FakeEngine();
    db = _FakeBibleDbService();
    themeBloc = ThemeBloc()..add(InitializeThemeDefaults());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, engine.handle);
  });

  tearDown(() async {
    await themeBloc.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openReader(WidgetTester tester, {int chapter = 1}) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<ThemeBloc>.value(value: themeBloc),
          BlocProvider<BibleNoteBloc>(create: (_) => _FakeBibleNoteBloc()),
        ],
        child: MaterialApp(
          home: DefaultAssetBundle(
            bundle: TestAssetBundle(),
            child: BibleReaderPage(
              key: UniqueKey(),
              versions: [
                BibleVersion(
                  name: 'RVR1960',
                  language: 'Español',
                  languageCode: 'es',
                  assetPath: 'assets/fake.db',
                  dbFileName: 'fake.db',
                )..service = db,
              ],
              readerService: BibleReaderService(
                dbService: db,
                positionService: BibleReadingPositionService(),
              ),
              initialReference: (bookName: 'Jn', chapter: chapter, verse: 1),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> pressPlay(WidgetTester tester) async {
    await tap(tester, find.byIcon(Icons.play_arrow));
    await engine.send('speak.onStart');
    await settle(tester);
  }

  Future<void> finishChapter(WidgetTester tester) async {
    await engine.finish();
    await settle(tester);
  }

  final miniplayer = find.byType(TtsMiniplayerModal);

  testWidgets('reads the next chapter when one ends', (tester) async {
    await openReader(tester);
    await pressPlay(tester);
    expect(engine.spoken, hasLength(1));
    expect(engine.spoken.last, contains('500-1'));

    await finishChapter(tester);

    expect(engine.spoken, hasLength(2));
    expect(engine.spoken.last, contains('500-2'));
    expect(find.text('Juan 2'), findsWidgets);
    expect(miniplayer, findsOneWidget);

    await engine.send('speak.onStart');
    await finishChapter(tester);
    expect(engine.spoken.last, contains('500-3'));
  });

  testWidgets('waits for a slow voice instead of cutting off the chapter', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);

    // Far past the estimated length of this short chapter.
    await tester.pump(const Duration(minutes: 2));
    await settle(tester);
    expect(engine.spoken, hasLength(1));
    expect(miniplayer, findsOneWidget);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

    await finishChapter(tester);
    expect(engine.spoken.last, contains('500-2'));
  });

  for (final eventFirst in [false, true]) {
    testWidgets(
        'continues after a chapter read in several parts '
        '(${eventFirst ? 'event' : 'result'} first)', (tester) async {
      db.versesPerChapter = 400; // over the engine's limit for one request
      await openReader(tester);
      await pressPlay(tester);

      var parts = 0;
      while (
          engine.spoken.every((text) => text.contains('500-1')) && parts < 10) {
        parts++;
        if (eventFirst) {
          await engine.send('speak.onComplete');
          await settle(tester);
          engine.release(1);
          await settle(tester);
        } else {
          await finishChapter(tester);
        }
        // The voice starts on what it was given next.
        await engine.send('speak.onStart');
      }

      expect(parts, inInclusiveRange(2, 9));
      expect(engine.spoken.last, contains('500-2'));
      await tap(tester, find.byIcon(Icons.stop_rounded));
    });
  }

  testWidgets('keeps the player open until the last part of a book is read', (
    tester,
  ) async {
    db.versesPerChapter = 400;
    await openReader(tester, chapter: 3);
    await pressPlay(tester);
    final chapterLength = 400 * 'Texto 500-3 '.length;

    while (engine.spoken.join(' ').length < chapterLength) {
      expect(miniplayer, findsOneWidget);
      await finishChapter(tester);
    }
    expect(engine.spoken.length, greaterThan(1));
    expect(miniplayer, findsOneWidget);

    await finishChapter(tester);
    expect(miniplayer, findsNothing);
  });

  testWidgets('sliding to the end goes on to the next chapter', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);

    await tester.drag(find.byType(Slider), const Offset(600, 0));
    await settle(tester);

    expect(engine.spoken, hasLength(2));
    expect(engine.spoken.last, contains('500-2'));
  });

  testWidgets('still continues after the voice picker was only looked at', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    await tap(tester, find.byIcon(Icons.person_outline));
    expect(find.byType(VoiceSelectorDialog), findsOneWidget);
    await tester.tapAt(const Offset(200, 5));
    await settle(tester);
    expect(find.byType(VoiceSelectorDialog), findsNothing);

    await tap(tester, find.byIcon(Icons.play_arrow_rounded));
    await finishChapter(tester);

    expect(engine.spoken.last, contains('500-2'));
  });

  testWidgets('waits while the voice picker is opened between chapters', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    db.chapterGate = Completer();
    await finishChapter(tester);
    await tap(tester, find.byIcon(Icons.person_outline));
    db.chapterGate!.complete();
    await settle(tester);
    expect(engine.spoken, hasLength(1));

    await tester.tapAt(const Offset(200, 5));
    await settle(tester);
    await tap(tester, find.byIcon(Icons.play_arrow_rounded));
    expect(engine.spoken, hasLength(2));
    expect(engine.spoken.last, contains('500-2'));
  });

  testWidgets('continues for someone who skips choosing a voice', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await openReader(tester);
    // Another part of the app takes the engine's events.
    FlutterTts();
    await tap(tester, find.byIcon(Icons.play_arrow));
    await tap(tester, find.text('app.skip'));
    expect(engine.spoken, hasLength(1));

    await finishChapter(tester);

    expect(engine.spoken.last, contains('500-2'));
  });

  testWidgets('resumes a slow chapter at the word where it was paused', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    await tester.pump(const Duration(minutes: 2));
    final start = engine.spoken.single.lastIndexOf('Texto');
    await engine.send('speak.onProgress', {
      'text': engine.spoken.single,
      'start': '$start',
      'end': '${start + 5}',
      'word': 'Texto',
    });

    await tap(tester, find.byIcon(Icons.pause_rounded));
    await tap(tester, find.byIcon(Icons.play_arrow_rounded));

    expect(engine.spoken.last, 'Texto 500-1');
  });

  testWidgets('stops and closes the player at the end of the book', (
    tester,
  ) async {
    await openReader(tester, chapter: 3);
    await pressPlay(tester);
    await finishChapter(tester);

    expect(engine.spoken, hasLength(1));
    expect(find.text('Juan 3'), findsWidgets);
    expect(miniplayer, findsNothing);
    expect(find.byType(BibleReaderPage), findsOneWidget);
  });

  Future<void> pauseAndDrag(WidgetTester tester, List<double> offsets) async {
    await tap(tester, find.byIcon(Icons.pause_rounded));
    for (final dx in offsets) {
      await tester.drag(find.byType(Slider), Offset(dx, 0));
      await settle(tester);
    }
    await tap(tester, find.byIcon(Icons.play_arrow_rounded));
  }

  testWidgets('play after dragging to the end while paused goes on', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);

    await pauseAndDrag(tester, [600]);

    expect(engine.spoken, hasLength(2));
    expect(engine.spoken.last, contains('500-2'));
    expect(miniplayer, findsOneWidget);
  });

  testWidgets('dragging back from the end stays in the chapter',
      (tester) async {
    await openReader(tester);
    await pressPlay(tester);

    await pauseAndDrag(tester, [600, -600]);

    expect(engine.spoken, hasLength(2));
    expect(engine.spoken.last, contains('500-1'));
  });

  testWidgets('play after dragging to the end of the last chapter closes', (
    tester,
  ) async {
    await openReader(tester, chapter: 3);
    await pressPlay(tester);

    await pauseAndDrag(tester, [600]);

    expect(engine.spoken, hasLength(1));
    expect(miniplayer, findsNothing);
  });

  testWidgets('a second drag during the restart moves the voice too', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    engine.awaitGate = Completer();

    await tester.drag(find.byType(Slider), const Offset(20, 0));
    await settle(tester);
    await tester.drag(find.byType(Slider), const Offset(600, 0));
    await settle(tester);
    engine.awaitGate!.complete();
    await settle(tester);

    expect(engine.spoken.last, contains('500-2'));
  });

  testWidgets('does not change chapter under an open dialog', (tester) async {
    await openReader(tester);
    await pressPlay(tester);
    await tap(tester, find.byIcon(Icons.expand_circle_down_outlined));
    expect(miniplayer, findsNothing);
    await tap(tester, find.byIcon(Icons.search));
    expect(find.byType(TextField), findsOneWidget);

    await finishChapter(tester);

    expect(engine.spoken, hasLength(1));
    expect(find.text('Juan 2'), findsNothing);
  });

  testWidgets('a drag while a resume is loading moves the voice', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    await tap(tester, find.byIcon(Icons.pause_rounded));
    engine.awaitGate = Completer();
    await tap(tester, find.byIcon(Icons.play_arrow_rounded));

    await tester.drag(find.byType(Slider), const Offset(600, 0));
    await settle(tester);
    engine.awaitGate!.complete();
    await settle(tester);

    expect(engine.spoken.last, contains('500-2'));
  });

  testWidgets('a screen over the player stops continuing and stays open', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    unawaited(
      Navigator.of(tester.element(find.byType(BibleReaderPage))).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('over the player')),
        ),
      ),
    );
    await settle(tester);

    await finishChapter(tester);

    expect(engine.spoken, hasLength(1));
    expect(find.text('over the player'), findsOneWidget);
    expect(
      find.byType(TtsMiniplayerModal, skipOffstage: false),
      findsNothing,
    );
  });

  testWidgets('every control of the player fits without scrolling', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);

    final sheet = tester.getRect(miniplayer);
    final stop = tester.getRect(find.byIcon(Icons.stop_rounded));
    expect(stop.bottom, lessThanOrEqualTo(sheet.bottom));
  });

  testWidgets('pausing, stopping or an engine error starts nothing', (
    tester,
  ) async {
    await openReader(tester);

    await pressPlay(tester);
    await tap(tester, find.byIcon(Icons.pause_rounded));
    expect(engine.spoken, hasLength(1));

    await tap(tester, find.byIcon(Icons.stop_rounded));
    await engine.send('speak.onCancel');
    await settle(tester);
    expect(engine.spoken, hasLength(1));

    await pressPlay(tester);
    await engine.send('speak.onError', 'network');
    await settle(tester);
    expect(engine.spoken, hasLength(2));
    expect(find.text('Juan 1'), findsWidgets);
  });

  testWidgets('stop wins while the next chapter is loading', (tester) async {
    await openReader(tester);
    await pressPlay(tester);
    db.chapterGate = Completer();
    await finishChapter(tester);

    await tap(tester, find.byIcon(Icons.stop_rounded));
    db.chapterGate!.complete();
    await settle(tester);

    expect(engine.spoken, hasLength(1));
    expect(miniplayer, findsNothing);
  });

  testWidgets('a stop still under way wins over the automatic start', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    db.chapterGate = Completer();
    await finishChapter(tester);

    engine.stopGate = Completer();
    await tap(tester, find.byIcon(Icons.stop_rounded));
    db.chapterGate!.complete();
    // The next chapter's play() is under way when the engine answers.
    engine.awaitGate = Completer();
    await tester.pump(const Duration(milliseconds: 100));
    engine.stopGate!.complete();
    engine.stopGate = null;
    await tester.pump(const Duration(milliseconds: 100));
    engine.awaitGate!.complete();
    await settle(tester);

    expect(engine.spoken, hasLength(1));
  });

  testWidgets('leaves the reader alone when they moved to another chapter', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    await tap(tester, find.byIcon(Icons.expand_circle_down_outlined));
    await tap(tester, find.text('C. 1'));
    await tap(
      tester,
      find.descendant(of: find.byType(Dialog), matching: find.text('2')),
    );

    await finishChapter(tester);

    expect(engine.spoken, hasLength(1));
    expect(find.text('Juan 2'), findsWidgets);
  });

  testWidgets('does not reopen a player that was swiped away', (tester) async {
    await openReader(tester);
    await pressPlay(tester);
    await tap(tester, find.byIcon(Icons.expand_circle_down_outlined));
    expect(miniplayer, findsNothing);

    await finishChapter(tester);
    await engine.send('speak.onStart');
    await settle(tester);

    expect(engine.spoken.last, contains('500-2'));
    expect(miniplayer, findsNothing);

    // Resuming by hand shows the player again.
    await tap(tester, find.byIcon(Icons.pause));
    await tap(tester, find.byIcon(Icons.play_arrow));
    expect(miniplayer, findsOneWidget);
  });

  testWidgets('keeps the verse selection when its actions are open', (
    tester,
  ) async {
    await openReader(tester);
    await pressPlay(tester);
    await tap(tester, find.byIcon(Icons.expand_circle_down_outlined));
    await tap(
        tester, find.textContaining('Texto 500-1', findRichText: true).first);

    await finishChapter(tester);

    expect(engine.spoken, hasLength(1));
    expect(find.text('Juan 1'), findsWidgets);
  });

  testWidgets('leaves no timer behind when left during a long chapter', (
    tester,
  ) async {
    db.versesPerChapter = 400;
    await openReader(tester);
    await pressPlay(tester);

    // The test fails by itself if a timer is still pending at its end.
    await tester.pumpWidget(const SizedBox());
    await settle(tester);

    expect(engine.spoken, hasLength(1));
  });

  testWidgets('starts nothing after the page is left', (tester) async {
    await openReader(tester);
    await pressPlay(tester);
    db.chapterGate = Completer();
    await finishChapter(tester);

    await tester.pumpWidget(const SizedBox());
    db.chapterGate!.complete();
    await settle(tester);

    expect(engine.spoken, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  group('media controls', () {
    TtsMediaHandler media() =>
        getService<ITtsMediaSession>() as TtsMediaHandler;

    testWidgets('leaving the app keeps reading and shows the chapter', (
      tester,
    ) async {
      await openReader(tester);
      await pressPlay(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);

      expect(media().playbackState.value.playing, isTrue);
      expect(media().mediaItem.value!.title, 'Juan 1');
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('follow the next chapter without being torn down', (
      tester,
    ) async {
      await openReader(tester);
      await pressPlay(tester);
      final states = <AudioProcessingState>[];
      final subscription = media()
          .playbackState
          .listen((state) => states.add(state.processingState));

      await finishChapter(tester);

      expect(states, isNot(contains(AudioProcessingState.idle)));
      expect(media().mediaItem.value!.title, 'Juan 2');
      unawaited(subscription.cancel());
    });

    testWidgets('go on to the next chapter while the app is away', (
      tester,
    ) async {
      await openReader(tester);
      await pressPlay(tester);
      for (final lifecycle in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(lifecycle);
      }
      await settle(tester);
      final states = <AudioProcessingState>[];
      final subscription = media()
          .playbackState
          .listen((state) => states.add(state.processingState));

      await finishChapter(tester);

      expect(engine.spoken.last, contains('500-2'));
      expect(media().mediaItem.value!.title, 'Juan 2');
      expect(states, isNot(contains(AudioProcessingState.idle)));
      unawaited(subscription.cancel());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('are cleared after the last chapter of a book', (tester) async {
      await openReader(tester, chapter: 3);
      await pressPlay(tester);

      await finishChapter(tester);

      expect(
        media().playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });

    testWidgets('are cleared when the engine never reports the end', (
      tester,
    ) async {
      await openReader(tester);
      await pressPlay(tester);

      await tester.pump(TtsAudioController.minLostEndLimit);
      await settle(tester);

      expect(
        media().playbackState.value.processingState,
        AudioProcessingState.idle,
      );
      expect(miniplayer, findsNothing);
      // A silent engine must not go through the whole book.
      expect(engine.spoken, hasLength(1));

      await pressPlay(tester);
      await finishChapter(tester);
      expect(engine.spoken.last, contains('500-2'));
    });

    testWidgets('are cleared when the last part of a chapter goes silent', (
      tester,
    ) async {
      db.versesPerChapter = 400;
      await openReader(tester);
      await pressPlay(tester);
      final chapterLength = 400 * 'Texto 500-1 '.length;
      while (engine.spoken.join(' ').length < chapterLength) {
        await finishChapter(tester);
      }

      await tester.pump(const Duration(minutes: 20));
      await settle(tester);

      expect(
        media().playbackState.value.processingState,
        AudioProcessingState.idle,
      );
      expect(miniplayer, findsNothing);
      expect(engine.spoken.last, contains('500-1'));
    });

    testWidgets('a long pause is not taken for a silent engine', (
      tester,
    ) async {
      await openReader(tester);
      await pressPlay(tester);
      await tap(tester, find.byIcon(Icons.pause_rounded));

      await tester.pump(TtsAudioController.minLostEndLimit * 2);
      await settle(tester);

      expect(media().playbackState.value.playing, isFalse);
      expect(
        media().playbackState.value.processingState,
        AudioProcessingState.ready,
      );
      expect(miniplayer, findsOneWidget);
    });

    testWidgets('stop from the controls closes the player', (tester) async {
      await openReader(tester);
      await pressPlay(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);

      await media().stop();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);

      expect(miniplayer, findsNothing);
      expect(find.byType(BibleReaderPage), findsOneWidget);
    });

    testWidgets('are cleared when the page is left', (tester) async {
      await openReader(tester);
      await pressPlay(tester);

      await tester.pumpWidget(const SizedBox());
      await settle(tester);

      expect(
        media().playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    });
  });

  test('the fake engine speaks to the newest FlutterTts only', () async {
    // Guards the setup above: without this, the tests would pass even if the
    // page never took the events back.
    var older = 0;
    var newer = 0;
    FlutterTts().setCompletionHandler(() => older++);
    FlutterTts().setCompletionHandler(() => newer++);
    await engine.finish();
    expect((older, newer), (0, 1));
  });
}
