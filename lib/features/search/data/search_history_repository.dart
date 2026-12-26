import 'package:mechanix_files/core/constants/app_limits.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recent searches, newest first, kept in shared preferences.
///
/// Each entry is the search as typed, with tags as `/slug`, e.g.
/// "/pdf my docs".
class SearchHistoryRepository {
  SearchHistoryRepository({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  static const _key = 'recent_searches';

  Future<List<String>> load() async {
    try {
      return (await _preferences()).getStringList(_key) ?? [];
    } catch (e) {
      AppLogger.e('Failed to load recent searches: $e');
      return [];
    }
  }

  /// Moves [search] to the top, keeping at most
  /// [AppLimits.recentSearchesCount].
  Future<List<String>> add(String search) async {
    final entry = search.trim();
    final list = await load();
    if (entry.isEmpty) return list;

    list
      ..remove(entry)
      ..insert(0, entry);
    const max = AppLimits.recentSearchesCount;
    if (list.length > max) list.removeRange(max, list.length);
    return _save(list);
  }

  Future<List<String>> remove(String search) async =>
      _save((await load())..remove(search));

  Future<List<String>> clear() => _save([]);

  Future<List<String>> _save(List<String> list) async {
    try {
      await (await _preferences()).setStringList(_key, list);
    } catch (e) {
      AppLogger.e('Failed to save recent searches: $e');
    }
    return list;
  }
}
