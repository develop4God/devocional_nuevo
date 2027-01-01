// lib/widgets/bible_chapter_grid_selector.dart
import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/widgets/bible/bible_number_grid_selector.dart';
import 'package:flutter/material.dart';

/// Widget that displays a grid of chapters for selection in the Bible reader
/// Replaces the dropdown approach for better UX and navigation
class BibleChapterGridSelector extends StatelessWidget {
  /// Total number of chapters in the current book
  final int totalChapters;

  /// Currently selected chapter number, or null to highlight none
  final int? selectedChapter;

  /// Callback when a chapter is selected
  final Function(int) onChapterSelected;

  /// Book name for display purposes
  final String bookName;

  const BibleChapterGridSelector({
    required this.totalChapters,
    required this.selectedChapter,
    required this.onChapterSelected,
    required this.bookName,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return BibleNumberGridSelector(
      title: 'bible.select_chapter'.tr(),
      reference: bookName,
      count: totalChapters,
      selectedNumber: selectedChapter,
      onSelected: onChapterSelected,
    );
  }
}
