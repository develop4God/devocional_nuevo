import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:devocional_nuevo/controllers/tts_word_tracker.dart';
import 'package:devocional_nuevo/services/tts/utils/tts_chunk_processor.dart';
import 'package:devocional_nuevo/services/tts/utils/tts_duration_estimator.dart';
import 'package:devocional_nuevo/services/tts/voice_settings_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

enum TtsPlayerState { idle, loading, playing, paused, completed, error }

class TtsAudioController {
  final ValueNotifier<TtsPlayerState> state = ValueNotifier<TtsPlayerState>(
    TtsPlayerState.idle,
  );
  // Not final: reattachTts() swaps in a fresh instance to re-claim the
  // shared flutter_tts method channel (see reattachTts).
  FlutterTts flutterTts;
  final VoiceSettingsService _voiceSettingsService;
  late final TtsChunkProcessor _processor;
  String? _currentText;
  String? _fullText;
  String _languageCode = 'es';
  Duration _fullDuration = Duration.zero;
  bool _disposed = false;

  /// Flag to prevent state changes from voice sample playback
  /// Set to true when playing voice samples in VoiceSelector dialog
  bool _isPlayingSample = false;

  /// Flag to prevent modal close during seek operation
  bool _isSeeking = false;

  /// True while play() is flushing the Android TTS queue with stop() just
  /// before the first speak() call.  Guards cancelHandler so the deferred
  /// Android stop event (left over from a previous flutterTts.pause(), which
  /// calls stop() internally on Android) does NOT cancel the new utterance or
  /// reset state to idle during the flush window.
  bool _isPreparingToSpeak = false;

  /// When true, the completion handler is suppressed (intermediate chunk
  /// finished speaking but more chunks remain). Reset to false before the
  /// last chunk so the handler fires normally at the end of playback.
  bool _suppressTtsCompletion = false;

  /// Set by a seek to the end while paused.
  bool _seekedToEnd = false;

  /// True while a seek is restarting playback.
  bool _seekRestarting = false;

  /// The latest seek made during that restart.
  Duration? _queuedSeek;

  /// True from the pause of a seek until its play() is loading.
  bool _pausedToRestart = false;

  /// Whether the current pause only lets a seek restart the voice, so it is
  /// not one the listener asked for.
  bool get isPausedToRestart =>
      _pausedToRestart && state.value != TtsPlayerState.loading;

  /// Guard against concurrent play() invocations caused by rapid button presses
  /// or stress-test scenarios. A second call while one is already running is
  /// silently dropped instead of corrupting the TTS engine state.
  bool _playInProgress = false;

  /// Completes when the [play] call in progress returns.
  Completer<void>? _playInFlight;

  /// Resolves once no [play] call is in progress, so a new one is not dropped.
  /// A multi-chunk play() is still cleaning up when completion is reported.
  Future<void> get playSettled => _playInFlight?.future ?? Future.value();

  /// When true, only the engine can report completion. The progress timer runs
  /// on an estimated duration, so with a slow voice or speed it reaches the end
  /// while the text is still being read; it then holds the position at the end
  /// instead of completing.
  final bool waitForEngineCompletion;

  /// Ends [waitForEngineCompletion] audio whose end the engine never reports,
  /// so it does not stay on playing, and hold the phone awake, for good.
  Timer? _lostEndTimer;

  /// No audio is given up on before this.
  static const Duration minLostEndLimit = Duration(minutes: 10);

  /// Whether the last audio was ended by that limit and not by the engine.
  bool get endedWithoutEngine => _endedWithoutEngine;
  bool _endedWithoutEngine = false;

  /// Creates the instance that takes over the engine's events, see
  /// [reattachTts].
  final FlutterTts Function() _createTts;

  /// Completion events still to come for parts before the last one. Only used
  /// with [waitForEngineCompletion]: the plugin returns from speak() before it
  /// sends the event, so [_suppressTtsCompletion] is off too early.
  int _partCompletionsLeft = 0;

  // Progress notifiers for miniplayer
  final ValueNotifier<Duration> currentPosition = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> totalDuration = ValueNotifier(Duration.zero);
  final ValueNotifier<double> playbackRate = ValueNotifier(1.0);

  /// Tracks the word being spoken and publishes its global character offset.
  /// The controller forwards raw progress events to it and tells it the current
  /// segment. Playback reads [TtsWordTracker.spokenCharOffset] only to resume
  /// when [waitForEngineCompletion] audio outlasts its estimated time.
  final TtsWordTracker wordTracker = TtsWordTracker();

  /// Cadence of the progress timer, and therefore of the position/offset
  /// updates that consumers (e.g. auto-scroll) react to. Named so consumers can
  /// pace their own animations to the same interval instead of guessing.
  static const Duration progressTickInterval = Duration(milliseconds: 500);

  Timer? _progressTimer;
  DateTime? _playStartTime;
  @protected
  Duration accumulatedPosition = Duration.zero;

  // Solo usar los rates permitidos y lógica de VoiceSettingsService
  static const double _defaultMiniRate = 1.0;

  /// Check if currently playing a voice sample (not full content)
  bool get isPlayingSample => _isPlayingSample;

  /// Set sample playback mode
  void setPlayingSample(bool value) {
    _isPlayingSample = value;
  }

  /// Safely update state if controller is not disposed
  void _setStateIfNotDisposed(TtsPlayerState newState) {
    if (newState != TtsPlayerState.playing) _lostEndTimer?.cancel();
    if (_disposed) {
      debugPrint(
        '⚠️ [TTS Controller] Attempted to set state after dispose: $newState',
      );
      return;
    }
    try {
      state.value = newState;
    } catch (e) {
      debugPrint('⚠️ [TTS Controller] Error setting state: $e');
    }
  }

  /// Safely update a [ValueNotifier] if controller is not disposed.
  /// Prevents "ValueNotifier used after dispose" crashes from async callbacks
  /// (e.g. timer ticks or post-await continuations that race with dispose()).
  void _setNotifierIfNotDisposed<T>(ValueNotifier<T> notifier, T value) {
    if (_disposed) return;
    try {
      notifier.value = value;
    } catch (e) {
      debugPrint(
        '⚠️ [TTS Controller] Error setting notifier after dispose: $e',
      );
    }
  }

