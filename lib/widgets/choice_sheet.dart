// lib/widgets/choice_sheet.dart

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';

import 'app_gradient_bottom_sheet.dart';

/// Gradient bottom-sheet body with a drag handle, a title and a row of
/// [ChoiceSheetItem]s. Shared by every "pick one of a few options" sheet so
/// they all look the same. Show it with a transparent modal background.
class ChoiceSheet extends StatelessWidget {
  final String title;
  final List<Widget> items;

  const ChoiceSheet({super.key, required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return AppGradientBottomSheet(
      padding: const EdgeInsets.all(20.0),
      borderRadius: 20,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              for (final (index, item) in items.indexed) ...[
                if (index > 0) const SizedBox(width: 12),
                item,
              ],
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// One tappable tile of a [ChoiceSheet]: an [icon] (emoji text or icon
/// widget) above a [label]. Expands to share the row evenly.
class ChoiceSheetItem extends StatelessWidget {
  final Widget icon;
  final String label;
  final VoidCallback onTap;

  const ChoiceSheetItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Expanded(
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            decoration: BoxDecoration(
              border: Border.all(color: colorScheme.outline.withAlpha(80)),
              borderRadius: BorderRadius.circular(16),
              color: colorScheme.surface.withAlpha(100),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 48),
                  child: FittedBox(fit: BoxFit.contain, child: icon),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 32,
                  child: Center(
                    child: AutoSizeText(
                      label,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      minFontSize: 8,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
