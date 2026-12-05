import 'package:flutter/material.dart';

/// Rounded, filled search field decoration with an optional clear button,
/// shared by the Bible search overlay and the prayers search bar. Uses the
/// secondary-tinted card style of the in-app banners instead of a neutral grey
/// fill and a black focus outline.
InputDecoration buildSearchInputDecoration(
  BuildContext context, {
  required String hintText,
  VoidCallback? onClear,
}) {
  final secondary = Theme.of(context).colorScheme.secondary;
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(25),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hintText,
    prefixIcon: const Icon(Icons.search),
    suffixIcon: onClear != null
        ? IconButton(icon: const Icon(Icons.clear), onPressed: onClear)
        : null,
    border: border(Colors.transparent, 0),
    enabledBorder: border(secondary.withValues(alpha: 0.35), 1),
    focusedBorder: border(secondary, 1.5),
    filled: true,
    fillColor: secondary.withValues(alpha: 0.12),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  );
}

/// Centered, muted message used for search empty / no-results states.
/// Extracted from the Bible search overlay.
class SearchMessage extends StatelessWidget {
  final String message;
  final double alpha;

  const SearchMessage({super.key, required this.message, this.alpha = 0.7});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            color: colorScheme.onSurface.withValues(alpha: alpha),
          ),
        ),
      ),
    );
  }
}

/// Single shared holder of search state: open/close, query and text controller.
class SearchStateController extends ChangeNotifier {
  final TextEditingController textController = TextEditingController();
  bool _isOpen = false;
  String _query = '';

  bool get isOpen => _isOpen;
  String get query => _query;

  void open() {
    if (_isOpen) return;
    _isOpen = true;
    notifyListeners();
  }

  void setQuery(String value) {
    _query = value;
    notifyListeners();
  }

  /// Closes the bar and clears the query.
  void close() {
    if (!_isOpen && _query.isEmpty) return;
    _isOpen = false;
    _query = '';
    textController.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    textController.dispose();
    super.dispose();
  }
}

/// Search bar that autofocuses on build. The owner decides when to close it.
class CollapsibleSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;

  const CollapsibleSearchBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: true,
              onChanged: onChanged,
              decoration: buildSearchInputDecoration(
                context,
                hintText: hintText,
              ),
            ),
          ),
          IconButton(icon: const Icon(Icons.close), onPressed: onClose),
        ],
      ),
    );
  }
}