  TtsAudioController({
    required this.flutterTts,
    required VoiceSettingsService voiceSettingsService,
    TtsChunkProcessor? chunkProcessor,
    this.waitForEngineCompletion = false,
    FlutterTts Function() createTts = FlutterTts.new,
  })  : _voiceSettingsService = voiceSettingsService,
        _createTts = createTts,
        _processor = chunkProcessor ?? TtsChunkProcessor() {
    // Cargar el rate guardado usando VoiceSettingsService
    try {
      _voiceSettingsService.getSavedSpeechRate().then((settingsRate) {
        final miniRate = VoiceSettingsService.settingsToMini[settingsRate] ??
            _voiceSettingsService.getMiniPlayerRate(settingsRate);
        final allowed = VoiceSettingsService.miniPlayerRates;
        final validRate =
            allowed.contains(miniRate) ? miniRate : _defaultMiniRate;
        playbackRate.value = validRate;
        flutterTts.setSpeechRate(
          VoiceSettingsService.miniToSettings[validRate] ?? 0.5,
        );
        debugPrint(
          '🔧 [TTS Controller] Initialized playbackRate: mini=$validRate (settings=${VoiceSettingsService.miniToSettings[validRate] ?? 0.5})',
        );
        if (!allowed.contains(miniRate)) {
          debugPrint(
            '⚠️ [TTS Controller] miniRate $miniRate not allowed - reset to $validRate',
          );
          _voiceSettingsService.setSavedSpeechRate(validRate);
        }
      });
    } catch (e) {
      debugPrint('[TTS Controller] Failed to load playbackRate: $e');
    }
    _registerHandlers();
  }

  /// Re-claims the shared flutter_tts method channel for this controller.
  ///
  /// flutter_tts routes native callbacks to the most recently constructed
  /// [FlutterTts] instance (the constructor sets the handler on a static
  /// channel), so after another page creates its own instance (e.g. the
  /// bible tab) this controller's handlers stop firing. Constructing a fresh
  /// instance re-claims the channel; native TTS state (rate, language) is
  /// engine-side and unaffected.
  ///
  /// The replaced instance needs no teardown: FlutterTts (4.2.5) exposes no
  /// dispose/shutdown API and holds no per-instance native resources — only
  /// handler fields and the static channel — so the old object is simply
  /// garbage-collected.
  void reattachTts() {
    flutterTts = _createTts();
    _registerHandlers();
    debugPrint('🔁 [TTS Controller] Re-attached flutter_tts channel');
  }

  void _registerHandlers() {
    flutterTts.setStartHandler(() {
      debugPrint(
        '🎬 [TTS Controller] ▶️ START HANDLER FIRED - Playback started',
      );
      debugPrint(
        '🎬 [TTS Controller] Previous state: ${state.value}, _isPlayingSample: $_isPlayingSample',
      );

      // CRITICAL: Don't change state when playing voice samples
      // This prevents the mini-player modal from opening during voice selection
      if (_isPlayingSample) {
        debugPrint(
          '🎬 [TTS Controller] ⏭️ Ignoring state change (voice sample)',
        );
        return;
      }

      debugPrint('🎬 [TTS Controller] Changing to PLAYING');
      _setStateIfNotDisposed(TtsPlayerState.playing);
      debugPrint('🎬 [TTS Controller] Starting progress timer...');
      _startProgressTimer();
      debugPrint('🎬 [TTS Controller] Timer started successfully');
    });
    flutterTts.setCompletionHandler(() {
      if (waitForEngineCompletion) {
        // E.g. a voice sample that ends while the content is paused.
        if (state.value != TtsPlayerState.loading &&
            state.value != TtsPlayerState.playing) {
          return;
        }
        if (_partCompletionsLeft > 0) {
          _partCompletionsLeft--;
          return;
        }
      }
      // During multi-chunk speaking, intermediate chunks fire the completion
      // handler when they finish.  Suppress it so we don't stop the timer,
      // set state to completed, or reset accumulatedPosition prematurely.
      if (_suppressTtsCompletion) {
        debugPrint(
          '🔇 [TTS Controller] COMPLETION suppressed (intermediate chunk)',
        );
        return;
      }
      debugPrint(
        '🏁 [TTS Controller] COMPLETION HANDLER - Audio completed, changing state to COMPLETED',
      );
      stopProgressTimer();
      currentPosition.value = totalDuration.value;
      _setStateIfNotDisposed(TtsPlayerState.completed);
      // CRITICAL FIX: Reset accumulated position to allow replay from beginning
      accumulatedPosition = Duration.zero;
      debugPrint(
        '🏁 [TTS Controller] Accumulated position reset to 0 to allow replay from start',
      );
    });
    flutterTts.setCancelHandler(() {
      debugPrint('❌ [TTS Controller] CANCEL HANDLER - Audio cancelled');
      // Guard 1: Suppress during seek or pre-speak flush.
      if (_isSeeking || _isPreparingToSpeak) {
        debugPrint(
          '⏭️ [TTS Controller] Cancel ignored — seek:$_isSeeking preparing:$_isPreparingToSpeak',
        );
        return;
      }
      // The stop of _endWithoutEngine(): the audio stays completed.
      if (_endedWithoutEngine && state.value == TtsPlayerState.completed) {
        return;
      }
      // Guard 2 (belt-and-suspenders): Suppress stale cancels during active setup.
      //
      // - loading: play() is setting up — any cancel here is a stale one from
      //   the preceding pause() call that outlasted the _isPreparingToSpeak window.
      // - paused: flutterTts.pause() calls stop() internally on Android and fires
      //   a cancel AFTER the await returns — must not override paused with idle
      //   or the accumulated position is lost and subsequent play() resumes wrong.
      if (state.value == TtsPlayerState.loading ||
          state.value == TtsPlayerState.paused) {
        debugPrint(
          '⏭️ [TTS Controller] Cancel ignored — state=${state.value} '
          '(stale from preceding pause/stop)',
        );
        return;
      }
      stopProgressTimer();
      _setStateIfNotDisposed(TtsPlayerState.idle);
    });

    // CRITICAL: ErrorHandler must be registered to catch TTS engine failures.
    // Without this, errors (e.g. language not loaded, voice not available) are
    // completely silent and speak() may hang forever without any callback.
    flutterTts.setErrorHandler((dynamic message) {
      debugPrint(
        '❌ [TTS Controller] ERROR HANDLER — message: $message (language: $_languageCode, state: ${state.value})',
      );
      if (!_isPlayingSample) {
        stopProgressTimer();
        _setStateIfNotDisposed(TtsPlayerState.error);
      }
    });

    // ADDITIVE: word-level progress for the auto-scroll highlight. Pure
    // listener — it only publishes the global character offset of the word
    // being spoken and never calls back into playback. [start] is relative to
    // the current speak() call, so add [_spokenBaseOffset] to make it global.
    flutterTts.setProgressHandler((text, start, end, word) {
      if (_isPlayingSample) return;
      wordTracker.onProgress(start);
    });
  }

