import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hint_animation.dart';
import 'package:flutter/material.dart';

/// Full-screen "What's new" page: one looping hint animation per page, its
/// caption, page dots, a close button on top and a Next / Got it button at the
/// bottom. Presentation only; [FeatureHintsGate] decides when it appears.
class FeatureHintsOverlay extends StatefulWidget {
  static const closeKey = Key('feature_hints_close');
  static const primaryKey = Key('feature_hints_primary');

  final FeatureHintSelection selection;
  final FeatureHintsConfig config;

  /// Called once, after the first frame was rendered.
  final VoidCallback onShown;

  /// Called by the close button and by "Got it" on the last page.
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onShown());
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
    debugPrint(
      'FeatureHints: action=$action on page ${_page + 1}/'
      '${widget.selection.hints.length}, closing overlay',
    );
    widget.onClose();
  }

  void _onPrimary() {
    if (_isLast) {
      _close('got_it');
    } else {
      debugPrint('FeatureHints: action=next, no dismiss');
      _controller.nextPage(duration: _pageDuration, curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hints = widget.selection.hints;
    final caption = resolveFeatureHintCaption(
      hints[_page].captions,
      Localizations.localeOf(context).languageCode,
    );

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: widget.config.maxWidthFor(MediaQuery.sizeOf(context)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded,
                          color: colorScheme.primary, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'feature_hints.title'.tr(),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        key: FeatureHintsOverlay.closeKey,
                        tooltip: 'app.close'.tr(),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => _close('close_button'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => PageView.builder(
                        controller: _controller,
                        itemCount: hints.length,
                        onPageChanged: (page) => setState(() => _page = page),
                        itemBuilder: (context, i) => FeatureHintAnimation(
                          source: hints[i].source,
                          caption: '',
                          translate: (k) => k.tr(),
                          height: constraints.maxHeight,
                        ),
                      ),
                    ),
                  ),
                  if (caption != null && caption.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        caption,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colorScheme.primary,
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
                            color: i == _page
                                ? colorScheme.primary
                                : colorScheme.outline.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: FeatureHintsOverlay.primaryKey,
                      onPressed: _onPrimary,
                      child: Text(
                        _isLast ? 'progress.understood'.tr() : 'app.next'.tr(),
                      ),
                    ),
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
