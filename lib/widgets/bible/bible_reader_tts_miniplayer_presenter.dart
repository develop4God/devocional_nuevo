import 'dart:async';

import 'package:bible_reader_core/bible_reader_core.dart';
import 'package:devocional_nuevo/controllers/tts_audio_controller.dart';
import 'package:devocional_nuevo/services/i_analytics_service.dart';
import 'package:devocional_nuevo/services/tts/bible_reader_tts_text_builder.dart';
import 'package:devocional_nuevo/widgets/tts_miniplayer_modal.dart';
import 'package:devocional_nuevo/widgets/voice_selector_dialog.dart';
import 'package:flutter/material.dart';

/// Presents and manages the TTS mini-player modal for Bible Reader, and is the
/// one place where Bible audio is loaded, started and logged.
///
/// Encapsulates showing/hiding the [TtsMiniplayerModal], preventing
/// duplicate modals, and coordinating the voice selector dialog. The page's
/// play button goes through [playAndLog] too, so a play is logged the same way
/// from both.
///
/// Works with [TtsAudioController] for playback state and
/// [BibleReaderTtsTextBuilder] for text formatting.
///
/// All dependencies ([IAnalyticsService]) are injected at construction time
/// — no inline [getService] calls inside handlers or closures.
class BibleReaderTtsMiniplayerPresenter {
  final TtsAudioController ttsAudioController;

  /// Injected analytics service — resolved once by the page, not inline.
  final IAnalyticsService _analyticsService;

  /// Optional callback that shows the voice selector dialog.
  ///
  /// Receives `(BuildContext context, String languageCode, String sampleText)`.
  /// When provided, both the miniplayer voice button and the page's
  /// first-time flow delegate to this single implementation, eliminating
  /// the duplicate-path tech debt.
  final Future<void> Function(BuildContext, String, String)?
      onShowVoiceSelector;

  /// Whether the TTS mini-player modal is currently visible.
  /// Delegates to [_shouldAutoCloseOnCompletion] as the single source of truth
  /// for modal presence — avoids a redundant boolean that can desync.
  bool get isShowing => _shouldAutoCloseOnCompletion;

  /// Track whether the modal is currently showing.
  /// Set to true when the modal opens, false when closed or user dismisses.
  /// Prevents duplicate modals and duplicate pop attempts.
  bool _shouldAutoCloseOnCompletion = false;

  /// Passage whose text is loaded into TTS. The reader may have moved on since.
  ({String? translation, String? book, int? chapter})? _loadedPassage;

  BibleReaderTtsMiniplayerPresenter({
    required this.ttsAudioController,
    required IAnalyticsService analyticsService,
    this.onShowVoiceSelector,
  }) : _analyticsService = analyticsService;