  void setText(String text, {String languageCode = 'es'}) {
    debugPrint(
      '📝 [TTS Controller] setText llamado con ${text.length} caracteres, idioma: $languageCode',
    );
    _seekedToEnd = false;
    _fullText = text;
    _currentText = text;
    _languageCode = languageCode; // store for voice application in play()
    // Estimar duración solo para UI — delegado a TtsDurationEstimator
    _fullDuration = TtsDurationEstimator.estimate(_fullText!, languageCode);
    totalDuration.value = _fullDuration;
    currentPosition.value = Duration.zero;
    accumulatedPosition = Duration.zero;
    debugPrint(
      '📝 [TTS Controller] Duración total estimada: ${_fullDuration.inSeconds}s',
    );
    debugPrint('📝 [TTS Controller] Posición inicializada a 0:00');
  }

  Future<void> play() async {
    // ── Concurrency guard ─────────────────────────────────────────────────────
    // Under rapid button presses or stress-test scenarios multiple play() calls
    // can arrive before the first one finishes.  A concurrent call would race
    // against the ongoing engine operations (stop/speak/awaitCompletion) and
    // corrupt state.  Drop the second call instead.
    if (_playInProgress) {
      debugPrint(
        '⏭️ [TTS Controller] play() ya en progreso — ignorando llamada concurrente',
      );
      return;
    }
    _playInProgress = true;
    final inFlight = _playInFlight = Completer<void>();

    try {
      await _playInternal();
    } finally {
      _playInProgress = false;
      _playInFlight = null;
      inFlight.complete();
    }
  }

