import 'dart:io' as io;
import 'dart:isolate';

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/features/trash/data/models/trash_location.dart';
import 'package:mechanix_files/features/trash/data/trash_info.dart';
import 'package:path/path.dart' as p;

/// Cached folder size, with its `.trashinfo` mtime (seconds).
typedef _CachedSize = ({int size, int mtime});

/// Total size of trashed items. Folder sizes are cached in each trash's
/// `directorysizes` (spec 1.0, as KDE) and measured in an isolate.
class TrashSizes {
  TrashSizes({required FileSystem fs}) : _fs = fs;

  final FileSystem _fs;

  static const _cacheName = 'directorysizes';

  /// Total of [entries]; every location's cache is checked, to drop old lines.
  Future<int> total(
    List<TrashEntry> entries,
    List<TrashLocation> locations,
  ) async {
    var total = 0;
    final folders = <TrashLocation, List<TrashEntry>>{
      for (final location in locations) location: [],
    };
    for (final entry in entries) {
      if (entry.isDirectory) {
        folders.putIfAbsent(entry.location, () => []).add(entry);
      } else {
        total += entry.size ?? 0;
      }
    }
    for (final MapEntry(key: location, value: dirs) in folders.entries) {
      total += await _folderTotal(location, dirs);
    }
    return total;
  }

  /// Size of [dirs] in [location], from the cache or measured; updates it.
  Future<int> _folderTotal(
    TrashLocation location,
    List<TrashEntry> dirs,
  ) async {
    final cached = await _read(location);
    final cache = <String, _CachedSize>{};
    final toMeasure = <TrashEntry>[];
    final mtimes = <String, int>{};
    var total = 0;

    for (final dir in dirs) {
      // An orphan has no info file to check the cache against.
      if (dir.isOrphan) {
        toMeasure.add(dir);
        continue;
      }
      final mtime = await _infoMtime(dir);
      final hit = cached[dir.name];
      if (hit != null && hit.mtime == mtime) {
        cache[dir.name] = hit;
        total += hit.size;
      } else {
        toMeasure.add(dir);
        mtimes[dir.name] = mtime;
      }
    }

    if (toMeasure.isNotEmpty) {
      final sizes = await _measure([for (final dir in toMeasure) dir.trashedPath]);
      for (final dir in toMeasure) {
        final size = sizes[dir.trashedPath] ?? 0;
        total += size;
        final mtime = mtimes[dir.name];
        if (mtime != null) cache[dir.name] = (size: size, mtime: mtime);
      }
    }

    if (!_sameCache(cached, cache)) await _write(location, cache);
    return total;
  }

  Future<int> _infoMtime(TrashEntry entry) async =>
      (await _fs.stat(entry.infoPath)).modified.millisecondsSinceEpoch ~/ 1000;

  /// Size of the files in each folder of [paths].
  Future<Map<String, int>> _measure(List<String> paths) async {
    if (_fs is LocalFileSystem) {
      return Isolate.run(() => {for (final path in paths) path: _sizeOf(path)});
    }
    // Other file systems (tests) can't be used from an isolate.
    final sizes = <String, int>{};
    for (final path in paths) {
      var size = 0;
      await for (final entity in _fs
          .directory(path)
          .list(recursive: true, followLinks: false)) {
        if (entity is File) size += await entity.length();
      }
      sizes[path] = size;
    }
    return sizes;
  }

  /// Size of the files under [dir]; no symlinks, unreadable items skipped.
  static int _sizeOf(String dir) {
    var size = 0;
    final pending = [dir];
    while (pending.isNotEmpty) {
      final List<io.FileSystemEntity> children;
      try {
        children = io.Directory(
          pending.removeLast(),
        ).listSync(followLinks: false);
      } on io.FileSystemException {
        continue;
      }
      for (final child in children) {
        if (child is io.Directory) {
          pending.add(child.path);
        } else if (child is io.File) {
          try {
            size += child.lengthSync();
          } on io.FileSystemException {
            // Unreadable: not counted.
          }
        }
      }
    }
    return size;
  }

  /// The cache of [location]; empty if missing or unreadable.
  Future<Map<String, _CachedSize>> _read(TrashLocation location) async {
    final file = _fs.file(p.join(location.root, _cacheName));
    final cache = <String, _CachedSize>{};
    try {
      if (!await file.exists()) return cache;
      for (final line in await file.readAsLines()) {
        final parts = line.split(' ');
        if (parts.length != 3) continue;
        final size = int.tryParse(parts[0]);
        final mtime = int.tryParse(parts[1]);
        final name = TrashInfo.decodePath(parts[2]);
        if (size == null || mtime == null || name == null) continue;
        cache[name] = (size: size, mtime: mtime);
      }
    } on FileSystemException catch (e) {
      AppLogger.e('Reading ${file.path}', error: e);
    }
    return cache;
  }

  /// Writes via a temp file and rename, so readers never see half a file.
  Future<void> _write(
    TrashLocation location,
    Map<String, _CachedSize> cache,
  ) async {
    final path = p.join(location.root, _cacheName);
    final temp = _fs.file('$path.${io.pid}.tmp');
    final buffer = StringBuffer();
    for (final MapEntry(key: name, value: entry) in cache.entries) {
      buffer.writeln(
        '${entry.size} ${entry.mtime} ${TrashInfo.encodePath(name)}',
      );
    }
    try {
      await temp.writeAsString(buffer.toString(), flush: true);
      await temp.rename(path);
    } on FileSystemException catch (e) {
      // Read-only drive: measured again next time.
      AppLogger.e('Writing $path', error: e);
      try {
        if (await temp.exists()) await temp.delete();
      } on FileSystemException {
        // Nothing more to do.
      }
    }
  }

  static bool _sameCache(
    Map<String, _CachedSize> previous,
    Map<String, _CachedSize> current,
  ) =>
      previous.length == current.length &&
      previous.entries.every((entry) => current[entry.key] == entry.value);
}
