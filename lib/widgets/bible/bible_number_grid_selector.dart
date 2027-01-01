import 'package:devocional_nuevo/widgets/app_scrollbar.dart';
import 'package:devocional_nuevo/widgets/devocionales/app_bar_constants.dart';
import 'package:flutter/material.dart';

/// Full-screen grid of numbers shared by the Bible chapter and verse pickers.
///
/// The app bar says what the user is picking and [reference] says where.
/// The back arrow closes the screen without picking.
class BibleNumberGridSelector extends StatefulWidget {
  final String title;
  final String reference;
  final int count;

  /// Number to highlight, or null when nothing is pre-selected.
  final int? selectedNumber;

  final void Function(int number) onSelected;

  const BibleNumberGridSelector({
    required this.title,
    required this.reference,
    required this.count,
    required this.selectedNumber,
    required this.onSelected,
    super.key,
  });

  @override
  State<BibleNumberGridSelector> createState() =>
      _BibleNumberGridSelectorState();
}

class _BibleNumberGridSelectorState extends State<BibleNumberGridSelector> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // A tint of the theme: the surface container colors match the surface
    // in these themes, which would leave the tiles invisible.
    final tileColor = Color.alphaBlend(
      theme.brightness == Brightness.light
          ? colorScheme.primary.withValues(alpha: 0.1)
          : colorScheme.onSurface.withValues(alpha: 0.16),
      colorScheme.surface,
    );

    return Dialog.fullscreen(
      backgroundColor: colorScheme.surface,
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: CustomAppBar(
          titleText: widget.title,
          leading: const BackButton(),
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                child: Text(
                  widget.reference,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              Expanded(
                child: AppScrollbar(
                  controller: _scrollController,
                  child: GridView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      mainAxisExtent: 52,
                    ),
                    itemCount: widget.count,
                    itemBuilder: (context, index) {
                      final number = index + 1;
                      final isSelected = number == widget.selectedNumber;

                      return Material(
                        color: isSelected ? colorScheme.primary : tileColor,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => widget.onSelected(number),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                number.toString(),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: isSelected
                                      ? colorScheme.onPrimary
                                      : colorScheme.onSurface,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
