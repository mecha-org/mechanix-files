import 'package:equatable/equatable.dart';
import 'package:mechanix_files/features/trash/data/models/trash_location.dart';
import 'package:path/path.dart' as p;

/// An item that was moved to a trash.
class TrashedItem extends Equatable {
  final TrashLocation location;

  /// Name in `files/` and of its `.trashinfo`.
  final String name;

  /// Where the item was before.
  final String originalPath;

  final DateTime deletedAt;

  const TrashedItem({
    required this.location,
    required this.name,
    required this.originalPath,
    required this.deletedAt,
  });

  String get trashedPath => p.join(location.filesDir, name);

  String get infoPath => p.join(location.infoDir, '$name.trashinfo');

  @override
  List<Object?> get props => [location, name, originalPath, deletedAt];
}

/// Why an item couldn't be moved to trash.
enum TrashFailure {
  /// The item no longer exists.
  notFound,

  /// Protected: `/`, home, a drive's root, a trash or what holds one.
  notTrashable,

  /// The filesystem has no trash (a phone, `/boot`); only a permanent
  /// delete is possible.
  noTrash,

  /// No permission for the item or the trash.
  permissionDenied,

  /// Restore: the original place isn't on the trash's filesystem.
  locationUnavailable,

  /// Any other error.
  failed,
}

/// Result of moving several items to trash.
class TrashResult extends Equatable {
  final List<TrashedItem> trashed;

  /// Path of each item that wasn't moved, with the reason.
  final Map<String, TrashFailure> failed;

  const TrashResult({this.trashed = const [], this.failed = const {}});

  @override
  List<Object?> get props => [trashed, failed];
}

/// Result of restoring items from trash.
class RestoreResult extends Equatable {
  /// Paths the items were restored to.
  final List<String> restored;

  /// Left in the trash: path taken and Skip chosen.
  final int skipped;

  /// Path (trash path for an orphan) of each item not restored, with why.
  final Map<String, TrashFailure> failed;

  const RestoreResult({
    this.restored = const [],
    this.skipped = 0,
    this.failed = const {},
  });

  @override
  List<Object?> get props => [restored, skipped, failed];
}

/// Result of a permanent delete.
class DeleteResult extends Equatable {
  /// Paths of the deleted items.
  final List<String> deleted;

  /// Path of each item not deleted, with why.
  final Map<String, TrashFailure> failed;

  const DeleteResult({this.deleted = const [], this.failed = const {}});

  @override
  List<Object?> get props => [deleted, failed];
}
