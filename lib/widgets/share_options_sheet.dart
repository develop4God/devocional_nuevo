// lib/widgets/share_options_sheet.dart

import 'dart:async';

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
  /// True from opening the sheet until the chosen action ends, so a repeat tap
  /// on a share button cannot start a second flow (two share choosers).
  static bool _busy = false;

  /// Upper bound for the progress dialog, so a stuck share can never leave
  /// the user behind a spinner.
  static const Duration progressTimeout = Duration(seconds: 20);

  /// Clears the in-progress flag; for tests that end with a sheet still open.
  @visibleForTesting
  static void resetBusyForTest() => _busy = false;

  final BuildContext _host;
  final _ChoiceTracker _tracker;
  final String title;
  final Future<void> Function() onShareText;
  final Future<void> Function() onShareImage;

  const ShareOptionsSheet._({
    required BuildContext host,
    required this.title,
    required this.onShareText,
    required this.onShareImage,
    required _ChoiceTracker tracker,
  })  : _host = host,
        _tracker = tracker;

  /// Shows the sheet. The sheet closes before the chosen action runs; a
  /// failing action is logged and reported with an error snackbar on the
  /// calling page. Ignored while a previous share is still in progress.
  static Future<void> show(
    BuildContext context, {
    required String title,
    required Future<void> Function() onShareText,
    required Future<void> Function() onShareImage,
  }) async {
    if (_busy) return;
    _busy = true;
    final tracker = _ChoiceTracker();
    try {
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => ShareOptionsSheet._(
          host: context,
          title: title,
          onShareText: onShareText,
          onShareImage: onShareImage,
          tracker: tracker,
        ),
      );
    } catch (_) {
      _busy = false;
      rethrow;
    }
    // A chosen action releases the flag itself when it ends.
    if (!tracker.chosen) _busy = false;
  }

  Future<void> _choose(
    BuildContext sheetContext,
    Future<void> Function() action, {
    bool showProgress = false,
  }) async {
    _ProgressDialog? progress;
    try {
      HapticFeedback.lightImpact();
      _tracker.chosen = true;
      Navigator.of(sheetContext).pop();
      if (showProgress && _host.mounted) progress = _ProgressDialog.show(_host);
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
    } finally {
      progress?.close();
      _busy = false;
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
          onTap: () => _choose(context, onShareImage, showProgress: true),
        ),
      ],
    );
  }
}

/// Lets [ShareOptionsSheet.show] know whether the sheet closed because an
/// option was chosen (the action then owns the busy flag) or was dismissed.
class _ChoiceTracker {
  bool chosen = false;
}

/// Non-dismissible progress overlay that keeps the screen from looking frozen
/// while the card is prepared (image download, capture). It holds its own
/// route and navigator, so closing it removes exactly this dialog even if
/// other routes were pushed meanwhile or the page that started it is gone.
class _ProgressDialog {
  final NavigatorState _navigator;
  final Route<void> _route;
  late final Timer _cap;

  _ProgressDialog._(this._navigator, this._route) {
    _cap = Timer(ShareOptionsSheet.progressTimeout, close);
  }

  static _ProgressDialog show(BuildContext host) {
    final navigator = Navigator.of(host, rootNavigator: true);
    final route = DialogRoute<void>(
      context: host,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );
    navigator.push(route);
    return _ProgressDialog._(navigator, route);
  }

  void close() {
    _cap.cancel();
    if (_navigator.mounted && _route.isActive) _navigator.removeRoute(_route);
  }
}