  Future<void> _playInternal() async {
    debugPrint('▶️ [TTS Controller] ========== PLAY() LLAMADO ==========');
    debugPrint('▶️ [TTS Controller] Estado previo: ${state.value.toString()}');
    debugPrint(
      '▶️ [TTS Controller] Posición acumulada: ${accumulatedPosition.inSeconds}s',
    );
    debugPrint(
      '▶️ [TTS Controller] Texto completo: ${_fullText?.length ?? 0} caracteres',
    );

    // ── CRITICAL: Raise guard BEFORE the first await ──────────────────────────
    // On Android, flutterTts.pause() calls tts.stop() internally and fires a
    // cancel event ASYNCHRONOUSLY — sometimes hundreds of ms after the pause()
    // call returns.  If this cancel arrives during getSavedSpeechRate() or
    // setSpeechRate() (which yield to the event loop), the cancel handler would
    // set state = idle, and the abort check below would kill play() before
    // speak() is ever called.
    //
    // By setting _isPreparingToSpeak = true HERE (before any await), the cancel
    // handler suppresses all such stale events for the entire setup window.
    //
    // NOTE: We call flutterTts.stop() inside the guard window to flush the
    // engine to a known-good state.  The cancel from this stop() is safely
    // suppressed by the guard.  The guard is released AFTER the flush and
    // voice application, just before the first speak() call.
    // Hoisted outside the try block so it remains in scope after the try/finally
    bool isMultiChunk = false;

    _isPreparingToSpeak = true;
    _endedWithoutEngine = false;
    _lostEndTimer?.cancel();
    Duration lostEndLimit = minLostEndLimit;

    try {
      // Check _fullText (not _currentText) because we need the full text to calculate resume positions
      if (_fullText == null || _fullText!.isEmpty) {
        debugPrint('❌ [TTS Controller] ERROR: No hay texto para reproducir');
        _setStateIfNotDisposed(TtsPlayerState.error);
        return;
      }

      if (_seekedToEnd) {
        _seekedToEnd = false;
        accumulatedPosition = Duration.zero;
        _setStateIfNotDisposed(TtsPlayerState.completed);
        return;
      }

      // The next chapter starts in loading already. Setting it again below would
      // overwrite the idle state of a stop() that was under way.
      final alreadyLoading = state.value == TtsPlayerState.loading;

      // ── FIX: Unconditionally reset awaitSpeakCompletion to false ─────────────
      // Under stress a previous multi-chunk play() may have set this to true.
      // If a concurrent or interrupted play() never reached the finally block
      // that resets it, the next single-chunk speak() will block on a pending
      // cancel and return "immediately" without producing any audio (silent bug).
      await flutterTts.awaitSpeakCompletion(false);
      _suppressTtsCompletion = false;
      debugPrint(
        '🔄 [TTS Controller] awaitSpeakCompletion reset to false (stress guard)',
      );

      debugPrint('⏳ [TTS Controller] Cambiando estado a LOADING');
      if (!alreadyLoading) {
        _setStateIfNotDisposed(TtsPlayerState.loading);
      }

      // Obtener y aplicar la velocidad guardada usando VoiceSettingsService
      final double settingsRate =
          await _voiceSettingsService.getSavedSpeechRate();
      if (_disposed) return;
      final double miniRate =
          VoiceSettingsService.settingsToMini[settingsRate] ??
              _voiceSettingsService.getMiniPlayerRate(settingsRate);
      playbackRate.value = miniRate;
      final double ttsEngineRate =
          VoiceSettingsService.miniToSettings[miniRate] ?? 0.5;
      debugPrint(
        '🎚️ [TTS Controller] Velocidad aplicada: mini=$miniRate (settings=$ttsEngineRate)',
      );
      await flutterTts.setSpeechRate(ttsEngineRate);

      // Where _currentText starts in _fullText.
      int textOffset = 0;
      final spokenOffset = wordTracker.spokenCharOffset.value;

      // CRITICAL FIX: If resuming from pause (accumulated position > 0),
      // calculate which part of text to speak from accumulated position
      if (accumulatedPosition > Duration.zero &&
          accumulatedPosition < _fullDuration) {
        debugPrint(
          '▶️ [TTS Controller] REANUDANDO desde posición: ${accumulatedPosition.inSeconds}s',
        );

        // Calculate which words to skip based on accumulated position.
        // Use real match positions (not split+rejoin) so the resume offset
        // and the resumed text stay a true substring of _fullText, including
        // its original whitespace/newlines between devotional sections.
        final wordMatches = RegExp(r"\S+").allMatches(_fullText!).toList();
        final fullSeconds =
            _fullDuration.inSeconds > 0 ? _fullDuration.inSeconds : 1;
        final ratio = accumulatedPosition.inSeconds / fullSeconds;
        final skipWords =
            (wordMatches.length * ratio).clamp(0, wordMatches.length).round();

        // Build remaining text as the true suffix of _fullText starting at
        // the skipWords-th word's real character offset.
        final resumeOffset = skipWords < wordMatches.length
            ? wordMatches[skipWords].start
            : _fullText!.length;
        _currentText = _fullText!.substring(resumeOffset);
        textOffset = resumeOffset;

        // Word tracker: this utterance starts partway through the full text.
        wordTracker.beginSegment(resumeOffset);

        // Update position tracking for resume (will be used by _startProgressTimer)
        currentPosition.value = accumulatedPosition;

        debugPrint(
          '▶️ [TTS Controller] Saltando $skipWords/${wordMatches.length} palabras, quedan ${wordMatches.length - skipWords} palabras',
        );
      } else if (waitForEngineCompletion &&
          accumulatedPosition > Duration.zero &&
          spokenOffset > 0 &&
          spokenOffset < _fullText!.length) {
        // Paused after the estimated time ran out: the position no longer says
        // where the voice was, the last spoken word does.
        _currentText = _fullText!.substring(spokenOffset);
        textOffset = spokenOffset;
        wordTracker.beginSegment(spokenOffset);
      } else {
        // Starting fresh from beginning
        debugPrint('▶️ [TTS Controller] INICIANDO desde el principio');
        _currentText = _fullText;
        wordTracker.beginSegment(0);
        accumulatedPosition = Duration.zero;
        currentPosition.value = Duration.zero;
      }

      if (_currentText == null || _currentText!.isEmpty) {
        debugPrint('⚠️ [TTS Controller] _currentText vacío — abortando play()');
        // Nothing left to speak, so the engine will report nothing either.
        if (waitForEngineCompletion) {
          accumulatedPosition = Duration.zero;
          _setStateIfNotDisposed(TtsPlayerState.completed);
        }
        return;
      }

      // 400ms UX-feedback delay. The guard (_isPreparingToSpeak) is already
      // active, so any deferred cancel from the preceding pause() that arrives
      // during this window is suppressed and will NOT fire again.
      await Future.delayed(const Duration(milliseconds: 400));

      if (_disposed) return;
      if (state.value != TtsPlayerState.loading) {
        debugPrint(
          '⚠️ [TTS Controller] State changed during pre-speak setup: ${state.value} — aborting play()',
        );
        return;
      }
      debugPrint(
        '🧹 [TTS Controller] Pre-speak setup complete — proceeding to speak',
      );

      // FLUSH: Reset the engine to a known-good state before speaking.
      // After seek-during-multi-chunk, rapid play/stop cycles, or lifecycle
      // interruptions, the Android TTS engine can enter a "zombie" state where
      // it accepts speak() calls but produces zero audio.  A hard stop() here
      // clears any stale queued utterances and forces the engine to re-init.
      // The cancel event from this stop() is safely suppressed by the
      // _isPreparingToSpeak guard (still true at this point).
      await flutterTts.stop();
      if (_disposed) return;
      debugPrint(
        '🧹 [TTS Controller] Engine flushed (stop under guard) — ready to speak',
      );

      // Apply the saved voice AFTER the flush.  On Android, stop() clears the
      // engine's voice/language settings, so they must be re-applied here —
      // right before the first speak() call — to survive into the utterance.
      try {
        await _voiceSettingsService.applyVoiceToInstance(
          flutterTts,
          _languageCode,
        );
      } catch (e) {
        debugPrint(
          '⚠️ [TTS Controller] applyVoiceToInstance failed for $_languageCode: $e',
        );
      }

      // Right before speaking, because anything that creates a FlutterTts
      // (e.g. the voice picker) takes the events, and then the end of the
      // audio would never be reported.
      if (waitForEngineCompletion) reattachTts();

      // Release the guard now. The stale cancel from pause() was suppressed
      // during the 400ms window (it fires once and is done — no re-fire).
      // The cancel from the flush above is also suppressed by the guard.
      // Releasing here ensures pause()/stop() during multi-chunk speaking are
      // NOT suppressed by this guard.
      _isPreparingToSpeak = false;

      // SAFETY NET: wrap speak() in a timeout.
      // On some Android devices/languages (e.g. Arabic), speak() can hang
      // indefinitely if the TTS engine rejects the request without calling
      // any callback. The timeout prevents the UI from freezing in LOADING.
      final chunks = _processor.splitIntoChunks(_currentText!);
      bool speakTimedOut = false;
      bool speakErrored = false;
      bool lastPartTimedOut = false;
      // Several parts are only waited for, with their own timeout, by speak().
      if (chunks.length == 1) {
        final limit = _slowReadingTime(chunks.single, ttsEngineRate);
        if (limit > lostEndLimit) lostEndLimit = limit;
      }

      // For multi-chunk: tell flutter_tts to block until each utterance
      // actually finishes speaking.  Without this, speak() returns the
      // moment the utterance is *queued* and the next speak() immediately
      // cancels the previous one (the bug the user saw).
      isMultiChunk = chunks.length > 1;
      _partCompletionsLeft = chunks.length - 1;
      int partStart = 0;
      if (isMultiChunk) {
        await flutterTts.awaitSpeakCompletion(true);
        _suppressTtsCompletion = true;
        debugPrint(
          '🔗 [TTS Controller] Multi-chunk mode ON — awaitSpeakCompletion(true), completion suppressed',
        );
      }

      try {
        for (int i = 0; i < chunks.length; i++) {
          if (_disposed) break;
          // Re-check state — user may have paused/stopped between chunks
          if (state.value != TtsPlayerState.loading &&
              state.value != TtsPlayerState.playing) {
            debugPrint(
              '⏹️ [TTS Controller] Chunk loop interrupted — state: ${state.value}',
            );
            break;
          }

          // Un-suppress completion handler before the last chunk so the
          // normal end-of-playback logic (state→completed, timer stop,
          // accumulatedPosition reset) fires when TTS finishes the final chunk.
          if (isMultiChunk && i == chunks.length - 1) {
            _suppressTtsCompletion = false;
            debugPrint(
              '🔓 [TTS Controller] Last chunk — completion handler re-enabled',
            );
          }

          if (waitForEngineCompletion) {
            // Word offsets are relative to the part being spoken.
            partStart = _currentText!.indexOf(chunks[i], partStart);
            wordTracker.beginSegment(textOffset + partStart);
            partStart += chunks[i].length;
          }

          debugPrint(
            '🎤 [TTS Controller] Iniciando speak() chunk ${i + 1}/${chunks.length} '
            '[lang=$_languageCode, ${chunks[i].length}ch, await=$isMultiChunk]',
          );

          // Timeout: when awaitSpeakCompletion is true the Future blocks for
          // the entire utterance duration.  Compute a rate-aware timeout so
          // slow speeds (0.5×) and large chapters (Psalm 119) never time out
          // while the TTS is still actively speaking.
          // When false (single chunk, fire-and-forget) speak() resolves as soon
          // as the utterance is queued, so a short queue-check timeout suffices.
          Duration speakTimeout = isMultiChunk
              ? _processor.chunkTimeout(
                  chunks[i].length,
                  settingsRate: ttsEngineRate,
                )
              : const Duration(seconds: TtsChunkProcessor.kQueueTimeoutSec);
          if (waitForEngineCompletion && isMultiChunk) {
            // chunkTimeout() counts characters, too fast for Japanese, Chinese
            // or Arabic: it would end a part that is still being read.
            final slow = _slowReadingTime(chunks[i], ttsEngineRate);
            if (slow > speakTimeout) speakTimeout = slow;
          }

          try {
            await flutterTts.speak(chunks[i]).timeout(
              speakTimeout,
              onTimeout: () {
                speakTimedOut = true;
                debugPrint(
                  '⚠️ [TTS Controller] speak() TIMED OUT after ${speakTimeout.inSeconds}s — '
                  'chunk ${i + 1}, language: $_languageCode.',
                );
                return 0; // Return value is unused — only speakTimedOut matters
              },
            );
          } catch (e) {
            debugPrint(
              '❌ [TTS Controller] speak() threw exception on chunk ${i + 1}: $e',
            );
            speakErrored = true;
            break;
          }
          debugPrint(
            '🎤 [TTS Controller] Chunk ${i + 1}/${chunks.length} completado — timeout: $speakTimedOut',
          );
          if (speakTimedOut) {
            lastPartTimedOut = isMultiChunk && i == chunks.length - 1;
            break;
          }

          // FIX: Freeze the timer between chunks so inter-chunk dead-zones
          // (TTS engine silent while the next utterance is queued) do NOT
          // count as elapsed playback time.
          if (isMultiChunk && i < chunks.length - 1) {
            _pauseProgressTimer();
            debugPrint(
              '⏸️ [TTS Controller] Inter-chunk timer frozen — '
              'accumulated=${accumulatedPosition.inSeconds}s '
              '(chunk ${i + 1}/${chunks.length} done)',
            );
          }
        }
      } finally {
        // Cleanup: restore fire-and-forget mode so other callers (seek,
        // cyclePlaybackRate) are not affected, and clear the suppression flag.
        // Guaranteed even if speak() throws synchronously.
        if (isMultiChunk) {
          await flutterTts.awaitSpeakCompletion(false);
          debugPrint(
            '🔗 [TTS Controller] Multi-chunk mode OFF — awaitSpeakCompletion(false)',
          );
        }
        _suppressTtsCompletion = false;
      }

      if (waitForEngineCompletion &&
          lastPartTimedOut &&
          state.value == TtsPlayerState.playing) {
        _endWithoutEngine();
        return;
      }

      if (speakTimedOut || speakErrored) {
        debugPrint(
          '❌ [TTS Controller] speak() failed — transitioning to ERROR state (timedOut: $speakTimedOut, errored: $speakErrored)',
        );
        _setStateIfNotDisposed(TtsPlayerState.error);
        return;
      }
    } finally {
      // Belt-and-suspenders: ensure guard is always released even on early
      // return (disposed check, state-change abort, empty text, etc.).
      _isPreparingToSpeak = false;
    }

    if (state.value == TtsPlayerState.loading) {
      debugPrint('▶️ [TTS Controller] Cambiando estado de LOADING a PLAYING');
      _setStateIfNotDisposed(TtsPlayerState.playing);

      // CRITICAL FIX: Iniciar el timer manualmente ya que el START HANDLER
      // no siempre se dispara en todas las plataformas al reanudar
      debugPrint('⏱️ [TTS Controller] Iniciando timer manualmente (fallback)');
      _startProgressTimer();
    }

    if (!_disposed &&
        waitForEngineCompletion &&
        state.value == TtsPlayerState.playing) {
      _lostEndTimer = Timer(lostEndLimit, _endWithoutEngine);
    }

    debugPrint('▶️ [TTS Controller] Estado final: ${state.value.toString()}');
    debugPrint('▶️ [TTS Controller] ========== FIN PLAY() ==========');
  }

