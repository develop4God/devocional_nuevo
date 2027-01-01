@Tags(['unit', 'services'])
library;

import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:devocional_nuevo/controllers/tts_audio_controller.dart';
import 'package:devocional_nuevo/services/i_tts_audio_focus.dart';
import 'package:devocional_nuevo/services/i_tts_media_session.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/services/tts/voice_settings_service.dart';
import 'package:devocional_nuevo/services/tts_media_handler.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../helpers/flutter_tts_mock_helper.dart';
import '../../helpers/test_helpers.dart';

/// Records the commands instead of driving the voice engine.
class _RecordingController extends TtsAudioController {
  _RecordingController({super.waitForEngineCompletion})
      : super(
          flutterTts: FlutterTts(),
          voiceSettingsService: VoiceSettingsService(),
        );

  final calls = <String>[];

  /// Leaves a seek paused, as while the engine is still answering.
  bool holdRestart = false;
  bool _restarting = false;

  @override
  bool get isPausedToRestart =>
      _restarting && state.value != TtsPlayerState.loading;

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> pause() async {
    calls.add('pause');
    _restarting = false;
    state.value = TtsPlayerState.paused;
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    state.value = TtsPlayerState.idle;
  }

  @override
  Future<void> seek(Duration position) async {
    calls.add('seek ${position.inSeconds}');
    if (waitForEngineCompletion && state.value == TtsPlayerState.playing) {
      _restarting = true;
      state.value = TtsPlayerState.paused;
      currentPosition.value = position;
      if (!holdRestart) state.value = TtsPlayerState.loading;
    } else {
      currentPosition.value = position;
    }
  }
}

class _FakeAudioFocus implements ITtsAudioFocus {
  final log = <String>[];
  final interrupt = StreamController<void>.broadcast(sync: true);
  bool granted = true;

  @override
  Future<bool> request() async {
    log.add('request');
    return granted;
  }

  @override
  Future<void> release() async => log.add('release');

  @override
  Stream<void> get interruptions => interrupt.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterTtsMockHelper.setupMockFlutterTts();

  late TtsMediaHandler handler;
  late _FakeAudioFocus focus;
  late _RecordingController controller;
  late List<PlaybackState> states;

  setUp(() async {
    await registerTestServices();
    focus = _FakeAudioFocus();
    handler = TtsMediaHandler(translate: (key) => key, audioFocus: focus);
    controller = _RecordingController();
    states = [];
    handler.playbackState.listen(states.add);
  });

  void attach([_RecordingController? other, String title = 'Juan 3']) =>
      handler.attach(other ?? controller, title: () => title);

  PlaybackState current() => handler.playbackState.value;

  group('state mirroring', () {
    test('playing publishes the title, app name and controls', () {
      controller.totalDuration.value = const Duration(seconds: 90);
      attach();
      controller.state.value = TtsPlayerState.playing;

      expect(current().playing, isTrue);
      expect(current().processingState, AudioProcessingState.ready);
      expect(current().speed, 1.0);
      expect(current().controls.first.action, MediaAction.pause);
      expect(
          current().controls.map((c) => c.action), contains(MediaAction.stop));
      expect(handler.mediaItem.value!.title, 'Juan 3');
      expect(handler.mediaItem.value!.artist, 'app.title');
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 90));
    });

    test('loading stays playing, so the service is kept', () {
      attach();
      controller.state.value = TtsPlayerState.loading;

      expect(current().playing, isTrue);
      expect(current().processingState, AudioProcessingState.loading);
    });

    test('paused keeps the notification with a play control', () {
      attach();
      controller.state.value = TtsPlayerState.playing;
      controller.state.value = TtsPlayerState.paused;

      expect(current().playing, isFalse);
      expect(current().processingState, AudioProcessingState.ready);
      expect(current().controls.first.action, MediaAction.play);
    });

    for (final end in [TtsPlayerState.idle, TtsPlayerState.error]) {
      test('${end.name} clears the notification', () {
        attach();
        controller.state.value = TtsPlayerState.playing;
        controller.state.value = end;

        expect(current().processingState, AudioProcessingState.idle);
        expect(current().playing, isFalse);
      });
    }

    test('completed then loading never drops the service', () async {
      attach();
      controller.state.value = TtsPlayerState.playing;
      await pumpEventQueue();
      states.clear();
      controller.state.value = TtsPlayerState.completed;
      controller.currentPosition.value = const Duration(seconds: 90);
      controller.state.value = TtsPlayerState.loading;
      await pumpEventQueue();

      expect(states.map((s) => s.playing), everyElement(isTrue));
      expect(
        states.map((s) => s.processingState),
        isNot(contains(AudioProcessingState.idle)),
      );
    });

