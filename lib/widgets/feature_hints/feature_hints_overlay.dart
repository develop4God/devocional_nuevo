import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hint_animation.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hints_palette.dart';
import 'package:devocional_nuevo/widgets/step_navigation.dart';
import 'package:flutter/material.dart';

/// Full-screen "What's new" page, laid out like the onboarding flow: Back and
/// Skip on top, one looping hint animation per page with its caption and page
/// dots, and a full-width Next button (Understood on the last page) at the
/// bottom. Presentation only; [FeatureHintsGate] decides when it appears.
class FeatureHintsOverlay extends StatefulWidget {
  static const backKey = Key('feature_hints_back');
  static const skipKey = Key('feature_hints_skip');
  static const primaryKey = Key('feature_hints_primary');

  final FeatureHintSelection selection;
  final FeatureHintsConfig config;

  /// Called once, after the first frame was rendered.
  final VoidCallback onShown;

  /// Called by Skip and by Understood on the last page.
  final VoidCallback onClose;

  const FeatureHintsOverlay({
    super.key,
    required this.selection,
    required this.config,
    required this.onShown,
    required this.onClose,
  });

  @override
  State<FeatureHintsOverlay> createState() => _FeatureHintsOverlayState();
}

class _FeatureHintsOverlayState extends State<FeatureHintsOverlay> {
  static const _pageDuration = Duration(milliseconds: 300);

  final PageController _controller = PageController();
  int _page = 0;
  bool _closing = false;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.selection.hints.isEmpty) {
        _close('empty');
      } else {
        widget.onShown();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isLast => _page == widget.selection.hints.length - 1;

  void _close(String action) {
    if (_closing) {
      debugPrint('FeatureHints: action=$action ignored, already closing');
      return;
    }
    _closing = true;
    final total = widget.selection.hints.length;
    final position = total == 0 ? 'no pages' : 'page ${_page + 1}/$total';
    debugPrint('FeatureHints: action=$action on $position, closing overlay');
    widget.onClose();
  }

  /// `_page` only updates halfway through a page animation, so taps during
  /// one are ignored: a quick second tap on Next must not read as "last page".
  Future<void> _animate(Future<void> Function() move) async {
    if (_animating) return;
    _animating = true;
    try {
      await move();
    } finally {
      _animating = false;
    }
  }

  void _onBack() {
    debugPrint('FeatureHints: action=back, no dismiss');
    _animate(
      () => _controller.previousPage(
        duration: _pageDuration,
        curve: Curves.easeOut,
      ),
    );
  }

  void _onPrimary() {
    if (_animating) return;
    if (_isLast) {
      _close('understood');
    } else {
      debugPrint('FeatureHints: action=next, no dismiss');
      _animate(
        () => _controller.nextPage(
          duration: _pageDuration,
          curve: Curves.easeOut,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = FeatureHintsPalette.of(theme.colorScheme);
    final hints = widget.selection.hints;
    if (hints.isEmpty) return const SizedBox.shrink();
    final caption = resolveFeatureHintCaption(
      hints[_page].captions,
      Localizations.localeOf(context).languageCode,
    );

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.backgroundTop, palette.backgroundBottom],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: widget.config.maxWidthFor(MediaQuery.sizeOf(context)),
              ),
              child: Column(
                children: [
                  StepNavigationHeader(
                    showBack: _page > 0,
                    onBack: _onBack,
                    onSkip: () => _close('skip'),
                    foregroundColor: palette.ink,
                    backButtonKey: FeatureHintsOverlay.backKey,
                    skipButtonKey: FeatureHintsOverlay.skipKey,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      'feature_hints.title'.tr(),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: palette.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.animationCard,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 22,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: LayoutBuilder(
                            builder: (context, constraints) => PageView.builder(
                              controller: _controller,
                              itemCount: hints.length,
                              onPageChanged: (page) =>
                                  setState(() => _page = page),
                              itemBuilder: (context, i) => FeatureHintAnimation(
                                source: hints[i].source,
                                caption: '',
                                translate: (k) => k.tr(),
                                height: constraints.maxHeight,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (caption != null && caption.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                      child: Text(
                        caption,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: palette.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < hints.length; i++)
                        AnimatedContainer(
                          key: ValueKey('feature_hint_dot_$i'),
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _page ? 16 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: palette.ink.withValues(
                              alpha: i == _page ? 1 : 0.3,
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  StepNavigationNextButton(
                    buttonKey: FeatureHintsOverlay.primaryKey,
                    labelKey: _isLast
                        ? 'progress.understood'
                        : 'onboarding.onboarding_next',
                    padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
                    backgroundColor: palette.accent,
                    foregroundColor: palette.onAccent,
                    onPressed: _onPrimary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
