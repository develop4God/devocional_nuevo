@Tags(['unit', 'widgets'])
library;

import 'dart:async';

import 'package:devocional_nuevo/controllers/tts_audio_controller.dart';
import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/providers/devocional_provider.dart';
import 'package:devocional_nuevo/services/tts/voice_settings_service.dart';
import 'package:devocional_nuevo/widgets/modern_voice_feature_dialog.dart';
import 'package:devocional_nuevo/widgets/tts_player_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_helpers.dart';

// MockFlutterTts para pruebas

class MockFlutterTts extends FlutterTts {
  bool speakCalled = false;
  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    speakCalled = true;
    return 1;
  }
}

class _HeardRecordingProvider extends DevocionalProvider {
  final heard = <String>[];

  @override
  Future<String> recordDevocionalHeard(
    String devocionalId,
    double listenedPercentage,
    BuildContext context,
  ) async {
    heard.add(devocionalId);
    return 'guardado';
  }
}

Devocional _makeDevocional({String id = 'test_1'}) => Devocional(
      id: id,
      versiculo: 'John 3:16',
      reflexion: 'Test reflection',
      paraMeditar: [],
      oracion: 'Test prayer',
      date: DateTime.now(),
    );

Widget _wrap(Widget child) => MaterialApp(
      home: ChangeNotifierProvider(
        create: (_) => DevocionalProvider(),
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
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
    registerTestServices();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  });

  testWidgets('TtsPlayerWidget renders and play button is present', (
    WidgetTester tester,
  ) async {
    final mockTts = MockFlutterTts();
    final controller = TtsAudioController(
      flutterTts: mockTts,
      voiceSettingsService: VoiceSettingsService(),
    );

    await tester.pumpWidget(
      _wrap(
        TtsPlayerWidget(
          devocional: _makeDevocional(),
          audioController: controller,
          onCompleted: () {},
        ),
      ),
    );

    // Wait for widget to settle
    await tester.pumpAndSettle();

    // Check for play button (IconButton with play icon)
    expect(find.byType(TtsPlayerWidget), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsWidgets);
  });

  // The estimated end counts too: only the Bible reader waits for the engine.
  for (final engineReportsEnd in [true, false]) {
    testWidgets(
        'a devotional is heard once when '
        '${engineReportsEnd ? 'the engine finishes' : 'its estimated time runs out'}',
        (tester) async {
      final provider = _HeardRecordingProvider();
      final controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<DevocionalProvider>.value(
            value: provider,
            child: Scaffold(
              body: TtsPlayerWidget(
                devocional: _makeDevocional(),
                audioController: controller,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.setText('Texto del devocional');
      unawaited(controller.play());
      await tester.pump(const Duration(milliseconds: 600));
      expect(controller.state.value, TtsPlayerState.playing);
      expect(provider.heard, isEmpty);

      if (engineReportsEnd) {
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          'flutter_tts',
          const StandardMethodCodec()
              .encodeMethodCall(const MethodCall('speak.onComplete')),
          (_) {},
        );
      }
      await tester.pump(const Duration(minutes: 1));
      await tester.pump();

      expect(controller.state.value, TtsPlayerState.completed);
      expect(provider.heard, ['test_1']);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      provider.dispose();
      // Lets timers started by the services run out.
      await tester.pump(const Duration(minutes: 1));
    });
  }

  testWidgets('samples from the first-time voice picker are marked', (
    tester,
  ) async {
    await registerTestServicesWithFakes();
    final controller = TtsAudioController(
      flutterTts: FlutterTts(),
      voiceSettingsService: VoiceSettingsService(),
    );
    await tester.pumpWidget(
      _wrap(
        TtsPlayerWidget(
          devocional: _makeDevocional(),
          audioController: controller,
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump(const Duration(seconds: 1));

    tester
        .widget<ModernVoiceFeatureDialog>(find.byType(ModernVoiceFeatureDialog))
        .onConfigure();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(controller.isPlayingSample, isTrue);

    await tester.tapAt(const Offset(200, 5));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(controller.isPlayingSample, isFalse);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    await tester.pump(const Duration(minutes: 1));
  });

  // ── Leaving the app ────────────────────────────────────────────────────────

  for (final initial in [
    TtsPlayerState.idle,
    TtsPlayerState.loading,
    TtsPlayerState.playing,
    TtsPlayerState.paused,
  ]) {
    testWidgets('leaving the app keeps TTS ${initial.name}', (
      WidgetTester tester,
    ) async {
      final controller = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
      );
      // Set directly: play() waits on timers the fake clock does not run.
      controller.state.value = initial;

      await tester.pumpWidget(
        _wrap(
          TtsPlayerWidget(
            devocional: _makeDevocional(),
            audioController: controller,
            onCompleted: () {},
          ),
        ),
      );
      await tester.pump();

      for (final lifecycle in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(lifecycle);
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(controller.state.value, initial);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }
}
