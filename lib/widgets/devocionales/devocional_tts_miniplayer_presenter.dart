import 'package:devocional_nuevo/controllers/tts_audio_controller.dart';
import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/services/i_analytics_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/services/tts/devocional_tts_text_builder.dart';
import 'package:devocional_nuevo/widgets/tts_miniplayer_modal.dart';
import 'package:devocional_nuevo/widgets/tts_miniplayer_route.dart';
import 'package:devocional_nuevo/widgets/voice_selector_dialog.dart';
import 'package:flutter/material.dart';

/// Presents and manages the TTS mini-player modal for devotionals.
///
/// Encapsulates showing/hiding the [TtsMiniplayerModal], preventing
/// duplicate modals, and coordinating the voice selector dialog.
/// Follows Single Responsibility Principle: only manages modal presentation.
///
/// Works with [TtsAudioController] for playback state and
/// [DevocionalTtsTextBuilder] for text formatting.
class DevocionalTtsMiniplayerPresenter with TtsMiniplayerRoute {
  final TtsAudioController ttsAudioController;

  DevocionalTtsMiniplayerPresenter({required this.ttsAudioController});

  /// Show the TTS mini-player modal.
  ///
  /// [getCurrentDevocional] should return the currently displayed devotional
  /// for the voice selector dialog.
  void showMiniplayerModal(
    BuildContext context,
    Devocional? Function() getCurrentDevocional,
  ) {
    if (!context.mounted || isShowing) return;

    markShowing();

    showModalBottomSheet(
      context: context,
      isDismissible: true,
      enableDrag: true,
      isScrollControlled: false,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        captureRoute(ctx);
        return ValueListenableBuilder<TtsPlayerState>(
          valueListenable: ttsAudioController.state,
          builder: (context, state, _) {
            debugPrint('[TtsMiniplayerModal] 🎵 State changed to: $state');
            if (state == TtsPlayerState.completed) close();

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
                            resetModalState();
                            if (Navigator.canPop(ctx)) {
                              Navigator.of(ctx).pop();
                            }
                          },
                          onSeek: (d) => ttsAudioController.seek(d),
                          onTogglePlay: () {
                            if (state == TtsPlayerState.playing) {
                              ttsAudioController.pause();
                            } else {
                              try {
                                getService<IAnalyticsService>().logTtsPlay();
                              } catch (e) {
                                debugPrint(
                                  '❌ Error logging TTS play analytics: $e',
                                );
                              }
                              ttsAudioController.play();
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
                                '[DevocionalTtsMiniplayerPresenter] cyclePlaybackRate failed: $e',
                              );
                            }
                          },
                          onVoiceSelector: () async {
                            final languageCode = Localizations.localeOf(
                              context,
                            ).languageCode;

                            final currentDevocional = getCurrentDevocional();
                            if (currentDevocional == null) return;

                            final sampleText = DevocionalTtsTextBuilder.build(
                              currentDevocional,
                              languageCode,
                            );

                            if (state == TtsPlayerState.playing) {
                              await ttsAudioController.pause();
                            }

                            if (!context.mounted) return;
                            await showVoiceSampleSheet(
                              context,
                              controller: ttsAudioController,
                              language: languageCode,
                              sampleText: sampleText,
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
        );
      },
    ).whenComplete(resetModalState);
  }

  /// Clean up resources.
  void dispose() => resetModalState();
}
