// lib/widgets/bible_verse_grid_selector.dart
import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/widgets/bible/bible_number_grid_selector.dart';
import 'package:flutter/material.dart';

/// Widget that displays a grid of verses for selection in the Bible reader
/// Replaces the dropdown approach for better UX and navigation
class BibleVerseGridSelector extends StatelessWidget {
  /// Total number of verses in the current chapter
  final int totalVerses;

  /// Currently selected verse number, or null to highlight none
  final int? selectedVerse;

  /// Callback when a verse is selected
  final Function(int) onVerseSelected;

  /// Book name for display purposes
  final String bookName;

  /// Chapter number for display purposes
  final int chapterNumber;

  const BibleVerseGridSelector({
    required this.totalVerses,
    required this.selectedVerse,
    required this.onVerseSelected,
    required this.bookName,
    required this.chapterNumber,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return BibleNumberGridSelector(
      title: 'bible.select_verse'.tr(),
      reference: '$bookName $chapterNumber',
      count: totalVerses,
      selectedNumber: selectedVerse,
      onSelected: onVerseSelected,
    );
  }
}
