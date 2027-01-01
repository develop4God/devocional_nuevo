import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:clock/clock.dart';
import 'package:devocional_nuevo/controllers/tts_audio_controller.dart';
import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/services/i_tts_audio_focus.dart';
import 'package:devocional_nuevo/services/i_tts_media_session.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, debugPrint;

/// Mirrors the attached [TtsAudioController] into the system media session and
/// forwards its commands. All playback logic stays in the controller.
class TtsMediaHandler extends BaseAudioHandler implements ITtsMediaSession {
  TtsMediaHandler({
    Future<void> Function(TtsMediaHandler handler)? startService,
    String Function(String key)? translate,
    void Function(Object error, StackTrace stack)? reportError,
    required ITtsAudioFocus audioFocus,
  })  : _startService = startService ?? _startAudioService,
        _translate = translate ?? ((key) => key.tr()),
        _reportError = reportError,
        _audioFocus = audioFocus {
    audioFocus.interruptions.listen((_) => unawaited(pause()));
  }

  /// A position further than this from the one the system extrapolates is a
  /// jump (seek) and gets published.
  static const _jumpThreshold = Duration(seconds: 2);

  final Future<void> Function(TtsMediaHandler handler) _startService;
  final String Function(String key) _translate;
  final void Function(Object error, StackTrace stack)? _reportError;
  final ITtsAudioFocus _audioFocus;

  /// Pauses when the app is left. Only set when the media service failed to
  /// start: without controls, nothing could stop the voice from outside.
  AppLifecycleListener? _pauseOnLeave;

  TtsAudioController? _controller;
  String Function()? _title;
  void Function()? _onStop;

  /// Whether the audio focus was asked for and not yet released.
  bool _focused = false;

  Duration _publishedPosition = Duration.zero;
  DateTime _publishedAt = clock.now();
  bool _publishedAdvancing = false;

  /// A pause that arrived while the controller could not take it: during a
  /// seek's restart, or between two chapters.
  bool _pendingPause = false;

  static Future<void> _startAudioService(TtsMediaHandler handler) =>
      AudioService.init(
        builder: () => handler,
        config: const AudioServiceConfig(
          androidNotificationChannelId:
              'com.develop4god.devocional_nuevo.channel.tts',
          // The app name, as in android:label.
          androidNotificationChannelName: 'Devocionales Cristianos',
          androidNotificationIcon: 'drawable/ic_stat_tts',
          androidResumeOnClick: false,
        ),
      );

  @override
  Future<void> init() async {
    try {
      await _startService(this);
    } catch (e, stack) {
      debugPrint('[TtsMediaHandler] Media controls unavailable: $e');
      _pauseOnLeave ??= AppLifecycleListener(onHide: () => unawaited(pause()));
      _reportError?.call(e, stack);
    }
  }

  @override
  void attach(
    TtsAudioController controller, {
    required String Function() title,
    void Function()? onStop,
  }) {
    if (!identical(_controller, controller)) {
      final previous = _controller;
      _unlisten();
      _controller = controller;
      _pendingPause = false;
      // The voice engine is shared: only one controller may own it.
      if (previous != null && _isBusy(previous.state.value)) {
        unawaited(previous.stop());
      }
      controller.state.addListener(_publish);
      controller.currentPosition.addListener(_publishJump);
      controller.totalDuration.addListener(_publish);
      controller.playbackRate.addListener(_publish);
    }
    _title = title;
    _onStop = onStop;
    _publish();
  }

  @override
  void detach(TtsAudioController controller) {
    if (!identical(_controller, controller)) return;
    _unlisten();
    _controller = null;
    _title = null;
    _onStop = null;
    _clear();
  }

  static bool _isBusy(TtsPlayerState state) =>
      state == TtsPlayerState.loading ||
      state == TtsPlayerState.playing ||
      state == TtsPlayerState.paused;

  void _unlisten() {
    final controller = _controller;
    if (controller == null) return;
    controller.state.removeListener(_publish);
    controller.currentPosition.removeListener(_publishJump);
    controller.totalDuration.removeListener(_publish);
    controller.playbackRate.removeListener(_publish);
  }

  void _publishJump() {
    final controller = _controller;
    if (controller == null) return;
    final expected = _publishedAdvancing
        ? _publishedPosition + clock.now().difference(_publishedAt)
        : _publishedPosition;
    if ((controller.currentPosition.value - expected).abs() > _jumpThreshold) {
      _publish();
    }
  }