  /// Twice the estimated time of [text] at [engineRate], where 0.5 is normal
  /// speed, so that a slow voice is never cut off.
  Duration _slowReadingTime(String text, double engineRate) =>
      TtsDurationEstimator.estimate(text, _languageCode) * (1 / engineRate);

  void _endWithoutEngine() {
    if (_disposed || state.value != TtsPlayerState.playing) return;
    debugPrint('⚠️ [TTS Controller] The engine never reported the end');
    _endedWithoutEngine = true;
    complete();
    // In case it is still speaking: nothing on screen could stop it now.
    unawaited(flutterTts.stop());
  }

  Future<void> pause() async {
    debugPrint('⏸️ [TTS Controller] ========== PAUSE() LLAMADO ==========');
    debugPrint('⏸️ [TTS Controller] Estado previo: ${state.value.toString()}');
    debugPrint(
      '⏸️ [TTS Controller] Posición actual antes de pausar: ${currentPosition.value.inSeconds}s',
    );

    // Add validation logging for debugging StringIndexOutOfBoundsException
    debugPrint(
      '⏸️ [TTS Controller] _currentText length: ${_currentText?.length ?? 0}',
    );
    debugPrint(
      '⏸️ [TTS Controller] _fullText length: ${_fullText?.length ?? 0}',
    );

    // Workaround: Detect multibyte characters that cause native crashes
    if (_currentText != null && _currentText!.length > 50) {
      final byteLength = utf8.encode(_currentText!).length;
      final ratio = byteLength / _currentText!.length;

      if (ratio > 1.5) {
        debugPrint(
          '⚠️ [TTS Controller] Multibyte ratio: $ratio (${_currentText!.length} chars → $byteLength bytes)',
        );
        debugPrint(
          '⚠️ [TTS Controller] Using stop() with position preservation instead of pause()',
        );

        // CRITICAL FIX: Preserve position before stopping
        // This allows resume to continue from current position
        final positionBeforeStop = currentPosition.value;

        await flutterTts.stop();

        // SAFEGUARD: controller may have been disposed during the await.
        if (_disposed) return;

        // Set state to paused (not idle) to indicate we can resume
        _setStateIfNotDisposed(TtsPlayerState.paused);
        _pauseProgressTimer();

        // Preserve the position for resume
        if (positionBeforeStop > accumulatedPosition) {
          accumulatedPosition = positionBeforeStop;
        }

        debugPrint(
          '⏸️ [TTS Controller] Position preserved: ${accumulatedPosition.inSeconds}s for multibyte text',
        );
        debugPrint('⏸️ [TTS Controller] ========== FIN PAUSE() ==========');
        return;
      }
    }

    try {
      await flutterTts.pause();
      // SAFEGUARD: controller may have been disposed during the await.
      if (_disposed) return;
      _setStateIfNotDisposed(TtsPlayerState.paused);
      _pauseProgressTimer();

      // CRITICAL: Fallback position capture for test environments or edge cases
      if (currentPosition.value > accumulatedPosition) {
        accumulatedPosition = currentPosition.value;
        debugPrint(
          '⏸️ [TTS Controller] Capturada posición actual en pause: ${accumulatedPosition.inSeconds}s',
        );
      }

      debugPrint('⏸️ [TTS Controller] Estado final: ${state.value.toString()}');
      debugPrint(
        '⏸️ [TTS Controller] Posición acumulada guardada: ${accumulatedPosition.inSeconds}s',
      );
    } catch (e, stackTrace) {
      debugPrint('❌ [TTS Controller] ERROR en pause(): $e');
      debugPrint('❌ [TTS Controller] Stack trace: $stackTrace');
      // Even if pause fails, update state to paused to maintain consistency
      if (_disposed) return;
      _setStateIfNotDisposed(TtsPlayerState.paused);
      _pauseProgressTimer();
      // Capture position even on error
      if (currentPosition.value > accumulatedPosition) {
        accumulatedPosition = currentPosition.value;
      }
    }

    debugPrint('⏸️ [TTS Controller] ========== FIN PAUSE() ==========');
  }