    test('progress ticks publish nothing, a jump does', () {
      fakeAsync((async) {
        controller.totalDuration.value = const Duration(seconds: 90);
        attach();
        controller.state.value = TtsPlayerState.playing;
        async.flushMicrotasks();
        states.clear();

        for (var second = 1; second <= 5; second++) {
          async.elapse(const Duration(seconds: 1));
          controller.currentPosition.value = Duration(seconds: second);
        }
        async.flushMicrotasks();
        expect(states, isEmpty);

        controller.currentPosition.value = const Duration(seconds: 40);
        async.flushMicrotasks();
        expect(states.single.updatePosition, const Duration(seconds: 40));
      });
    });
  });

  group('commands', () {
    test('play resumes only a paused controller', () async {
      attach();
      controller.state.value = TtsPlayerState.playing;
      await handler.play();
      expect(controller.calls, isEmpty);

      controller.state.value = TtsPlayerState.paused;
      await handler.play();
      expect(controller.calls, ['play']);
    });

    test('pause, stop and seek reach the attached controller', () async {
      attach();
      controller.state.value = TtsPlayerState.playing;
      await handler.seek(const Duration(seconds: 12));
      await handler.pause();
      await handler.stop();

      expect(controller.calls, ['seek 12', 'pause', 'stop']);
      expect(current().processingState, AudioProcessingState.idle);
    });

    test('only one stop button is declared', () {
      attach();
      controller.state.value = TtsPlayerState.playing;

      // audio_service turns MediaControl.stop into the Android 13+ button.
      expect(
        current().controls.map((c) => c.action),
        [MediaAction.pause, MediaAction.stop],
      );
    });

    test('play does nothing while a voice sample plays', () async {
      attach();
      controller.state.value = TtsPlayerState.paused;
      controller.setPlayingSample(true);
      await handler.play();
      expect(controller.calls, isEmpty);

      controller.setPlayingSample(false);
      await handler.play();
      expect(controller.calls, ['play']);
    });

    for (final interrupted in [false, true]) {
      test(
          '${interrupted ? 'an interruption' : 'a pause'} between two chapters '
          'holds the next one', () async {
        attach();
        controller.state.value = TtsPlayerState.playing;
        controller.state.value = TtsPlayerState.completed;

        if (interrupted) {
          focus.interrupt.add(null);
        } else {
          await handler.pause();
        }
        await pumpEventQueue();
        expect(controller.calls, isEmpty);
        controller.state.value = TtsPlayerState.loading;

        expect(controller.calls, ['pause']);
        expect(current().playing, isFalse);
      });
    }

    test('a pause after the last text is forgotten', () async {
      attach();
      controller.state.value = TtsPlayerState.completed;
      await handler.pause();
      handler.detach(controller);

      attach();
      controller.state.value = TtsPlayerState.loading;

      expect(controller.calls, isEmpty);
    });

    test('commands without a controller do nothing', () async {
      await handler.play();
      await handler.pause();
      await handler.seek(Duration.zero);
      await handler.stop();

      expect(current().processingState, AudioProcessingState.idle);
    });

    test('seeking a chapter does not publish the passing pause', () async {
      controller = _RecordingController(waitForEngineCompletion: true);
      attach();
      controller.state.value = TtsPlayerState.playing;
      await pumpEventQueue();
      states.clear();
      await handler.seek(const Duration(seconds: 30));
      await pumpEventQueue();

      expect(states.map((s) => s.playing), everyElement(isTrue));
    });

    test('a second seek during the restart keeps the service', () async {
      controller = _RecordingController(waitForEngineCompletion: true)
        ..holdRestart = true;
      attach();
      controller.state.value = TtsPlayerState.playing;
      await pumpEventQueue();
      states.clear();
      await handler.seek(const Duration(seconds: 30));
      await handler.seek(const Duration(seconds: 50));
      await pumpEventQueue();

      expect(states.map((s) => s.playing), everyElement(isTrue));
    });

    test('a second seek while the voice is loading keeps the service',
        () async {
      // The real controller: it queues that seek and restarts once more.
      final real = TtsAudioController(
        flutterTts: FlutterTts(),
        voiceSettingsService: VoiceSettingsService(),
        waitForEngineCompletion: true,
      )..setText(List.filled(200, 'word').join(' '));
      addTearDown(real.dispose);
      var loads = 0;
      real.state.addListener(() {
        if (real.state.value == TtsPlayerState.loading) loads++;
      });
      Future<void> until(bool Function() done) async {
        for (var i = 0; i < 200 && !done(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(done(), isTrue);
      }

      bool playing() => real.state.value == TtsPlayerState.playing;
      handler.attach(real, title: () => 'Juan 3');
      unawaited(real.play());
      await until(playing);
      await handler.seek(const Duration(seconds: 10));
      await until(() => loads == 2);
      states.clear();
      focus.log.clear();
      await handler.seek(const Duration(seconds: 30));
      await until(() => loads == 3 && playing());
      await pumpEventQueue();

      expect(
        real.currentPosition.value,
        greaterThanOrEqualTo(const Duration(seconds: 30)),
      );
      expect(states, isNotEmpty);
      expect(states.map((s) => s.playing), everyElement(isTrue));
      expect(focus.log, isEmpty);

      await real.pause();
      expect(current().playing, isFalse);
    });

    test('swiping the app away stops only audio that is not playing', () async {
      attach();
      controller.state.value = TtsPlayerState.playing;
      await handler.onTaskRemoved();
      expect(controller.calls, isEmpty);

      controller.state.value = TtsPlayerState.paused;
      await handler.onTaskRemoved();
      expect(controller.calls, ['stop']);
    });
  });

  group('attach and detach', () {
    test('detach clears the notification and stops listening', () {
      attach();
      controller.state.value = TtsPlayerState.playing;
      handler.detach(controller);
      expect(current().processingState, AudioProcessingState.idle);

      controller.state.value = TtsPlayerState.loading;
      expect(current().processingState, AudioProcessingState.idle);
    });

    test('attaching another controller switches to it', () async {
      final other = _RecordingController();
      attach();
      controller.state.value = TtsPlayerState.playing;
      other.state.value = TtsPlayerState.paused;
      attach(other, 'Devotional');

      expect(handler.mediaItem.value!.title, 'Devotional');
      expect(current().playing, isFalse);
      controller.state.value = TtsPlayerState.error;
      expect(current().processingState, AudioProcessingState.ready);
      await handler.play();
      expect(other.calls, ['play']);
      expect(controller.calls, ['stop']);
    });

    test('detaching a controller that is not attached is ignored', () {
      attach();
      controller.state.value = TtsPlayerState.playing;
      handler.detach(_RecordingController());

      expect(current().playing, isTrue);
    });
  });

  group('audio focus', () {
    Future<void> set(TtsPlayerState state) async {
      controller.state.value = state;
      await pumpEventQueue();
    }

    test('is held while speaking and released on pause and stop', () async {
      attach();
      await set(TtsPlayerState.loading);
      await set(TtsPlayerState.playing);
      await set(TtsPlayerState.completed);
      await set(TtsPlayerState.loading);
      expect(focus.log, ['request']);

      await set(TtsPlayerState.paused);
      await set(TtsPlayerState.playing);
      await set(TtsPlayerState.idle);
      expect(focus.log, ['request', 'release', 'request', 'release']);
    });

    test('an interruption or unplugged headphones pause, no resume', () async {
      attach();
      await set(TtsPlayerState.playing);

      focus.interrupt.add(null);
      await pumpEventQueue();

      expect(controller.calls, ['pause']);
      expect(focus.log, ['request', 'release']);
    });

    test('a denied request pauses, as during a call', () async {
      focus.granted = false;
      attach();
      await set(TtsPlayerState.loading);

      expect(controller.calls, ['pause']);
    });

    test('an interruption during a seek pauses the restart', () async {
      controller = _RecordingController(waitForEngineCompletion: true)
        ..holdRestart = true;
      attach();
      await set(TtsPlayerState.playing);
      await handler.seek(const Duration(seconds: 30));

      focus.interrupt.add(null);
      await set(TtsPlayerState.loading);

      expect(controller.calls, ['seek 30', 'pause']);
      expect(current().playing, isFalse);
    });
  });

  group('one TTS owner', () {
    for (final busy in [
      TtsPlayerState.loading,
      TtsPlayerState.playing,
      TtsPlayerState.paused,
    ]) {
      test('taking over stops a ${busy.name} controller', () {
        attach();
        controller.state.value = busy;
        attach(_RecordingController(), 'Devotional');

        expect(controller.calls, ['stop']);
      });
    }

    test('an idle controller or the same one is not stopped', () {
      attach();
      attach();
      attach(_RecordingController(), 'Devotional');

      expect(controller.calls, isEmpty);
    });
  });

  test('only a stop from the controls reports it', () async {
    var stops = 0;
    handler.attach(controller, title: () => 'Juan 3', onStop: () => stops++);
    controller.state.value = TtsPlayerState.playing;
    controller.state.value = TtsPlayerState.idle;
    expect(stops, 0);

    controller.state.value = TtsPlayerState.playing;
    await handler.stop();
    expect(stops, 1);
  });

  group('init', () {
    test('a failing media service is tolerated and attach still works',
        () async {
      handler = TtsMediaHandler(
        startService: (_) async => throw StateError('no service'),
        audioFocus: focus,
        translate: (key) => key,
      );

      await expectLater(handler.init(), completes);
      attach();
      controller.state.value = TtsPlayerState.playing;
      expect(current().playing, isTrue);
    });

    test('without media controls, leaving the app pauses and it is reported',
        () async {
      final errors = <Object>[];
      handler = TtsMediaHandler(
        startService: (_) async => throw StateError('no service'),
        reportError: (error, _) => errors.add(error),
        audioFocus: focus,
        translate: (key) => key,
      );
      await handler.init();
      attach();
      controller.state.value = TtsPlayerState.playing;

      final binding = TestWidgetsFlutterBinding.instance;
      for (final lifecycle in [
        AppLifecycleState.resumed,
        AppLifecycleState.inactive,
      ]) {
        binding.handleAppLifecycleStateChanged(lifecycle);
      }
      // The notification shade or a system dialog: still in the app.
      expect(controller.calls, isEmpty);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(controller.calls, ['pause']);
      expect(errors, hasLength(1));

      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    test('the locator provides the media session', () {
      expect(getService<ITtsMediaSession>(), isA<TtsMediaHandler>());
    });
  });
}
