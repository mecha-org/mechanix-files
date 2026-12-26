import 'package:equatable/equatable.dart';
import 'package:file/file.dart';
import 'package:mechanix_files/features/trash/data/models/trash_location.dart';
import 'package:path/path.dart' as p;

/// An item in a trash, read from its `.trashinfo`; an orphan if it has none.
class TrashEntry extends Equatable {
  final TrashLocation location;

  /// Name in the trash's `files/` folder; unique within [location].
  final String name;

  /// Absolute path the item came from; null for an orphan.
  final String? originalPath;

  /// Null if the info file had no readable date.
  final DateTime? deletedAt;

  final FileSystemEntityType type;

  /// Size of a file; null for folders.
  final int? size;

  const TrashEntry({
    required this.location,
    required this.name,
    required this.type,
    this.originalPath,
    this.deletedAt,
    this.size,
  });

  /// No `.trashinfo`: origin unknown, so it can only be deleted.
  bool get isOrphan => originalPath == null;

  /// Name it had and gets back on restore.
  String get displayName {
    final path = originalPath;
    return path == null ? name : p.basename(path);
  }

  bool get isDirectory => type == FileSystemEntityType.directory;

  String get trashedPath => p.join(location.filesDir, name);

  String get infoPath => p.join(location.infoDir, '$name.trashinfo');

  @override
  List<Object?> get props => [location, name, originalPath, deletedAt, type, size];
}
