import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../controllers/tts_audio_controller.dart';
import '../extensions/string_extensions.dart';

/// Estado combinado para evitar múltiples builders anidados
class _TtsPlayerSnapshot {
  final Duration position;
  final Duration totalDuration;
  final TtsPlayerState state;
  final double playbackRate;

  const _TtsPlayerSnapshot({
    required this.position,
    required this.totalDuration,
    required this.state,
    required this.playbackRate,
  });

  bool get isPlaying => state == TtsPlayerState.playing;

  bool get isLoading => state == TtsPlayerState.loading;
}

/// Modal para reproducción TTS con arquitectura reactiva optimizada
class TtsMiniplayerModal extends StatefulWidget {
  // Listenables - fuente única de verdad
  final ValueListenable<Duration> positionListenable;
  final ValueListenable<Duration> totalDurationListenable;
  final ValueListenable<TtsPlayerState> stateListenable;
  final ValueListenable<double> playbackRateListenable;

  // Props estáticos (listas)
  final List<double> playbackRates;

  // Callbacks
  final VoidCallback onStop;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onTogglePlay;
  final VoidCallback onCycleRate;
  final VoidCallback onVoiceSelector;

  /// State of the "continue to next chapter" switch. The switch is only shown
  /// when this and [onContinuousPlayChanged] are given.
  final ValueListenable<bool>? continuousPlayListenable;
  final ValueChanged<bool>? onContinuousPlayChanged;

  // Debug
  final bool debug;

  const TtsMiniplayerModal({
    super.key,
    required this.positionListenable,
    required this.totalDurationListenable,
    required this.stateListenable,
    required this.playbackRateListenable,
    required this.playbackRates,
    required this.onStop,
    required this.onSeek,
    required this.onTogglePlay,
    required this.onCycleRate,
    required this.onVoiceSelector,
    this.continuousPlayListenable,
    this.onContinuousPlayChanged,
    this.debug = false,
  });

  @override
  State<TtsMiniplayerModal> createState() => _TtsMiniplayerModalState();
}

