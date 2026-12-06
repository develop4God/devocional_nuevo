import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import 'package:devocional_nuevo/widgets/feature_hints/label_track.dart';

final _arabicScript = RegExp(
  r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]',
);

/// True for text Flutter's `lottie` cannot draw correctly. It paints text one
/// character at a time, so Arabic would come out unjoined and in the wrong
/// order; such labels are drawn as real `Text` widgets over the animation.
bool needsTextOverlay(String text) => _arabicScript.hasMatch(text);

/// Resolves a Lottie text layer. Its text is an i18n key (e.g. `prayer.prayers`);
/// [translate] is the app's own lookup (`(k) => k.tr()`), so the animation shows
/// exactly the strings of the Dart code. A missing key or a failing lookup hides
/// the label instead of showing a raw key.
///
/// Text that [needsTextOverlay] is hidden here; [FeatureHintAnimation] draws it
/// as a `Text` overlay that follows the layer's keyframes.
String resolveHintText(String key, String Function(String) translate) {
  try {
    final text = translate(key);
    return text == key || needsTextOverlay(text) ? '' : text;
  } catch (_) {
    return '';
  }
}

/// Lottie text style: keeps the weight, never sets a font family, so labels use
/// the same platform font as the rest of the app.
TextStyle hintTextStyle(LottieFontStyle font) {
  final style = font.style.toLowerCase();
  return TextStyle(
    fontWeight: style.contains('bold') || style.contains('semibold')
        ? FontWeight.w600
        : null,
    fontStyle: style.contains('italic') ? FontStyle.italic : null,
  );
}

/// Looping Lottie hint with a caption below it.
///
/// [source] is the animation JSON (downloaded and cached by the feature-hints
/// repository), so the animation and its [LabelTrack] come from one download.
/// The caller supplies the already-localized [caption]. Animations with text layers also
/// need [translate] (`(k) => k.tr()`); one asset then works in every language.
/// Labels Lottie cannot draw (Arabic) are overlaid as `Text` widgets that move,
/// scale and fade exactly like the Lottie text layer they replace.
class FeatureHintAnimation extends StatefulWidget {
  const FeatureHintAnimation({
    super.key,
    required this.source,
    required this.caption,
    this.translate,
    this.height = 460,
  });

  /// Lottie animation JSON.
  final String source;
  final String caption;

  /// Resolves the i18n keys held by the animation's text layers.
  final String Function(String key)? translate;
  final double height;

  @override
  State<FeatureHintAnimation> createState() => _FeatureHintAnimationState();
}

class _FeatureHintAnimationState extends State<FeatureHintAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late LabelTrack _track;
  late Uint8List _bytes;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(FeatureHintAnimation old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _parse();
  }

  /// Malformed JSON yields [LabelTrack.empty]; Lottie's errorBuilder then
  /// hides the animation.
  void _parse() {
    _track = LabelTrack.parse(widget.source);
    _bytes = utf8.encode(widget.source);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Translated text of each label that must be drawn as an overlay.
  List<(HintLabel, String)> _overlays() {
    final translate = widget.translate;
    if (translate == null) return const [];
    return [
      for (final label in _track.labels)
        if (_overlayText(label.key, translate) case final text?) (label, text),
    ];
  }

  static String? _overlayText(String key, String Function(String) translate) {
    try {
      final text = translate(key);
      return needsTextOverlay(text) ? text : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final translate = widget.translate;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: widget.height,
          child: FittedBox(
            child: SizedBox(
              width: _track.width,
              height: _track.height,
              child: Stack(
                children: [
                  Lottie.memory(
                    _bytes,
                    controller: _controller,
                    onLoaded: (composition) {
                      _controller
                        ..duration = composition.duration
                        ..repeat();
                    },
                    fit: BoxFit.contain,
                    delegates: LottieDelegates(
                      // Without [translate] text layers are hidden, never shown as raw keys.
                      text: (key) =>
                          resolveHintText(key, translate ?? (k) => k),
                      textStyle: hintTextStyle,
                    ),
                    // A broken or missing asset must never break the screen.
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                  for (final (label, text) in _overlays())
                    _LabelOverlay(
                      key: ValueKey('overlay_${label.key}_${label.hashCode}'),
                      label: label,
                      text: text,
                      progress: _controller,
                    ),
                ],
              ),
            ),
          ),
        ),
        if (widget.caption.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            widget.caption,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

/// A `Text` that follows a Lottie text layer (see [HintLabel.stateAt]).
class _LabelOverlay extends StatelessWidget {
  const _LabelOverlay({
    super.key,
    required this.label,
    required this.text,
    required this.progress,
  });

  final HintLabel label;
  final String text;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final s = label.stateAt(progress.value);
        // Lottie anchors text at its baseline; the box top sits ~0.8 em above.
        return Positioned(
          left: s.dx - label.boxWidth / 2,
          top: s.dy - label.fontSize * 0.8,
          width: label.boxWidth,
          child: Opacity(
            opacity: s.opacity,
            child: Transform.scale(
              scaleX: s.scale.$1,
              scaleY: s.scale.$2,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  textDirection: TextDirection.rtl,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: label.fontSize,
                    height: 1,
                    color: label.color,
                    fontWeight: label.bold ? FontWeight.w600 : null,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
