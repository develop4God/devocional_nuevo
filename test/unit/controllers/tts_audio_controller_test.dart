@Tags(['unit', 'controllers'])
library;

import 'dart:async';

import 'package:devocional_nuevo/controllers/tts_audio_controller.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/services/tts/utils/tts_chunk_processor.dart';
import 'package:devocional_nuevo/services/tts/voice_settings_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TtsAudioController', () {
    late TtsAudioController controller;
    late FlutterTts mockFlutterTts;

    setUp(() async {
      await registerTestServices();
      // Ensure VoiceSettingsService is registered (defensive)
      if (!ServiceLocator().isRegistered<VoiceSettingsService>()) {
        ServiceLocator().registerLazySingleton<VoiceSettingsService>(
          () => VoiceSettingsService(),
        );
      }
      // Mock SharedPreferences
      SharedPreferences.setMockInitialValues({});

      // Mock the flutter_tts platform channel
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
        call,
      ) async {
        switch (call.method) {
          case 'speak':
          case 'stop':
          case 'pause':
          case 'setLanguage':
          case 'setSpeechRate':
          case 'setVolume':
          case 'setPitch':
          case 'awaitSpeakCompletion':
            return 1;
          default:
            return null;
        }
      });

      mockFlutterTts = FlutterTts();
      controller = TtsAudioController(
        flutterTts: mockFlutterTts,
        voiceSettingsService: VoiceSettingsService(),
      );
    });

    tearDown(() {
      controller.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    });

    test('initial state is idle', () {
      debugPrint('Estado inicial: ${controller.state.value}');
      expect(controller.state.value, TtsPlayerState.idle);
    });

    test('play sets state to loading then playing when text is set', () async {
      controller.setText('Test text');
      debugPrint('Antes de play: ${controller.state.value}');
      await controller.play();
      debugPrint('Después de play: ${controller.state.value}');
      expect(controller.state.value, TtsPlayerState.playing);
    });

    test('play sets state to error when no text is set', () async {
      debugPrint('Antes de play sin texto: ${controller.state.value}');
      await controller.play();
      debugPrint('Después de play sin texto: ${controller.state.value}');
      expect(controller.state.value, TtsPlayerState.error);
    });

    test('pause sets state to paused', () async {
      controller.setText('Test text');
      await controller.play();
      debugPrint('Antes de pause: ${controller.state.value}');
      await controller.pause();
      debugPrint('Después de pause: ${controller.state.value}');
      expect(controller.state.value, TtsPlayerState.paused);
    });

    test('stop sets state to idle', () async {
      controller.setText('Test text');
      await controller.play();
      debugPrint('Antes de stop: ${controller.state.value}');
      await controller.stop();
      debugPrint('Después de stop: ${controller.state.value}');
      expect(controller.state.value, TtsPlayerState.idle);
    });

    test('complete sets state to completed', () async {
      controller.setText('Test text');
      await controller.play();
      debugPrint('Antes de complete: ${controller.state.value}');
      controller.complete();
      debugPrint('Después de complete: ${controller.state.value}');
      expect(controller.state.value, TtsPlayerState.completed);
    });

    test('error sets state to error', () async {
      controller.setText('Test text');
      await controller.play();
      debugPrint('Antes de error: ${controller.state.value}');
      controller.error();
      debugPrint('Después de error: ${controller.state.value}');
      expect(controller.state.value, TtsPlayerState.error);
    });

    test('setText calculates duration for Chinese text based on characters',
        () {
      const chineseText = '哥林多后书 4:16-18 和合本1919: "所以，我们不丧志；外体虽然毁坏，内心却一天新似一天。"';
      controller.setText(chineseText, languageCode: 'zh');

      // Chinese: ~5.5 characters per second (matches TtsDurationEstimator._charsPerSecondZh)
      final chars = chineseText.replaceAll(RegExp(r'\s+'), '').length;
      final expectedSeconds = (chars / 5.5).round();

      expect(controller.totalDuration.value.inSeconds, expectedSeconds);
      debugPrint(
        'Chinese text: $chars chars -> ${controller.totalDuration.value.inSeconds}s (expected: $expectedSeconds)',
      );
    });

    test('setText calculates duration for Japanese text based on characters',
        () {
      const japaneseText =
          'ヨハネの福音書 3:16 新改訳2003: 「神は、実に、そのひとり子をお与えになったほどに世を愛された。」';
      controller.setText(japaneseText, languageCode: 'ja');

      // Japanese: ~3.0 characters per second (matches TtsDurationEstimator._charsPerSecondJa)
      final chars = japaneseText.replaceAll(RegExp(r'\s+'), '').length;
      final expectedSeconds = (chars / 3.0).round();

      expect(controller.totalDuration.value.inSeconds, expectedSeconds);
      debugPrint(
        'Japanese text: $chars chars -> ${controller.totalDuration.value.inSeconds}s (expected: $expectedSeconds)',
      );
    });

    test('setText calculates duration for English text based on words', () {
      const englishText =
          'For God so loved the world that he gave his one and only Son, that whoever believes in him shall not perish but have eternal life.';
      controller.setText(englishText, languageCode: 'en');

      // English: words per second (150 words per minute = 2.5 words/sec)
      final words = englishText.split(RegExp(r'\s+')).length;
      final expectedSeconds = (words / (150.0 / 60.0)).round();

      expect(controller.totalDuration.value.inSeconds, expectedSeconds);
      debugPrint(
        'English text: $words words -> ${controller.totalDuration.value.inSeconds}s (expected: $expectedSeconds)',
      );
    });

    test('setText calculates duration for Spanish text based on words', () {
      const spanishText =
          'Porque de tal manera amó Dios al mundo, que ha dado a su Hijo unigénito, para que todo aquel que en él cree, no se pierda, mas tenga vida eterna.';
      controller.setText(spanishText, languageCode: 'es');

      // Spanish: words per second (150 words per minute = 2.5 words/sec)
      final words = spanishText.split(RegExp(r'\s+')).length;
      final expectedSeconds = (words / (150.0 / 60.0)).round();

      expect(controller.totalDuration.value.inSeconds, expectedSeconds);
      debugPrint(
        'Spanish text: $words words -> ${controller.totalDuration.value.inSeconds}s (expected: $expectedSeconds)',
      );
    });

    test('Chinese duration estimation is consistent', () {
      const text1 = '创世记 1:1 和合本1919: "起初，神创造天地。"';
      const text2 = '约翰福音 3:16 和合本1919: "神爱世人，甚至将他的独生子赐给他们，叫一切信他的，不至灭亡，反得永生。"';

      controller.setText(text1, languageCode: 'zh');
      final duration1 = controller.totalDuration.value;

      controller.setText(text2, languageCode: 'zh');
      final duration2 = controller.totalDuration.value;

      // text2 should take longer than text1 (more characters)
      expect(duration2.inSeconds, greaterThan(duration1.inSeconds));
      debugPrint(
        'Chinese text1: ${duration1.inSeconds}s, text2: ${duration2.inSeconds}s',
      );
    });

    test(
      'play() reaches error state gracefully when speak() hangs and times out',
      () async {
        // Regression test for the speak()-timeout path: simulate a hung
        // native speak() call (never resolves) so the controller's short
        // single-chunk timeout (TtsChunkProcessor.kQueueTimeoutSec = 10s)
        // fires, and confirm the controller settles into a clean error
        // state instead of crashing or hanging indefinitely.
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
          call,
        ) async {
          if (call.method == 'speak') {
            return Completer<dynamic>().future; // never resolves
          }
          switch (call.method) {
            case 'stop':
            case 'pause':
            case 'setLanguage':
            case 'setSpeechRate':
            case 'setVolume':
            case 'setPitch':
            case 'awaitSpeakCompletion':
              return 1;
            default:
              return null;
          }
        });

        controller.setText('Short text');

        await expectLater(controller.play(), completes);
        expect(controller.state.value, TtsPlayerState.error);
      },
      timeout: const Timeout(Duration(seconds: 15)),
    );

    test('pause handles errors gracefully without crashing', () async {
      // This test ensures that even if the native pause() method fails,
      // the controller maintains a consistent state
      controller.setText('Test text for pause error handling');
      await controller.play();

      // Mock a failure scenario by calling pause multiple times
      await controller.pause();
      expect(controller.state.value, TtsPlayerState.paused);

      // Second pause should still work (defensive programming)
      await controller.pause();
      expect(controller.state.value, TtsPlayerState.paused);

      debugPrint('Pause error handling test completed successfully');
    });

    test('pause with empty text does not crash', () async {
      // Edge case: pause without any text set
      try {
        await controller.pause();
        expect(controller.state.value, TtsPlayerState.paused);
        debugPrint('Pause with empty text completed without crash');
      } catch (e) {
        fail('Pause should not crash with empty text: $e');
      }
    });

    test(
      'seek() to a point before a multi-char whitespace run preserves the '
      'true substring and word-tracker offset instead of collapsing it',
      () async {
        // A double newline sits AFTER the seek target ("Lambda"), inside the
        // remaining/to-be-spoken portion. The old code rebuilt the remaining
        // text via split(\s+)+join(' '), which collapses that 2-char run to
        // 1 char — shortening remainingText.length by 1 relative to the true
        // suffix, so the computed base offset (fullText.length -
        // remainingText.length) overstates the true offset by 1.
        const fullText =
            'Alpha beta gamma delta epsilon zeta eta theta iota kappa '
            'Lambda mu.\n\nNu xi omicron.';
        controller.setText(fullText, languageCode: 'es');
        // Duration estimate is word-count based for 'es' (150 wpm): 15 words
        // -> 6s. Seeking to 4s gives ratio 4/6, landing skipWords=10, i.e.
        // right at "Lambda" — chosen so the whole-second rounding round-trips
        // exactly (posSec=4 -> skipWords=10) instead of drifting.
        final totalWords = fullText.trim().split(RegExp(r'\s+')).length;
        expect(totalWords, 15);
        final seekPosition = const Duration(seconds: 4);

        String? spokenText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
          call,
        ) async {
          if (call.method == 'speak') {
            spokenText = call.arguments as String;
          }
          switch (call.method) {
            case 'speak':
            case 'stop':
            case 'pause':
            case 'setLanguage':
            case 'setSpeechRate':
            case 'setVolume':
            case 'setPitch':
            case 'awaitSpeakCompletion':
              return 1;
            default:
              return null;
          }
        });

        await controller.play();
        await controller.seek(seekPosition);

        final trueOffset = fullText.indexOf('Lambda');
        final trueRemaining = fullText.substring(trueOffset);

        expect(
          spokenText,
          trueRemaining,
          reason: 'The text actually sent to the TTS engine must be a true '
              'substring of fullText, preserving the double newline further '
              'in — not a whitespace-collapsed reconstruction.',
        );

        // Feed a progress event for word 0 of the new segment and confirm
        // the word tracker reports the correct GLOBAL offset.
        controller.wordTracker.onProgress(0);
        expect(controller.wordTracker.spokenCharOffset.value, trueOffset);
      },
    );
  });

  group('TtsAudioController - Multibyte Edge Cases', () {
    late TtsAudioController controller;
    late FlutterTts mockFlutterTts;

    setUp(() async {
      await registerTestServices();
      SharedPreferences.setMockInitialValues({});

      // Mock the flutter_tts platform channel
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
        call,
      ) async {
        switch (call.method) {
          case 'speak':
          case 'stop':
          case 'pause':
          case 'setLanguage':
          case 'setSpeechRate':
          case 'setVolume':
          case 'setPitch':
          case 'awaitSpeakCompletion':
            return 1;
          default:
            return null;
        }
      });

      mockFlutterTts = FlutterTts();
      controller = TtsAudioController(
        flutterTts: mockFlutterTts,
        voiceSettingsService: VoiceSettingsService(),
      );
    });

    tearDown(() {
      controller.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    });

    test('pause handles text with emojis without crash', () async {
      controller.setText('Hello 😀🎉 World 🌍✨');
      await controller.play();
      await controller.pause();
      // When multibyte ratio triggers workaround, state should be idle (from stop())
      // Otherwise should be paused
      expect([
        TtsPlayerState.paused,
        TtsPlayerState.idle,
      ], contains(controller.state.value));
      debugPrint('Emoji test completed: ${controller.state.value}');
    });

    test('pause handles Spanish accents (2-byte UTF-8)', () async {
      final text =
          'Jesús dijo: "Bienaventurados los mansos, porque ellos recibirán la tierra por heredad" ' *
              3;
      controller.setText(text);
      await controller.play();
      await controller.pause();
      expect([
        TtsPlayerState.paused,
        TtsPlayerState.idle,
      ], contains(controller.state.value));
      debugPrint('Spanish accents test completed: ${controller.state.value}');
    });

    test('pause handles Chinese characters (3-byte UTF-8)', () async {
      controller.setText('耶稣说："虚心的人有福了，因为天国是他们的。"');
      await controller.play();
      await controller.pause();
      expect([
        TtsPlayerState.paused,
        TtsPlayerState.idle,
      ], contains(controller.state.value));
      debugPrint(
        'Chinese characters test completed: ${controller.state.value}',
      );
    });

    test('user flow: play→pause→resume with multibyte text', () async {
      final text = 'Texto con ñ, á, é, í, ó, ú 😊' * 5;
      controller.setText(text);

      await controller.play();
      expect(controller.state.value, TtsPlayerState.playing);

      await controller.pause();
      expect([
        TtsPlayerState.paused,
        TtsPlayerState.idle,
      ], contains(controller.state.value));

      // Resume using play()
      await controller.play();
      expect(controller.state.value, TtsPlayerState.playing);

      debugPrint('User flow test completed successfully');
    });

    test('pause with 500+ char text and mixed encoding', () async {
      final text = 'A' * 200 + '中文' * 50 + '🎉' * 20 + 'Español' * 10;
      controller.setText(text);
      await controller.play();
      await controller.pause();
      expect([
        TtsPlayerState.paused,
        TtsPlayerState.idle,
      ], contains(controller.state.value));
      debugPrint(
        'Mixed encoding test completed: ${controller.state.value}, text length: ${text.length}',
      );
    });

    test('multibyte detection activates for high ratio text', () async {
      // Create text with high multibyte ratio (>1.5)
      final text = '🎉' * 100; // Emojis are 4-byte UTF-8
      controller.setText(text);
      await controller.play();

      // Capture logs to verify workaround activation
      await controller.pause();

      // When ratio > 1.5, stop() is called but state is set to paused (not idle)
      // to preserve position for resume
      expect(controller.state.value, TtsPlayerState.paused);
      debugPrint(
        'Multibyte detection test: state is ${controller.state.value} (position preserved)',
      );
    });

    test('multibyte detection does not activate for ASCII text', () async {
      final text = 'A' * 100; // Pure ASCII, ratio = 1.0
      controller.setText(text);
      await controller.play();
      await controller.pause();

      // For ASCII text, normal pause() should be used
      expect(controller.state.value, TtsPlayerState.paused);
      debugPrint('ASCII text test: state is ${controller.state.value}');
    });

    test('short multibyte text (<50 chars) bypasses detection', () async {
      final text = '😀🎉🌍✨'; // Only 4 emoji characters
      controller.setText(text);
      await controller.play();
      await controller.pause();

      // Short text (<50 chars) bypasses multibyte detection
      expect(controller.state.value, TtsPlayerState.paused);
      debugPrint(
        'Short multibyte text test: state is ${controller.state.value}',
      );
    });
  });

  // ── TtsChunkProcessor injection ───────────────────────────────────────────
  // Chunk logic is tested in its own black-box suite:
  //   test/unit/services/tts/utils/tts_chunk_processor_test.dart
  //
  // This group verifies that the controller accepts an injected processor and
  // remains fully functional — integration smoke test.
  group('TtsAudioController - TtsChunkProcessor injection', () {
    late TtsAudioController controller;

    setUp(() async {
      await registerTestServices();
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('flutter_tts'),
        (call) async => 1,
      );
    });

    tearDown(() {
      controller.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    });

    test('controller is created with an explicit TtsChunkProcessor', () {
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        chunkProcessor: TtsChunkProcessor(),
      );
      expect(controller.state.value, TtsPlayerState.idle);
    });

    test(
      'controller defaults to an internal processor when none is provided',
      () {
        controller = TtsAudioController(
          flutterTts: FlutterTts(),
          voiceSettingsService: VoiceSettingsService(),
        );
        expect(controller.state.value, TtsPlayerState.idle);
      },
    );

    test('play() with long text (multi-chunk) reaches playing state', () async {
      // 800×"word " is > 3500 chars — forces _processor.splitIntoChunks()
      final longText = ('word ' * 800).trim();
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        chunkProcessor: TtsChunkProcessor(),
      );
      controller.setText(longText);
      await controller.play();
      expect(controller.state.value, TtsPlayerState.playing);
    });
  });

  // ── State machine resilience ──────────────────────────────────────────────
  // Verifies that play() always starts from a clean state regardless of the
  // previous session's outcome (error, stop, normal completion).
  group('TtsAudioController - State machine resilience after error/stop', () {
    late TtsAudioController controller;

    setUp(() async {
      await registerTestServices();
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('flutter_tts'),
        (call) async => 1,
      );
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
      );
    });

    tearDown(() {
      controller.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    });

    test('play() after error returns to playing state', () async {
      controller.setText('short test text');
      await controller.play();
      expect(controller.state.value, TtsPlayerState.playing);

      // Simulate error state.
      controller.error();
      expect(controller.state.value, TtsPlayerState.error);

      // A new play() must succeed regardless of previous error.
      await controller.play();
      expect(
        controller.state.value,
        TtsPlayerState.playing,
        reason: 'New play() after error must succeed',
      );
    });

    test('play() after stop() returns to playing state', () async {
      controller.setText('short test text');
      await controller.play();
      await controller.stop();
      expect(controller.state.value, TtsPlayerState.idle);

      // play() after stop() must work normally — counter was reset by stop().
      await controller.play();
      expect(controller.state.value, TtsPlayerState.playing);
    });

    test(
        'reattachTts() re-claims native callbacks stolen by a newer '
        'FlutterTts instance', () async {
      Future<void> sendNativeEvent(String method) async {
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          'flutter_tts',
          const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
          (_) {},
        );
      }

      // Another page (e.g. the bible tab) creates its own FlutterTts,
      // which claims the shared method channel.
      final thief = FlutterTts();
      expect(thief, isNotNull);

      await sendNativeEvent('speak.onStart');
      expect(
        controller.state.value,
        isNot(TtsPlayerState.playing),
        reason: 'Native events route to the newest instance, not ours',
      );

      controller.reattachTts();

      await sendNativeEvent('speak.onStart');
      expect(
        controller.state.value,
        TtsPlayerState.playing,
        reason: 'After reattachTts() our handlers must receive events again',
      );
    });

    test('a voice sample that ends during a pause completes nothing', () async {
      controller.dispose();
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        waitForEngineCompletion: true,
      );
      controller.setText('Test text');
      await controller.play();
      await controller.pause();

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'flutter_tts',
        const StandardMethodCodec()
            .encodeMethodCall(const MethodCall('speak.onComplete')),
        (_) {},
      );

      expect(controller.state.value, TtsPlayerState.paused);
    });

    test('a drag to the end while loading does not finish a later play',
        () async {
      controller.dispose();
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        waitForEngineCompletion: true,
      );
      controller.setText('Test text');
      controller.state.value = TtsPlayerState.loading;
      await controller.seek(controller.totalDuration.value);

      controller.state.value = TtsPlayerState.paused;
      await controller.play();

      expect(controller.state.value, isNot(TtsPlayerState.completed));
    });

    test('a speed change does not move a text loaded meanwhile', () async {
      controller.setText('one two three four five six seven eight');
      controller.currentPosition.value = controller.totalDuration.value;

      final change = controller.cyclePlaybackRate();
      controller.setText('Next chapter text');
      await change;

      expect(controller.currentPosition.value, Duration.zero);
    });

    test('a speed change does not start a second utterance over a long one',
        () async {
      await pumpEventQueue(); // The shared controller is still loading.
      controller.dispose();
      var speaks = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
        call,
      ) async {
        if (call.method == 'speak') speaks++;
        return 1;
      });
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        waitForEngineCompletion: true,
      );
      controller.setText('Test text');
      controller.state.value = TtsPlayerState.loading;

      final change = controller.cyclePlaybackRate();
      controller.state.value = TtsPlayerState.playing;
      await change;

      expect(speaks, 0);
    });

    test('a second drag survives a pause during the restart', () async {
      controller.dispose();
      Completer<void>? gate;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
        call,
      ) async {
        if (call.method == 'setSpeechRate') await gate?.future;
        return 1;
      });
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        waitForEngineCompletion: true,
      );
      Future<void> settle() =>
          Future<void>.delayed(const Duration(milliseconds: 100));
      controller.setText(List.filled(40, 'word').join(' '));
      await controller.play();
      controller.state.value = TtsPlayerState.playing;

      gate = Completer<void>();
      final end = controller.totalDuration.value;
      final first = controller.seek(const Duration(seconds: 2));
      await settle();
      await controller.seek(end);
      await controller.pause();
      gate.complete();
      await first;
      await settle();
      if (controller.state.value == TtsPlayerState.paused) {
        await controller.play();
      }

      expect(controller.state.value, TtsPlayerState.completed);
    });

    /// A controller whose first utterance stays unanswered until [gate] ends,
    /// which keeps the player loading after the engine was given the text.
    Future<List<String>> startSlowPlay(Completer<void> gate) async {
      await pumpEventQueue(); // The shared controller is still loading.
      controller.dispose();
      final spoken = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
        call,
      ) async {
        if (call.method == 'speak') {
          spoken.add('${call.arguments}');
          if (spoken.length == 1) await gate.future;
        }
        return 1;
      });
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        waitForEngineCompletion: true,
      );
      controller.setText(List.filled(40, 'word').join(' '));
      unawaited(controller.play());
      for (var i = 0; i < 100 && spoken.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(spoken, hasLength(1));
      expect(controller.state.value, TtsPlayerState.loading);
      return spoken;
    }

    test('a drag late in loading is applied once the voice starts', () async {
      final gate = Completer<void>();
      await startSlowPlay(gate);

      await controller.seek(controller.totalDuration.value);
      gate.complete();
      await Future<void>.delayed(const Duration(seconds: 2));

      expect(controller.state.value, TtsPlayerState.completed);
    });

    test('a speed change during loading restarts with the new speed', () async {
      final gate = Completer<void>();
      final spoken = await startSlowPlay(gate);

      await controller.cyclePlaybackRate();
      gate.complete();
      await Future<void>.delayed(const Duration(seconds: 2));

      expect(spoken, hasLength(2));
      expect(controller.state.value, TtsPlayerState.playing);
    });

    test('a speed change never finishes a voice that outlasted its estimate',
        () async {
      final gate = Completer<void>();
      await startSlowPlay(gate);
      controller.currentPosition.value = controller.totalDuration.value;

      await controller.cyclePlaybackRate();
      gate.complete();
      await Future<void>.delayed(const Duration(seconds: 2));

      expect(controller.state.value, TtsPlayerState.playing);
    });

    test('a long Japanese part is given the time to be read', () async {
      await pumpEventQueue(); // The shared controller is still loading.
      fakeAsync((async) {
        Completer<int>? speaking;
        var parts = 0;
        var stops = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
          call,
        ) async {
          if (call.method == 'stop') stops++;
          if (call.method != 'speak') return 1;
          parts++;
          return (speaking = Completer<int>()).future;
        });
        final reader = TtsAudioController(
          flutterTts: FlutterTts(),
          voiceSettingsService: VoiceSettingsService(),
          waitForEngineCompletion: true,
        );
        // Two parts: 3500 characters, then 500, about three minutes long.
        reader.setText('あ' * 4000, languageCode: 'ja');
        unawaited(reader.play());
        async.elapse(const Duration(seconds: 5));
        expect(parts, 1);
        reader.state.value = TtsPlayerState.playing;
        speaking!.complete(1);
        async.elapse(const Duration(seconds: 5));
        expect(parts, 2);

        async.elapse(const Duration(minutes: 3));
        expect(reader.state.value, TtsPlayerState.playing);

        // Nothing came: it ends, and the engine is told to be quiet.
        stops = 0;
        async.elapse(const Duration(minutes: 10));
        expect(reader.state.value, TtsPlayerState.completed);
        expect(reader.endedWithoutEngine, isTrue);
        expect(stops, 1);
        reader.flutterTts.cancelHandler!();
        expect(reader.state.value, TtsPlayerState.completed);
        reader.dispose();
      });
    });

    test('a speed change during the first part still finishes a long text',
        () async {
      await pumpEventQueue(); // The shared controller is still loading.
      controller.dispose();
      // The part being spoken. A stop releases it with no completion event,
      // and a speak while busy is dropped, as the plugin does.
      Completer<void>? speaking;
      var parts = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
        call,
      ) async {
        if (call.method == 'stop') {
          speaking?.complete();
          speaking = null;
        }
        if (call.method == 'speak' && speaking == null) {
          parts++;
          await (speaking = Completer<void>()).future;
        }
        return 1;
      });
      controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        waitForEngineCompletion: true,
      );
      Future<void> settle() =>
          Future<void>.delayed(const Duration(milliseconds: 100));
      controller.setText(List.filled(800, 'word').join(' '));
      unawaited(controller.play());
      for (var i = 0; i < 100 && parts == 0; i++) {
        await settle();
      }
      controller.state.value = TtsPlayerState.playing;

      await controller.cyclePlaybackRate();
      for (var i = 0; i < 5 && speaking != null; i++) {
        final part = speaking!;
        speaking = null;
        part.complete();
        controller.flutterTts.completionHandler!();
        await settle();
      }

      expect(parts, greaterThan(1));
      expect(controller.state.value, TtsPlayerState.completed);
    });
  });
}
