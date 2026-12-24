import 'package:mechanix_files/features/recents/data/models/recent_files.dart';

abstract class RecentFilesRepository {
  Future<List<RecentFile>> getRecentFiles();

  Future<void> addRecentFile(String path);

  /// Takes [path] off the list; the file itself is untouched. False if the
  /// list couldn't be saved.
  Future<bool> removeRecentFile(String path);
}