  Future<void> stop() async {
    debugPrint(
      '[TTS Controller] stop() llamado, estado previo: ${state.value.toString()}',
    );
    await flutterTts.stop();
    // SAFEGUARD: dispose() may have been called while we were awaiting
    // flutterTts.stop() (e.g. widget tree disposed during async gap).
    // Writing to a disposed ValueNotifier throws a Fatal Exception — bail out.
    if (_disposed) {
      debugPrint(
        '[TTS Controller] stop() — controller disposed, skipping state update',
      );
      return;
    }
    _setStateIfNotDisposed(TtsPlayerState.idle);
    stopProgressTimer();
    _setNotifierIfNotDisposed(currentPosition, Duration.zero);
    accumulatedPosition = Duration.zero;
    _seekedToEnd = false;
    wordTracker.reset();
    debugPrint('[TTS Controller] estado actual: ${state.value.toString()}');
  }

  void complete() {
    debugPrint(
      '[TTS Controller] complete() llamado, estado previo: ${state.value.toString()}',
    );
    stopProgressTimer();
    _setStateIfNotDisposed(TtsPlayerState.completed);
    _setNotifierIfNotDisposed(currentPosition, totalDuration.value);
    accumulatedPosition = Duration.zero;
    debugPrint('[TTS Controller] estado actual: ${state.value.toString()}');
  }

  void error() {
    debugPrint(
      '[TTS Controller] error() llamado, estado previo: ${state.value.toString()}',
    );
    _setStateIfNotDisposed(TtsPlayerState.error);
    stopProgressTimer();
    debugPrint('[TTS Controller] estado actual: ${state.value.toString()}');
  }

  /// Exponer los rates permitidos desde VoiceSettingsService
  List<double> get supportedRates => VoiceSettingsService.miniPlayerRates;

