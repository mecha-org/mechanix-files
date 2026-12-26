import 'dart:convert';

import 'package:mechanix_files/core/constants/app_limits.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/recents/data/models/recent_files.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'recent_files_repository.dart';

/// Keeps recently opened files in shared preferences, newest first.
class RecentFilesRepositoryImpl extends RecentFilesRepository {
  static const _recentFilesKey = 'recent_files';

  RecentFilesRepositoryImpl({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  @override
  Future<List<RecentFile>> getRecentFiles() async {
    try {
      final prefs = await _preferences();
      return _decode(prefs.getString(_recentFilesKey))
        ..sort((a, b) => b.openedAt.compareTo(a.openedAt));
    } catch (e) {
      AppLogger.e('Failed to load recent files: $e');
      return [];
    }
  }

  @override
  Future<void> addRecentFile(String path) async {
    try {
      final prefs = await _preferences();
      final items =
          _decode(prefs.getString(_recentFilesKey))
            ..removeWhere((item) => item.path == path)
            ..insert(0, RecentFile(path: path, openedAt: DateTime.now()));

      await _save(prefs, items.take(AppLimits.recentFilesCount).toList());
    } catch (e) {
      AppLogger.e('Failed to save recent file: $e');
    }
  }

  @override
  Future<bool> removeRecentFile(String path) async {
    try {
      final prefs = await _preferences();
      final items = _decode(prefs.getString(_recentFilesKey))
        ..removeWhere((item) => item.path == path);
      return await _save(prefs, items);
    } catch (e) {
      AppLogger.e('Failed to remove recent file: $e');
      return false;
    }
  }

  /// False if shared preferences didn't save it.
  Future<bool> _save(SharedPreferences prefs, List<RecentFile> items) =>
      prefs.setString(
        _recentFilesKey,
        jsonEncode(items.map((item) => item.toJson()).toList()),
      );

  /// Saved JSON to a list; skips entries that can't be read.
  List<RecentFile> _decode(String? json) {
    if (json == null || json.isEmpty) return [];
    final items = <RecentFile>[];
    for (final entry in jsonDecode(json) as List<dynamic>) {
      try {
        items.add(RecentFile.fromJson(entry as Map<String, dynamic>));
      } catch (_) {
        // Malformed entry: skip it.
      }
    }
    return items;
  }
}
