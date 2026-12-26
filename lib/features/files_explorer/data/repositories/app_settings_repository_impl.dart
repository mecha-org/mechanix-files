import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/files_explorer/data/models/app_settings.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/app_settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps [AppSettings] in shared preferences.
class AppSettingsRepositoryImpl extends AppSettingsRepository {
  static const _showHiddenFilesKey = 'show_hidden_files';
  static const _sortByKey = 'sort_by';
  static const _sortAscendingKey = 'sort_ascending';

  AppSettingsRepositoryImpl({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  @override
  Future<AppSettings> getSettings() async {
    try {
      final prefs = await _preferences();
      return AppSettings(
        showHiddenFiles: prefs.getBool(_showHiddenFilesKey) ?? false,
        sortBy: prefs.getString(_sortByKey) ?? 'name',
        sortAscending: prefs.getBool(_sortAscendingKey) ?? true,
      );
    } catch (e) {
      AppLogger.e('Failed to load settings: $e');
      return const AppSettings(showHiddenFiles: false);
    }
  }

  @override
  Future<void> updateShowHidden(bool showHidden) async {
    try {
      final prefs = await _preferences();
      await prefs.setBool(_showHiddenFilesKey, showHidden);
    } catch (e) {
      AppLogger.e('Failed to save show hidden files: $e');
    }
  }

  @override
  Future<void> updateSort(String sortBy, bool ascending) async {
    try {
      final prefs = await _preferences();
      await prefs.setString(_sortByKey, sortBy);
      await prefs.setBool(_sortAscendingKey, ascending);
    } catch (e) {
      AppLogger.e('Failed to save sort: $e');
    }
  }
}
