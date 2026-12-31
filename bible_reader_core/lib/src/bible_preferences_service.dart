import 'package:shared_preferences/shared_preferences.dart';

/// Service for managing Bible reader preferences like font size and marked verses
class BiblePreferencesService {
  static const String _keyFontSize = 'bible_font_size';
  static const String _keyMarkedVerses = 'bible_marked_verses';
  static const String _keyContinuousPlay = 'bible_continuous_play';

  /// Get the saved font size, defaults to 16.0 (the Normal font size stop)
  Future<double> getFontSize() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_keyFontSize) ?? 16.0;
  }

  /// Save the font size preference
  Future<void> saveFontSize(double size) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyFontSize, size);
  }

  /// Whether Bible audio continues with the next chapter, on by default
  Future<bool> getContinuousPlay() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyContinuousPlay) ?? true;
  }

  /// Save whether Bible audio continues with the next chapter
  Future<void> saveContinuousPlay(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyContinuousPlay, enabled);
  }

  /// Get the set of marked verses
  /// Returns a set of verse keys in the format "book|chapter|verse"
  Future<Set<String>> getMarkedVerses() async {
    final prefs = await SharedPreferences.getInstance();
    final markedList = prefs.getStringList(_keyMarkedVerses) ?? [];
    return Set<String>.from(markedList);
  }

  /// Save the set of marked verses
  Future<void> saveMarkedVerses(Set<String> verses) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyMarkedVerses, verses.toList());
  }

  /// Toggle a verse's marked state
  /// If the verse is marked, it will be unmarked, and vice versa
  /// Returns the updated set of marked verses
  Future<Set<String>> toggleMarkedVerse(
    String verseKey,
    Set<String> currentMarked,
  ) async {
    final updatedMarked = Set<String>.from(currentMarked);
    if (updatedMarked.contains(verseKey)) {
      updatedMarked.remove(verseKey);
    } else {
      updatedMarked.add(verseKey);
    }
    await saveMarkedVerses(updatedMarked);
    return updatedMarked;
  }

  /// Clear all marked verses
  Future<void> clearMarkedVerses() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyMarkedVerses);
  }
}
