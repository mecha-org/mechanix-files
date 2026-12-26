import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/trash/data/models/delete_progress.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';

abstract class TrashRepository {
  /// Moves [paths] to the trash of their own drive.
  Future<TrashResult> moveToTrash(List<String> paths);

  /// Items of all trashes, newest first; orphans last.
  Future<List<TrashEntry>> listTrash();

  /// [entries] whose original path is taken.
  Future<List<TrashEntry>> restoreConflicts(List<TrashEntry> entries);

  /// Moves [entries] back; [strategies] by [TrashEntry.infoPath], else Skip.
  Future<RestoreResult> restore(
    List<TrashEntry> entries, {
    Map<String, ConflictResolutionStrategy> strategies = const {},
  });

  /// Total size of [entries] (the full listing); folder sizes are cached.
  Future<int> trashSize(List<TrashEntry> entries);

  /// Deletes [entries] and their info files for good.
  Future<DeleteResult> deletePermanently(List<TrashEntry> entries);

  /// Whether items in [folder] can be trashed; not on a phone.
  Future<bool> canTrashIn(String folder);

  /// Deletes [paths] for good, without the trash; reports to [progress].
  Future<DeleteResult> deletePaths(
    List<String> paths, {
    DeleteProgress? progress,
  });

  /// Empties all trashes, orphans included; reports to [progress].
  Future<DeleteResult> emptyTrash({DeleteProgress? progress});

  /// Fires when any program changes a trash; once per burst.
  Stream<void> changes();
}