  void _publish() {
    final controller = _controller;
    if (controller == null) return;
    final state = controller.state.value;
    // The page either goes on to the next text (loading) or detaches.
    if (state == TtsPlayerState.completed) return;
    if (state == TtsPlayerState.idle || state == TtsPlayerState.error) {
      _clear();
      return;
    }
    if (controller.isPausedToRestart) {
      // The pause of a seek must not reach the system, or the foreground
      // service would be dropped.
      if (!_pendingPause || state != TtsPlayerState.paused) return;
    } else if (_pendingPause && state != TtsPlayerState.paused) {
      _pendingPause = false;
      unawaited(controller.pause());
      return;
    }

    _publishMediaItem(controller);

    final playing = state != TtsPlayerState.paused;
    _publishedPosition = controller.currentPosition.value;
    _publishedAt = clock.now();
    _publishedAdvancing = state == TtsPlayerState.playing;
    playbackState.add(
      PlaybackState(
        controls: [
          playing
              ? MediaControl.pause
                  .copyWith(label: _translate('media_controls.pause'))
              : MediaControl.play
                  .copyWith(label: _translate('media_controls.play')),
          MediaControl.stop.copyWith(label: _translate('media_controls.stop')),
        ],
        androidCompactActionIndices: const [0, 1],
        systemActions: const {MediaAction.seek},
        processingState: state == TtsPlayerState.loading
            ? AudioProcessingState.loading
            : AudioProcessingState.ready,
        playing: playing,
        updatePosition: _publishedPosition,
      ),
    );
    _setFocus(playing);
  }

  void _setFocus(bool wanted) {
    if (wanted == _focused) return;
    _focused = wanted;
    unawaited(wanted ? _requestFocus() : _releaseFocus());
  }

  Future<void> _requestFocus() async {
    try {
      // Denied during a call, for instance.
      if (!await _audioFocus.request() && _focused) await pause();
    } catch (e) {
      debugPrint('[TtsMediaHandler] Audio focus not requested: $e');
    }
  }

  Future<void> _releaseFocus() async {
    try {
      await _audioFocus.release();
    } catch (e) {
      debugPrint('[TtsMediaHandler] Audio focus not released: $e');
    }
  }

  void _publishMediaItem(TtsAudioController controller) {
    final title = _title?.call() ?? '';
    final duration = controller.totalDuration.value;
    final current = mediaItem.value;
    if (current?.title == title && current?.duration == duration) return;
    mediaItem.add(
      MediaItem(
        id: 'tts',
        title: title,
        artist: _translate('app.title'),
        duration: duration,
      ),
    );
  }

  /// An idle processing state removes the notification and the service.
  void _clear() {
    _publishedAdvancing = false;
    _publishedPosition = Duration.zero;
    _pendingPause = false;
    playbackState.add(PlaybackState());
    _setFocus(false);
  }

  // Commands do not wait for the controller's play() or seek(): with a long
  // text they only return once it has been read.

  @override
  Future<void> play() async {
    final controller = _controller;
    _pendingPause = false;
    // A seek is about to start it again.
    if (controller != null && controller.isPausedToRestart) return;
    // play() on a playing controller would start over, and one during a voice
    // sample would talk over it.
    if (controller == null ||
        controller.isPlayingSample ||
        controller.state.value != TtsPlayerState.paused) {
      return;
    }
    unawaited(controller.play());
  }

  @override
  Future<void> pause() async {
    final controller = _controller;
    if (controller == null) return;
    final state = controller.state.value;
    // Nothing to pause yet: apply it if the next chapter starts loading.
    if (state == TtsPlayerState.completed) {
      _pendingPause = true;
      return;
    }
    // Paused only to restart from the new position: pause the restart.
    if (controller.isPausedToRestart) {
      _pendingPause = true;
      _publish();
      return;
    }
    if (state != TtsPlayerState.playing && state != TtsPlayerState.loading) {
      return;
    }
    await controller.pause();
  }

  @override
  Future<void> stop() async {
    final onStop = _onStop;
    await _controller?.stop();
    _clear();
    onStop?.call();
  }

  @override
  Future<void> seek(Duration position) async {
    final controller = _controller;
    if (controller == null) return;
    unawaited(controller.seek(position));
  }

  @override
  Future<void> onNotificationDeleted() => stop();

  /// The app was swiped away: keep reading, but drop a paused notification.
  @override
  Future<void> onTaskRemoved() async {
    final state = _controller?.state.value;
    if (state == TtsPlayerState.playing || state == TtsPlayerState.loading) {
      return;
    }
    await stop();
  }
}