class _TtsMiniplayerModalState extends State<TtsMiniplayerModal>
    with SingleTickerProviderStateMixin {
  double? _sliderValue;
  bool _isSeeking = false;

  // Listeners combinados para performance
  late final VoidCallback _combinedListener;
  _TtsPlayerSnapshot? _cachedSnapshot;

  // Pulse animation for the swipe-down chevron cue
  late final AnimationController _chevronPulseController;
  late final Animation<double> _chevronPulseAnimation;

  @override
  void initState() {
    super.initState();
    _attachListeners();
    _chevronPulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat(reverse: true);
    _chevronPulseAnimation = Tween<double>(begin: 1.0, end: 1.3).animate(
      CurvedAnimation(parent: _chevronPulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _detachListeners();
    _chevronPulseController.dispose();
    super.dispose();
  }

  void _attachListeners() {
    _combinedListener = () {
      if (!mounted) return;

      // Solo actualizar si no estamos haciendo seek
      if (!_isSeeking) {
        setState(() {
          _cachedSnapshot = _createSnapshot();
        });
      }
    };

    widget.positionListenable.addListener(_combinedListener);
    widget.totalDurationListenable.addListener(_combinedListener);
    widget.stateListenable.addListener(_combinedListener);
    widget.playbackRateListenable.addListener(_combinedListener);
  }

  void _detachListeners() {
    try {
      widget.positionListenable.removeListener(_combinedListener);
      widget.totalDurationListenable.removeListener(_combinedListener);
      widget.stateListenable.removeListener(_combinedListener);
      widget.playbackRateListenable.removeListener(_combinedListener);
    } catch (e) {
      if (widget.debug) {
        debugPrint('⚠️ [TTS Modal] Error removing listeners: $e');
      }
    }
  }

  _TtsPlayerSnapshot _createSnapshot() {
    return _TtsPlayerSnapshot(
      position: widget.positionListenable.value,
      totalDuration: widget.totalDurationListenable.value,
      state: widget.stateListenable.value,
      playbackRate: widget.playbackRateListenable.value,
    );
  }

  void _onSliderChange(double value) {
    if (widget.debug) {
      debugPrint(
        '🖐️ [TTS Modal] Slider dragging: ${value.toStringAsFixed(3)}',
      );
    }
    setState(() {
      _sliderValue = value.clamp(0.0, 1.0);
      _isSeeking = true;
    });
  }

  void _onSliderChangeEnd(double value, Duration totalDuration) {
    final totalMs = totalDuration.inMilliseconds;
    int millis = (totalMs * value).round();
    millis = math.max(0, math.min(totalMs, millis));
    final newPosition = Duration(milliseconds: millis);

    if (widget.debug) {
      debugPrint(
        '⏯️ [TTS Modal] Seek to ${millis}ms (${value.toStringAsFixed(3)})',
      );
    }

    widget.onSeek(newPosition);

    setState(() {
      _isSeeking = false;
      _sliderValue = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Crear snapshot actual o usar el cacheado
    final snapshot = _cachedSnapshot ?? _createSnapshot();

    final totalMs = snapshot.totalDuration.inMilliseconds;
    final currentMs = math.min(snapshot.position.inMilliseconds, totalMs);

    // Calcular valor del slider
    final sliderValue = _isSeeking
        ? (_sliderValue ?? 0.0)
        : (totalMs == 0 ? 0.0 : currentMs / totalMs);

    if (widget.debug) {
      debugPrint(
        '🧭 [TTS Modal] Build - slider: $sliderValue, '
        'pos: ${currentMs}ms, total: ${totalMs}ms, '
        'seeking: $_isSeeking, state: ${snapshot.state}',
      );
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primary.withAlpha(220),
            colorScheme.secondary.withAlpha(230),
            colorScheme.surface.withAlpha(240),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withAlpha(80),
            blurRadius: 18,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Swipe-down cue: a wide downward chevron (spanning the old
              // handle's width) signals the sheet can be pulled down to reveal
              // and follow the reading text behind it. It pulses to draw
              // attention, and can also be tapped to dismiss the sheet.
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: AnimatedBuilder(
                        animation: _chevronPulseAnimation,
                        builder: (context, child) => Transform.scale(
                          scale: _chevronPulseAnimation.value,
                          child: child,
                        ),
                        child: Icon(
                          Icons.expand_circle_down_outlined,
                          size: 32,
                          color: Colors.white.withAlpha(200),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Título
              SizedBox(
                height: 32,
                child: Align(
                  alignment: Alignment.center,
                  child: Text(
                    'app.audio_playing'.tr(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              if (widget.continuousPlayListenable != null &&
                  widget.onContinuousPlayChanged != null)
                _buildContinuousPlaySwitch(theme)
              else
                const SizedBox(height: 24),

              // Play/Pause button
              _buildPlayPauseButton(context, colorScheme, snapshot),
              const SizedBox(height: 32),

              // Progress bar
              _buildProgressBar(context, colorScheme, snapshot, sliderValue),
              const SizedBox(height: 24),

              // Controls row
              _buildControlsRow(context, colorScheme, snapshot),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContinuousPlaySwitch(ThemeData theme) {
    return MergeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              'bible.continuous_play'.tr(),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder<bool>(
            valueListenable: widget.continuousPlayListenable!,
            builder: (context, enabled, _) => Switch(
              value: enabled,
              onChanged: widget.onContinuousPlayChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayPauseButton(
    BuildContext context,
    ColorScheme colorScheme,
    _TtsPlayerSnapshot snapshot,
  ) {
    return Container(
      width: 80,
      height: 80,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [colorScheme.primary, colorScheme.primary.withAlpha(200)],
        ),
        border: Border.all(
          color: Colors.grey[400]!, // Borde gris claro
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withAlpha(100),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: snapshot.isLoading
          ? const Center(
              // ✅ LOADING SPINNER: Shows during TTS initialization (can take up to 7s)
              // This provides immediate feedback when user presses play
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 3,
              ),
            )
          : IconButton(
              icon: Icon(
                snapshot.isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 40,
              ),
              color: Colors.white,
              onPressed: widget.onTogglePlay,
            ),
    );
  }

  Widget _buildProgressBar(
    BuildContext context,
    ColorScheme colorScheme,
    _TtsPlayerSnapshot snapshot,
    double sliderValue,
  ) {
    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 6,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
            activeTrackColor: Colors.grey[800],
            // Gris oscuro
            inactiveTrackColor: Colors.grey[400],
            // Gris claro
            thumbColor: Colors.white,
          ),
          child: Slider(
            value: sliderValue.clamp(0.0, 1.0).toDouble(),
            onChanged: _onSliderChange,
            onChangeEnd: (value) =>
                _onSliderChangeEnd(value, snapshot.totalDuration),
            min: 0.0,
            max: 1.0,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatDuration(snapshot.position),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
              ),
              Text(
                _formatDuration(snapshot.totalDuration),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControlsRow(
    BuildContext context,
    ColorScheme colorScheme,
    _TtsPlayerSnapshot snapshot,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        // Speed control
        GestureDetector(
          onTap: widget.onCycleRate,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  colorScheme.primary.withAlpha(100),
                  colorScheme.primary.withAlpha(60),
                ],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors
                    .grey[400]!, // Borde gris claro igual al botón central
                width: 3,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.speed_rounded, size: 20, color: Colors.black),
                const SizedBox(width: 8),
                Text(
                  "${snapshot.playbackRate.toStringAsFixed(1)}x",
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
          ),
        ),

        // Voice selector
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.grey[600]!, // Borde gris claro
              width: 3,
            ),
          ),
          child: IconButton(
            icon: const Icon(Icons.person_outline),
            iconSize: 32,
            color: Colors.black,
            tooltip: 'Seleccionar voz',
            onPressed: widget.onVoiceSelector,
          ),
        ),

        // Stop button
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.grey[600]!, // Borde gris claro
              width: 3,
            ),
          ),
          child: IconButton(
            icon: const Icon(Icons.stop_rounded),
            iconSize: 32,
            color: colorScheme.error,
            tooltip: 'Detener',
            onPressed: widget.onStop,
          ),
        ),
      ],
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return "$m:$s";
  }
}