  // Progress timer helpers  // Progress timer helpers
  void _startProgressTimer() {
    debugPrint(
      '⏱️ [TTS Controller] ========== INICIANDO TIMER DE PROGRESO ==========',
    );

    // Si el timer ya está corriendo, no reiniciarlo
    if (_progressTimer != null && _progressTimer!.isActive) {
      debugPrint(
        '⏱️ [TTS Controller] ⚠️ Timer ya está activo, saltando reinicio',
      );
      return;
    }

    _progressTimer?.cancel();
    debugPrint('⏱️ [TTS Controller] Timer anterior cancelado (si existía)');

    // CRITICAL FIX: Reset play start time to NOW when starting/resuming timer
    // This ensures we calculate elapsed time correctly from this point forward
    _playStartTime = clock.now();
    debugPrint(
      '⏱️ [TTS Controller] Hora de inicio: ${_playStartTime!.toIso8601String()}',
    );
    debugPrint(
      '⏱️ [TTS Controller] Posición acumulada: ${accumulatedPosition.inSeconds}s',
    );
    debugPrint(
      '⏱️ [TTS Controller] Duración total: ${totalDuration.value.inSeconds}s',
    );

    _progressTimer = Timer.periodic(progressTickInterval, (_) {
      // SAFEGUARD: bail out immediately if the controller was disposed between
      // when this tick was queued and when it actually runs.  Without this
      // guard, writing to a disposed ValueNotifier throws a Fatal Exception.
      if (_disposed) {
        _progressTimer?.cancel();
        return;
      }

      final now = clock.now();
      // Calculate elapsed time from when playback started, plus any accumulated position
      final elapsed = now.difference(_playStartTime!) + accumulatedPosition;

      debugPrint(
        '⏱️ [TTS Controller] TICK - Posición: ${elapsed.inSeconds}s / ${totalDuration.value.inSeconds}s',
      );

      if (elapsed >= totalDuration.value) {
        debugPrint('⏱️ [TTS Controller] Llegó al final - deteniendo timer');
        _setNotifierIfNotDisposed(currentPosition, totalDuration.value);
        stopProgressTimer();
        if (waitForEngineCompletion) {
          // Keeps the position at the end if a later chunk restarts the timer.
          accumulatedPosition = totalDuration.value;
          return;
        }
        // CRITICAL FIX: Set state to completed to trigger "heard" stats
        debugPrint('✅ [TTS Controller] Setting state to COMPLETED');
        _setStateIfNotDisposed(TtsPlayerState.completed);
      } else {
        _setNotifierIfNotDisposed(currentPosition, elapsed);
      }
    });

    debugPrint('⏱️ [TTS Controller] Timer creado y corriendo cada 500ms');
    debugPrint('⏱️ [TTS Controller] ========== TIMER INICIADO ==========');
  }

  @protected
  void startProgressTimer() {
    _startProgressTimer();
  }

  void _pauseProgressTimer() {
    _progressTimer?.cancel();
    // CRITICAL FIX: Accumulate the elapsed time from current session
    // This preserves the playback position for resume
    if (_playStartTime != null) {
      final sessionElapsed = clock.now().difference(_playStartTime!);
      accumulatedPosition += sessionElapsed;
      debugPrint(
        '[TTS Controller] Pausing timer - session elapsed: ${sessionElapsed.inSeconds}s, total accumulated: ${accumulatedPosition.inSeconds}s',
      );
      _playStartTime = null;
    } else {
      debugPrint(
        '[TTS Controller] Pausing timer - no active session, accumulated remains: ${accumulatedPosition.inSeconds}s',
      );
    }
  }

  @protected
  void stopProgressTimer() {
    _progressTimer?.cancel();
    _progressTimer = null;
    _playStartTime = null;
  }

  // Seek within estimated duration
  Future<void> seek(Duration position) async {
    debugPrint(
      '⏩ [TTS Controller] ========== SEEK LLAMADO: ${position.inSeconds}s ==========',
    );
    if (position < Duration.zero) position = Duration.zero;
    // If we have a full duration (from setText), ensure bounds against full duration
    if (_fullDuration == Duration.zero) {
      // nothing to seek
      debugPrint('⏩ [TTS Controller] No hay duración, abortando seek');
      return;
    }

    if (position > _fullDuration) position = _fullDuration;

    if (waitForEngineCompletion) {
      await _seekThroughPlay(position);
      return;
    }

    // Calculate proportion and estimate words to skip. Use real match
    // positions (not split+rejoin) so the seek offset and the resumed text
    // stay a true substring of _fullText, including its original
    // whitespace/newlines between devotional sections.
    final fullText = _fullText ?? '';
    final wordMatches = RegExp(r"\S+").allMatches(fullText).toList();
    final fullSeconds =
        _fullDuration.inSeconds > 0 ? _fullDuration.inSeconds : 1;
    final ratio = position.inSeconds / fullSeconds;
    final skipWords =
        (wordMatches.length * ratio).clamp(0, wordMatches.length).round();

    // Build remaining text as the true suffix of _fullText starting at the
    // skipWords-th word's real character offset.
    final seekOffset = skipWords < wordMatches.length
        ? wordMatches[skipWords].start
        : fullText.length;
    final remainingText = fullText.substring(seekOffset);

    // Update current text and durations
    _currentText = remainingText;
    // Word tracker: after a seek the utterance starts partway through.
    wordTracker.beginSegment(seekOffset);
    // Keep totalDuration as the full duration for UI slider consistency
    totalDuration.value = _fullDuration;
    currentPosition.value = position;
    accumulatedPosition = position;
    _playStartTime = clock.now();

    // If currently playing, restart TTS from the remaining text
    if (state.value == TtsPlayerState.playing) {
      debugPrint(
        '⏩ [TTS Controller] Estado es PLAYING, reiniciando desde nueva posición',
      );
      // Set seek flag to prevent cancel handler from changing state
      _isSeeking = true;

      try {
        // flutter_tts doesn't have robust seek; stop and speak remaining text
        await flutterTts.stop();
        if (_disposed) return;

        // FIX: apply current speech rate from VoiceSettingsService (settings-scale, not mini)
        final settingsRate =
            VoiceSettingsService.miniToSettings[playbackRate.value] ?? 0.5;
        await flutterTts.setSpeechRate(settingsRate);

        if (_currentText != null && _currentText!.isNotEmpty) {
          await flutterTts.speak(_currentText!);
          debugPrint(
            '⏩ [TTS Controller] Reproducción reiniciada desde nueva posición',
          );
        }
        // progress timer will sync from the start handler
      } finally {
        _isSeeking = false;
        debugPrint('⏩ [TTS Controller] Flag de seek reseteada');
      }
    } else {
      debugPrint(
        '⏩ [TTS Controller] Estado no es PLAYING, solo actualizando posición',
      );
    }

    debugPrint('⏩ [TTS Controller] ========== FIN SEEK ==========');
  }

