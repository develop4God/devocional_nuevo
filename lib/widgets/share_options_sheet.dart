// lib/widgets/share_options_sheet.dart

import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:devocional_nuevo/widgets/app_snack_bar.dart';

/// Minimal bottom sheet offering two share choices: plain text or image card.
///
/// Content-agnostic: callers supply the actions, so any feature (devotionals,
/// Bible verses, studies) can reuse it.
class ShareOptionsSheet extends StatelessWidget {
  final BuildContext _host;
  final Future<void> Function() onShareText;
  final Future<void> Function() onShareImage;

  const ShareOptionsSheet._({
    required BuildContext host,
    required this.onShareText,
    required this.onShareImage,
  }) : _host = host;

  /// Shows the sheet. The sheet closes before the chosen action runs; a
  /// failing action is logged and reported with an error snackbar on the
  /// calling page.
  static Future<void> show(
    BuildContext context, {
    required Future<void> Function() onShareText,
    required Future<void> Function() onShareImage,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => ShareOptionsSheet._(
        host: context,
        onShareText: onShareText,
        onShareImage: onShareImage,
      ),
    );
  }

  Future<void> _choose(
    BuildContext sheetContext,
    Future<void> Function() action,
  ) async {
    HapticFeedback.lightImpact();
    Navigator.of(sheetContext).pop();
    try {
      await action();
    } catch (e, st) {
      debugPrint('[ShareOptionsSheet] share failed: $e\n$st');
      if (_host.mounted) {
        AppSnackBar.show(
          _host,
          'share.share_error'.tr(),
          type: AppSnackBarType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Row(
          children: [
            _ShareOption(
              icon: Icons.text_fields_rounded,
              label: 'tooltips.share_as_text'.tr(),
              onTap: () => _choose(context, onShareText),
            ),
            const SizedBox(width: 16),
            _ShareOption(
              icon: Icons.image_outlined,
              label: 'tooltips.share_as_image'.tr(),
              onTap: () => _choose(context, onShareImage),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShareOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ShareOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
        child: Semantics(
      button: true,
      excludeSemantics: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 32, color: colorScheme.primary),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    ));
  }
}
