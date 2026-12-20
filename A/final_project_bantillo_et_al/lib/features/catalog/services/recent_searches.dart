// "Recent Searches" on the Search screen (Figma "after clicking search
// bar"), kept on the device with shared_preferences.
//
// OWNER: Member 1.

import 'package:shared_preferences/shared_preferences.dart';

/// Reads and saves the last few search texts on this device.
abstract final class RecentSearches {
  static const String _key = 'recent_searches';

  /// How many searches are kept.
  static const int max = 8;

  /// The saved searches, newest first.
  static Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key) ?? const [];
  }

  /// Saves [query] as the newest search and returns the new list.
  static Future<List<String>> add(String query) async {
    final prefs = await SharedPreferences.getInstance();
    final next = withAdded(prefs.getStringList(_key) ?? const [], query);
    await prefs.setStringList(_key, next);
    return next;
  }

  /// [list] with [query] moved or added to the front (case-insensitive
  /// duplicates removed), at most [max] entries. Blank queries change
  /// nothing.
  static List<String> withAdded(List<String> list, String query) {
    final q = query.trim();
    if (q.isEmpty) return list;
    return [
      q,
      ...list.where((s) => s.toLowerCase() != q.toLowerCase()),
    ].take(max).toList();
  }
}
