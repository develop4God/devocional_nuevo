import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/i_feature_hints_service.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hints_overlay.dart';
import 'package:flutter/material.dart';

/// Invisible widget that presents the "What's new" overlay over the whole app
/// (root navigator, so bottom navigation is covered) the first time the
/// service selects a release. The release is dismissed when the overlay closes,
/// whichever way it closes (button, close, system back).
class FeatureHintsGate extends StatefulWidget {
  final IFeatureHintsService service;
  final FeatureHintsConfig config;

  const FeatureHintsGate({
    super.key,
    required this.service,
    required this.config,
  });

  @override
  State<FeatureHintsGate> createState() => _FeatureHintsGateState();
}

class _FeatureHintsGateState extends State<FeatureHintsGate> {
  bool _presented = false;

  @override
  void initState() {
    super.initState();
    widget.service.selection.addListener(_onSelectionChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onSelectionChanged());
  }

  @override
  void dispose() {
    widget.service.selection.removeListener(_onSelectionChanged);
    super.dispose();
  }

  void _onSelectionChanged() {
    final selection = widget.service.selection.value;
    if (selection == null || !mounted) return;
    if (_presented) {
      debugPrint(
        'FeatureHints: overlay not presented again, already shown this '
        'session (no dismiss)',
      );
      return;
    }
    _presented = true;
    _present(selection);
  }

  Future<void> _present(FeatureHintSelection selection) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    debugPrint('FeatureHints: presenting overlay for ${selection.releaseId}');
    await navigator.push<void>(
      PageRouteBuilder<void>(
        opaque: true,
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (routeContext, _, __) => FeatureHintsOverlay(
          selection: selection,
          config: widget.config,
          onShown: widget.service.recordLaunch,
          onClose: () => Navigator.of(routeContext).maybePop(),
        ),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
    // Any way of leaving the overlay (buttons or system back) lands here.
    debugPrint(
      'FeatureHints: overlay closed, dismissing release ${selection.releaseId}',
    );
    await widget.service.dismiss();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
