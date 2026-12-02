// lib/widgets/share_options_sheet.dart

import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:devocional_nuevo/widgets/app_snack_bar.dart';
import 'package:devocional_nuevo/widgets/choice_sheet.dart';

/// Bottom sheet (shared [ChoiceSheet] style) offering two share choices: plain text or image card.
///
/// Content-agnostic: callers supply the title and actions, so any feature (devotionals,
/// Bible verses, studies) can reuse it.
class ShareOptionsSheet extends StatelessWidget {
  final BuildContext _host;
  final String title;
  final Future<void> Function() onShareText;
  final Future<void> Function() onShareImage;

  const ShareOptionsSheet._({
    required BuildContext host,
    required this.title,
    required this.onShareText,
    required this.onShareImage,
  }) : _host = host;

  /// Shows the sheet. The sheet closes before the chosen action runs; a
  /// failing action is logged and reported with an error snackbar on the
  /// calling page.
  static Future<void> show(
    BuildContext context, {
    required String title,
    required Future<void> Function() onShareText,
    required Future<void> Function() onShareImage,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ShareOptionsSheet._(
        host: context,
        title: title,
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
    return ChoiceSheet(
      title: title,
      items: [
        ChoiceSheetItem(
          icon: const Text('📝', style: TextStyle(fontSize: 40)),
          label: 'tooltips.share_as_text'.tr(),
          onTap: () => _choose(context, onShareText),
        ),
        ChoiceSheetItem(
          icon: const Text('🖼️', style: TextStyle(fontSize: 40)),
          label: 'tooltips.share_as_image'.tr(),
          onTap: () => _choose(context, onShareImage),
        ),
      ],
    );
  }
}