  /// Show the TTS mini-player modal for the current Bible chapter.
  ///
  /// [getCurrentState] should return the current BibleReaderState.
  void showMiniplayerModal(
    BuildContext context,
    BibleReaderState Function() getCurrentState,
  ) {
    if (!context.mounted || _shouldAutoCloseOnCompletion) return;

    _shouldAutoCloseOnCompletion = true;

    showModalBottomSheet(
      context: context,
      isDismissible: true,
      enableDrag: true,
      isScrollControlled: false,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        return ValueListenableBuilder<TtsPlayerState>(
          valueListenable: ttsAudioController.state,
          builder: (context, state, _) {
            debugPrint('[BibleTtsMiniplayerModal] 🎵 State changed to: $state');
            if (state == TtsPlayerState.completed &&
                _shouldAutoCloseOnCompletion) {
              debugPrint(
                '[BibleTtsMiniplayerModal] ✅ TTS Completed - Scheduling modal close',
              );
              WidgetsBinding.instance.addPostFrameCallback((_) {
                // Only close if:
                // 1. Auto-close is still enabled (user didn't explicitly close)
                // 2. Navigator can still pop (modal is still in the stack)
                if (_shouldAutoCloseOnCompletion && Navigator.canPop(ctx)) {
                  debugPrint(
                    '[BibleTtsMiniplayerModal] 🔚 Closing modal via Navigator.pop()',
                  );
                  _shouldAutoCloseOnCompletion = false;
                  Navigator.of(ctx).pop();
                } else {
                  debugPrint(
                    '[BibleTtsMiniplayerModal] ⚠️ Modal already closing or user dismissed — skipping pop',
                  );
                }
              });
            }

            return ValueListenableBuilder<Duration>(
              valueListenable: ttsAudioController.currentPosition,
              builder: (context, currentPos, __) {
                return ValueListenableBuilder<Duration>(
                  valueListenable: ttsAudioController.totalDuration,
                  builder: (context, totalDur, ___) {
                    return ValueListenableBuilder<double>(
                      valueListenable: ttsAudioController.playbackRate,
                      builder: (context, rate, ____) {
                        return TtsMiniplayerModal(
                          positionListenable:
                              ttsAudioController.currentPosition,
                          totalDurationListenable:
                              ttsAudioController.totalDuration,
                          stateListenable: ttsAudioController.state,
                          playbackRateListenable:
                              ttsAudioController.playbackRate,
                          playbackRates: ttsAudioController.supportedRates,
                          onStop: () {
                            ttsAudioController.stop();
                            _shouldAutoCloseOnCompletion = false;
                            if (Navigator.canPop(ctx)) {
                              Navigator.of(ctx).pop();
                            }
                          },
                          onSeek: (d) => ttsAudioController.seek(d),
                          onTogglePlay: () {
                            if (state == TtsPlayerState.playing) {
                              ttsAudioController.pause();
                            } else {
                              playAndLog();
                            }
                          },
                          onCycleRate: () async {
                            if (state == TtsPlayerState.playing) {
                              await ttsAudioController.pause();
                            }
                            try {
                              await ttsAudioController.cyclePlaybackRate();
                            } catch (e) {
                              debugPrint(
                                '[BibleReaderTtsMiniplayerPresenter] cyclePlaybackRate failed: $e',
                              );
                            }
                          },
                          onVoiceSelector: () async {
                            final languageCode = Localizations.localeOf(
                              context,
                            ).languageCode;

                            final currentState = getCurrentState();
                            final sampleText = BibleReaderTtsTextBuilder.build(
                              currentState,
                            );
                            if (sampleText.isEmpty) return;

                            if (state == TtsPlayerState.playing) {
                              await ttsAudioController.pause();
                            }

                            if (!context.mounted) return;

                            if (onShowVoiceSelector != null) {
                              // Delegate to the page's single implementation.
                              await onShowVoiceSelector!(
                                context,
                                languageCode,
                                sampleText,
                              );
                            } else {
                              // Fallback inline path (e.g. when presenter is
                              // used outside a BibleReaderPage context).
                              await showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(28),
                                  ),
                                ),
                                builder: (voiceCtx) => FractionallySizedBox(
                                  heightFactor: 0.8,
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      bottom: MediaQuery.of(
                                        voiceCtx,
                                      ).viewInsets.bottom,
                                    ),
                                    child: VoiceSelectorDialog(
                                      language: languageCode,
                                      sampleText: sampleText,
                                      onVoiceSelected: (name, locale) {
                                        debugPrint(
                                          '[BibleReaderTts] Voice tapped for preview: $name ($locale)',
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    ).whenComplete(() {
      _shouldAutoCloseOnCompletion = false;
    });
  }

  /// Sets [text] on TTS together with the passage of [state] it comes from, so
  /// a play is never logged under another passage.
  void loadPassage(
    BibleReaderState state, {
    required String text,
    required String languageCode,
  }) {
    ttsAudioController.setText(text, languageCode: languageCode);
    _loadedPassage = (
      translation: state.selectedVersion?.code,
      book: state.selectedBookNumber?.toString(),
      chapter: state.selectedChapter,
    );
  }

  /// Starts or resumes Bible audio on a user tap and logs it once: a tap that
  /// the controller would drop (quick double tap, page already left) is not
  /// logged.
  void playAndLog() {
    if (ttsAudioController.acceptsPlay) unawaited(_logBiblePlay());
    ttsAudioController.play();
  }

  /// Never throws, so analytics failures cannot block playback.
  Future<void> _logBiblePlay() async {
    final passage = _loadedPassage;
    if (passage == null) return;
    try {
      await _analyticsService.logTtsBiblePlay(
        translation: passage.translation,
        book: passage.book,
        chapter: passage.chapter,
      );
    } catch (e) {
      debugPrint('❌ Error logging Bible TTS play analytics: $e');
    }
  }

  /// Reset the modal showing state without disposing resources.
  void resetModalState() {
    _shouldAutoCloseOnCompletion = false;
  }

  /// Clean up resources.
  void dispose() {
    _shouldAutoCloseOnCompletion = false;
  }
}