  /// Seek for [waitForEngineCompletion]: restarts through [play], which keeps
  /// track of the parts, and completes when there is nothing left to speak.
  Future<void> _seekThroughPlay(Duration position) async {
    // A play() that has not reached the engine yet, whatever the state says,
    // or one still loading after it did.
    final playLoading =
        (_isPreparingToSpeak && state.value != TtsPlayerState.playing) ||
            (_playInProgress && state.value == TtsPlayerState.loading);
    if (_seekRestarting || playLoading) {
      // The play under way already chose its text: apply this one after it.
      _queuedSeek = position;
      currentPosition.value = position;
      if (!_seekRestarting) {
        _seekRestarting = true;
        state.addListener(_onSeekRestartState);
      }
      return;
    }
    final wasPlaying = state.value == TtsPlayerState.playing;
    if (wasPlaying) {
      _seekRestarting = true;
      _pausedToRestart = true;
      await pause();
      await playSettled;
      // Stopped, or resumed by another tap, meanwhile.
      if (_disposed || state.value != TtsPlayerState.paused) {
        _endSeekRestart();
        return;
      }
      position = _queuedSeek ?? position;
      _queuedSeek = null;
    }
    // The last spoken word no longer says where to resume.
    wordTracker.reset();
    // While paused, the next play() finishes instead of starting over.
    _seekedToEnd = state.value == TtsPlayerState.paused &&
        !wasPlaying &&
        position >= _fullDuration;
    currentPosition.value = position;
    accumulatedPosition = position;
    if (!wasPlaying) return;

    if (position < _fullDuration) {
      state.addListener(_onSeekRestartState);
      await play();
    } else {
      _endSeekRestart();
      accumulatedPosition = Duration.zero;
      _setStateIfNotDisposed(TtsPlayerState.completed);
    }
  }

  /// The play a seek waits for has started once the state leaves loading.
  void _onSeekRestartState() {
    if (state.value == TtsPlayerState.loading) {
      _pausedToRestart = false;
      return;
    }
    final queued = _queuedSeek;
    _endSeekRestart();
    if (queued == null) return;
    if (state.value == TtsPlayerState.playing) {
      unawaited(seek(queued));
    } else if (state.value == TtsPlayerState.paused) {
      // Paused while loading: that play() may still start the old text.
      unawaited(playSettled.then((_) => _applyAfterPause(queued)));
    }
  }

  Future<void> _applyAfterPause(Duration position) async {
    if (_disposed) return;
    if (state.value == TtsPlayerState.paused ||
        state.value == TtsPlayerState.playing) {
      await seek(position);
    }
  }

  void _endSeekRestart() {
    if (_disposed) return;
    state.removeListener(_onSeekRestartState);
    _seekRestarting = false;
    _pausedToRestart = false;
    _queuedSeek = null;
  }

  // Cycle playback rate usando solo VoiceSettingsService
  // FIX: NO recalcular duración - mantener siempre a velocidad 1.0x
  Future<void> cyclePlaybackRate() async {
    try {
      final voiceService = _voiceSettingsService;
      debugPrint('🔁 [TTS Controller] Delegando ciclo a VoiceSettingsService');

      // Guardamos posición actual para mantenerla después del cambio
      final textBefore = _fullText;
      // A play() under way may already have the old rate.
      final startedLoading =
          _playInProgress && state.value == TtsPlayerState.loading;
      final Duration previousPosition = currentPosition.value;

      // cyclePlaybackRate aplicará el rate en el motor y devolverá el siguiente mini rate
      final next = await voiceService.cyclePlaybackRate(
        currentMiniRate: playbackRate.value,
        ttsOverride: flutterTts,
      );

      debugPrint('🔄 VoiceSettingsService devolvió nextMini=$next');

      // Actualizamos el notifier del mini rate
      final double oldMini = playbackRate.value;
      playbackRate.value = next;

      // Obtener el valor que se aplica al motor (settings-scale)
      final double newSettingsRate = voiceService.getSettingsRateForMini(next);

      // FIX: NO recalcular duración - mantener _fullDuration sin cambios
      // La duración siempre refleja tiempo a velocidad 1.0x

      // Keep the position without ratio adjustments. A text loaded during
      // the await (the next chapter) keeps its own position.
      if (_fullText == textBefore) {
        currentPosition.value = previousPosition;
        accumulatedPosition = previousPosition;
      }

      debugPrint(
        '🔧 [TTS Controller] Duración FIJA: ${_fullDuration.inSeconds}s (no recalculada), pos=${previousPosition.inSeconds}s',
      );

      // Si está reproduciendo, reiniciar el audio para aplicar nueva velocidad inmediatamente
      // With engine completion the caller pauses a playing voice first. A play()
      // that was loading is restarted by a seek, which waits for it to start.
      if (waitForEngineCompletion &&
          startedLoading &&
          // A queued drag restarts anyway, and a position at the end would
          // finish a voice that is slower than the estimate.
          _queuedSeek == null &&
          currentPosition.value < _fullDuration &&
          (state.value == TtsPlayerState.loading ||
              state.value == TtsPlayerState.playing)) {
        unawaited(seek(currentPosition.value));
      }

      if (!waitForEngineCompletion && state.value == TtsPlayerState.playing) {
        debugPrint(
          '[TTS Controller] Reiniciando reproducción para aplicar nueva velocidad: mini=$next (settings=$newSettingsRate)',
        );
        // Set flag to prevent cancel handler from changing state during speed change
        _isSeeking = true;

        // Detener utterance actual
        await flutterTts.stop();
        // Asegurar que el motor use el nuevo settings-rate (aunque voiceService ya lo aplicó, lo reafirmamos)
        try {
          await flutterTts.setSpeechRate(newSettingsRate);
        } catch (e) {
          debugPrint('⚠️ [TTS Controller] setSpeechRate tras ciclo falló: $e');
        }

        // Hablar el texto restante (flutter_tts no soporta seek interno robusto)
        if (_currentText != null && _currentText!.isNotEmpty) {
          // Re-lanzar la reproducción desde el texto actual
          await flutterTts.speak(_currentText!);
          // Reiniciar temporizador de progreso
          _playStartTime = clock.now();
          _startProgressTimer();
        }

        // Reset flag after operation completes
        _isSeeking = false;
      }

      debugPrint(
        '🔄 [TTS Controller] Rate cambiado: $oldMini -> $next (aplicado settings=$newSettingsRate)',
      );
    } catch (e) {
      debugPrint('❌ [TTS Controller] cyclePlaybackRate falló: $e');
    }
  }

  void dispose() {
    _disposed = true;
    _lostEndTimer?.cancel();
    unawaited(flutterTts.stop());
    state.dispose();
    currentPosition.dispose();
    totalDuration.dispose();
    playbackRate.dispose();
    wordTracker.dispose();
    stopProgressTimer();
  }
}
