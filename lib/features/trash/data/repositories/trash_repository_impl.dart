import 'dart:convert';
import 'dart:io' as io;

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:mechanix_files/core/constants/errno.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/trash/data/models/delete_progress.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/features/trash/data/models/trash_location.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';
import 'package:mechanix_files/features/trash/data/repositories/trash_repository.dart';
import 'package:mechanix_files/features/trash/data/trash_info.dart';
import 'package:mechanix_files/features/trash/services/trash_locations.dart';
import 'package:mechanix_files/features/trash/services/trash_sizes.dart';
import 'package:mechanix_files/features/trash/services/trash_system.dart';
import 'package:mechanix_files/features/trash/services/trash_watcher.dart';
import 'package:path/path.dart' as p;

/// Trash per the freedesktop spec, as KDE does; other file managers share it.
class TrashRepositoryImpl implements TrashRepository {
  TrashRepositoryImpl({
    FileSystem? fs,
    TrashSystem? system,
    DateTime Function()? clock,
  }) : _fs = fs ?? AppFileSystem.instance,
       _system = system ?? LocalTrashSystem(),
       _clock = clock ?? DateTime.now {
    _locations = TrashLocations(fs: _fs, system: _system);
    _watcher = TrashWatcher(fs: _fs);
    _sizes = TrashSizes(fs: _fs);
  }

  final FileSystem _fs;
  final TrashSystem _system;
  final DateTime Function() _clock;
  late final TrashLocations _locations;
  late final TrashWatcher _watcher;
  late final TrashSizes _sizes;
  bool _watching = false;

  /// Longest file name most filesystems allow, in bytes.
  static const _maxNameBytes = 255;

  @override
  Future<TrashResult> moveToTrash(List<String> paths) async {
    final trashed = <TrashedItem>[];
    final failed = <String, TrashFailure>{};
    // One by one: each item reserves its own name in the trash.
    for (final path in paths) {
      try {
        trashed.add(await _trashOne(path));
      } on _NotTrashed catch (e) {
        AppLogger.i('Not moved to trash: $path (${e.reason})');
        failed[path] = e.reason;
      } on TrashUnavailable catch (e) {
        AppLogger.i('Not moved to trash: $path ($e)');
        failed[path] =
            e.noTrashOnFilesystem
                ? TrashFailure.noTrash
                : TrashFailure.notTrashable;
      } on FileSystemException catch (e) {
        AppLogger.e('Moving $path to trash', error: e);
        failed[path] = _failureOf(e);
      } catch (e, stack) {
        AppLogger.e('Moving $path to trash', error: e, stack: stack);
        failed[path] = TrashFailure.failed;
      }
    }
    return TrashResult(trashed: trashed, failed: failed);
  }

  /// Reserves the name with the `.trashinfo`, then moves the item.
  Future<TrashedItem> _trashOne(String path) async {
    final type = await _fs.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      throw const _NotTrashed(TrashFailure.notFound);
    }
    final realPath = await _locations.realPathOf(path);
    _checkTrashable(realPath);

    final location = await _locations.forPath(path);
    // Trashing a folder that contains the trash would move it into itself.
    if (location.root == realPath || p.isWithin(realPath, location.root)) {
      throw const _NotTrashed(TrashFailure.notTrashable);
    }
    await _locations.ensureExists(location);

    final deletedAt = _clock();
    final name = await _reserveName(location, p.basename(path), type);
    final info = _fs.file(p.join(location.infoDir, '$name.trashinfo'));
    try {
      await info.writeAsString(
        TrashInfo(
          // Relative to the drive in a drive's trash.
          path:
              location.isHome
                  ? realPath
                  : p.relative(realPath, from: location.topdir),
          deletedAt: deletedAt,
        ).encode(),
        flush: true,
      );
      await _entity(path, type).rename(p.join(location.filesDir, name));
    } catch (_) {
      await _deleteQuietly(info);
      rethrow;
    }
    return TrashedItem(
      location: location,
      name: name,
      originalPath: path,
      deletedAt: deletedAt,
    );
  }

  @override
  Stream<void> changes() {
    if (!_watching) {
      _watching = true;
      _startWatching();
    }
    return _watcher.changes;
  }

  Future<void> _startWatching() async {
    try {
      // The home trash may not exist yet; create it so it can be watched.
      await _locations.ensureExists(_locations.home);
      _watcher.watch(await _locations.existing());
    } catch (e, stack) {
      AppLogger.e('Watching the trash', error: e, stack: stack);
    }
  }

  @override
  Future<List<TrashEntry>> listTrash() async {
    final entries = <TrashEntry>[];
    final locations = await _locations.existing();
    // Follows drives plugged in or out since the last listing.
    if (_watching) _watcher.watch(locations);
    for (final location in locations) {
      entries.addAll(await _listLocation(location));
    }
    // Newest first; entries without a date (orphans) last.
    entries.sort((first, second) {
      final firstDate = first.deletedAt;
      final secondDate = second.deletedAt;
      if (firstDate == null || secondDate == null) {
        return (firstDate == null ? 1 : 0) - (secondDate == null ? 1 : 0);
      }
      return secondDate.compareTo(firstDate);
    });
    return entries;
  }

  /// Items with readable info, then the rest of `files/` as orphans.
  Future<List<TrashEntry>> _listLocation(TrashLocation location) async {
    final entries = <String, TrashEntry>{};
    final infoDir = _fs.directory(location.infoDir);
    if (await infoDir.exists()) {
      await for (final info in infoDir.list(followLinks: false)) {
        if (info is! File || !info.path.endsWith('.trashinfo')) continue;
        final entry = await _readEntry(location, info);
        if (entry != null) entries[entry.name] = entry;
      }
    }
    final filesDir = _fs.directory(location.filesDir);
    if (await filesDir.exists()) {
      await for (final item in filesDir.list(followLinks: false)) {
        final name = p.basename(item.path);
        if (entries.containsKey(name)) continue;
        try {
          final orphan = await _entryOf(location, name, null, null);
          if (orphan != null) entries[name] = orphan;
        } on FileSystemException catch (e) {
          AppLogger.e('Reading ${item.path}', error: e);
        }
      }
    }
    return entries.values.toList();
  }

  /// Entry for [info]; null if unreadable or its item is gone.
  Future<TrashEntry?> _readEntry(TrashLocation location, File info) async {
    final fileName = p.basename(info.path);
    final name = fileName.substring(0, fileName.length - '.trashinfo'.length);
    try {
      final parsed = TrashInfo.parse(await info.readAsString());
      if (parsed == null) return null;
      final topdir = location.topdir;
      // A drive's trash stores paths relative to the drive.
      final originalPath =
          topdir == null || p.isAbsolute(parsed.path)
              ? parsed.path
              : p.join(topdir, parsed.path);
      return await _entryOf(
        location,
        name,
        p.normalize(originalPath),
        parsed.deletedAt,
      );
    } on FileSystemException catch (e) {
      AppLogger.e('Reading ${info.path}', error: e);
      return null;
    }
  }

  /// The entry for `files/<name>`; null if it doesn't exist.
  Future<TrashEntry?> _entryOf(
    TrashLocation location,
    String name,
    String? originalPath,
    DateTime? deletedAt,
  ) async {
    final trashed = p.join(location.filesDir, name);
    final type = await _fs.type(trashed, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    return TrashEntry(
      location: location,
      name: name,
      originalPath: originalPath,
      deletedAt: deletedAt,
      type: type,
      size:
          type == FileSystemEntityType.file
              ? (await _fs.stat(trashed)).size
              : null,
    );
  }

  @override
  Future<List<TrashEntry>> restoreConflicts(List<TrashEntry> entries) async {
    final conflicts = <TrashEntry>[];
    for (final entry in entries) {
      final path = entry.originalPath;
      if (path == null) continue;
      final type = await _fs.type(path, followLinks: false);
      if (type != FileSystemEntityType.notFound) conflicts.add(entry);
    }
    return conflicts;
  }

  @override
  Future<RestoreResult> restore(
    List<TrashEntry> entries, {
    Map<String, ConflictResolutionStrategy> strategies = const {},
  }) async {
    final restored = <String>[];
    final failed = <String, TrashFailure>{};
    var skipped = 0;
    for (final entry in entries) {
      final path = entry.originalPath ?? entry.trashedPath;
      final strategy =
          strategies[entry.infoPath] ?? ConflictResolutionStrategy.skip;
      try {
        if (await _restoreOne(entry, strategy)) {
          restored.add(path);
        } else {
          skipped++;
        }
      } on _NotTrashed catch (e) {
        AppLogger.i('Not restored: $path (${e.reason})');
        failed[path] = e.reason;
      } on FileSystemException catch (e) {
        AppLogger.e('Restoring $path', error: e);
        failed[path] = _failureOf(e);
      } catch (e, stack) {
        AppLogger.e('Restoring $path', error: e, stack: stack);
        failed[path] = TrashFailure.failed;
      }
    }
    return RestoreResult(restored: restored, skipped: skipped, failed: failed);
  }

  /// Moves the item back, then removes its info; false if skipped.
  Future<bool> _restoreOne(
    TrashEntry entry,
    ConflictResolutionStrategy strategy,
  ) async {
    final target = entry.originalPath;
    // An orphan has nowhere to go back to.
    if (target == null || !p.isAbsolute(target)) {
      throw const _NotTrashed(TrashFailure.locationUnavailable);
    }
    // Rename only: the target must be on the trash's filesystem.
    if (!await _locations.sameMount(target, entry.location.root)) {
      throw const _NotTrashed(TrashFailure.locationUnavailable);
    }

    final existing = await _fs.type(target, followLinks: false);
    // Replace: the existing item is set aside, deleted only once restored.
    FileSystemEntity? replaced;
    if (existing != FileSystemEntityType.notFound) {
      if (strategy == ConflictResolutionStrategy.skip) return false;
      final aside = _asideName(target);
      await _entity(target, existing).rename(aside);
      replaced = _entity(aside, existing);
    }
    try {
      await _fs.directory(p.dirname(target)).create(recursive: true);
      await _entity(entry.trashedPath, entry.type).rename(target);
    } catch (_) {
      // Put the existing item back.
      await replaced?.rename(target);
      rethrow;
    }
    if (replaced != null) {
      try {
        await replaced.delete(recursive: true);
      } on FileSystemException catch (e) {
        AppLogger.e('Removing replaced ${replaced.path}', error: e);
      }
    }
    await _deleteQuietly(_fs.file(entry.infoPath));
    return true;
  }

  /// A hidden free name next to [path] for an item being replaced.
  String _asideName(String path) => p.join(
    p.dirname(path),
    '.${p.basename(path)}.replaced-${_clock().microsecondsSinceEpoch}',
  );

  @override
  Future<int> trashSize(List<TrashEntry> entries) async =>
      _sizes.total(entries, await _locations.existing());

  @override
  Future<DeleteResult> deletePermanently(List<TrashEntry> entries) async {
    final deleted = <String>[];
    final failed = <String, TrashFailure>{};
    for (final entry in entries) {
      final path = entry.trashedPath;
      try {
        // Item first, so a leftover info file (ignored) is all that can remain.
        final type = await _fs.type(path, followLinks: false);
        if (type != FileSystemEntityType.notFound) {
          await _entity(path, type).delete(recursive: true);
        }
        // An orphan may still have an unreadable info file.
        final info = _fs.file(entry.infoPath);
        if (await info.exists()) await _deleteQuietly(info);
        deleted.add(path);
      } on FileSystemException catch (e) {
        AppLogger.e('Deleting $path', error: e);
        failed[path] = _failureOf(e);
      } catch (e, stack) {
        AppLogger.e('Deleting $path', error: e, stack: stack);
        failed[path] = TrashFailure.failed;
      }
    }
    return DeleteResult(deleted: deleted, failed: failed);
  }

  @override
  Future<bool> canTrashIn(String folder) => _locations.canTrashIn(folder);

  @override
  Future<DeleteResult> deletePaths(
    List<String> paths, {
    DeleteProgress? progress,
  }) async {
    final deleted = <String>[];
    final failed = <String, TrashFailure>{};
    progress?.report(0, paths.length);
    for (var index = 0; index < paths.length; index++) {
      if (progress?.isCancelled ?? false) break;
      final path = paths[index];
      try {
        final type = await _fs.type(path, followLinks: false);
        if (type == FileSystemEntityType.notFound) {
          failed[path] = TrashFailure.notFound;
        } else {
          await _entity(path, type).delete(recursive: true);
          deleted.add(path);
        }
      } on FileSystemException catch (e) {
        AppLogger.e('Deleting $path', error: e);
        failed[path] = _failureOf(e);
      }
      progress?.report(index + 1, paths.length);
    }
    return DeleteResult(deleted: deleted, failed: failed);
  }

  /// As KDE: each item, then its info only if the item went; stray info last.
  @override
  Future<DeleteResult> emptyTrash({DeleteProgress? progress}) async {
    final deleted = <String>[];
    final failed = <String, TrashFailure>{};
    final locations = await _locations.existing();

    // Listed first, so the progress has a total.
    final items = <(TrashLocation, FileSystemEntity)>[];
    for (final location in locations) {
      final files = _fs.directory(location.filesDir);
      if (!await files.exists()) continue;
      await for (final item in files.list(followLinks: false)) {
        items.add((location, item));
      }
    }

    progress?.report(0, items.length);
    for (var index = 0; index < items.length; index++) {
      if (progress?.isCancelled ?? false) break;
      final (location, item) = items[index];
      try {
        await item.delete(recursive: true);
        deleted.add(item.path);
        final info = _fs.file(
          p.join(location.infoDir, '${p.basename(item.path)}.trashinfo'),
        );
        if (await info.exists()) await _deleteQuietly(info);
      } on FileSystemException catch (e) {
        AppLogger.e('Deleting ${item.path}', error: e);
        failed[item.path] = _failureOf(e);
      }
      progress?.report(index + 1, items.length);
    }

    if (!(progress?.isCancelled ?? false)) {
      for (final location in locations) {
        await _deleteStrayInfo(location);
      }
    }
    return DeleteResult(deleted: deleted, failed: failed);
  }

  /// Deletes `.trashinfo` files whose item is gone.
  Future<void> _deleteStrayInfo(TrashLocation location) async {
    final infoDir = _fs.directory(location.infoDir);
    if (!await infoDir.exists()) return;
    await for (final info in infoDir.list(followLinks: false)) {
      final fileName = p.basename(info.path);
      if (info is! File || !fileName.endsWith('.trashinfo')) continue;
      final name = fileName.substring(
        0,
        fileName.length - '.trashinfo'.length,
      );
      final type = await _fs.type(
        p.join(location.filesDir, name),
        followLinks: false,
      );
      if (type == FileSystemEntityType.notFound) await _deleteQuietly(info);
    }
  }

  /// Refuses the home folder, `/` and anything in a trash.
  void _checkTrashable(String realPath) {
    final home = p.normalize(_system.homeDir);
    final insideTrash = TrashLocations.isTrashPath(
      realPath,
      dataHome: _system.dataHome,
    );
    if (realPath == '/' || realPath == home || insideTrash) {
      throw const _NotTrashed(TrashFailure.notTrashable);
    }
  }

  /// Free name: `name`, `name.2.ext`, …, taken by creating its info file.
  Future<String> _reserveName(
    TrashLocation location,
    String base,
    FileSystemEntityType type,
  ) async {
    // Folders and dotfiles keep their whole name before the number.
    final extension =
        type == FileSystemEntityType.directory ? '' : p.extension(base);
    final stem = base.substring(0, base.length - extension.length);

    for (var number = 1; number < 10000; number++) {
      final suffix = number == 1 ? extension : '.$number$extension';
      final name = _fitName(stem, suffix);
      final info = _fs.file(p.join(location.infoDir, '$name.trashinfo'));
      if (!await _createExclusive(info)) continue; // Taken.
      final inFiles = await _fs.type(
        p.join(location.filesDir, name),
        followLinks: false,
      );
      if (inFiles == FileSystemEntityType.notFound) return name;
      await _deleteQuietly(info);
    }
    throw const _NotTrashed(TrashFailure.failed);
  }

  /// Creates [file] only if missing (O_EXCL); false if it exists.
  /// package:file ignores `exclusive`, so dart:io is used.
  Future<bool> _createExclusive(File file) async {
    if (_fs is LocalFileSystem) {
      try {
        await io.File(file.path).create(exclusive: true);
        return true;
      } on FileSystemException {
        if (await file.exists()) return false;
        rethrow;
      }
    }
    // Other file systems (tests): check, then create.
    if (await file.exists()) return false;
    await file.create();
    return true;
  }

  /// [stem] + [suffix], shortened so `<name>.trashinfo` fits the name limit.
  static String _fitName(String stem, String suffix) {
    int bytes(String s) => utf8.encode('$s$suffix.trashinfo').length;
    if (bytes(stem) <= _maxNameBytes) return '$stem$suffix';
    final runes = stem.runes.toList();
    while (runes.isNotEmpty &&
        bytes(String.fromCharCodes(runes)) > _maxNameBytes) {
      runes.removeLast();
    }
    return '${String.fromCharCodes(runes)}$suffix';
  }

  /// The item itself: a symlink is moved as a link, not its target.
  FileSystemEntity _entity(String path, FileSystemEntityType type) =>
      switch (type) {
        FileSystemEntityType.link => _fs.link(path),
        FileSystemEntityType.directory => _fs.directory(path),
        _ => _fs.file(path),
      };

  Future<void> _deleteQuietly(File file) async {
    try {
      await file.delete();
    } on FileSystemException catch (e) {
      AppLogger.e('Removing ${file.path}', error: e);
    }
  }

  static TrashFailure _failureOf(FileSystemException e) => switch (e
      .osError
      ?.errorCode) {
    Errno.notPermitted ||
    Errno.accessDenied ||
    Errno.readOnly => TrashFailure.permissionDenied,
    Errno.notFound => TrashFailure.notFound,
    Errno.crossDevice => TrashFailure.notTrashable,
    _ => TrashFailure.failed,
  };
}

class _NotTrashed implements Exception {
  final TrashFailure reason;

  const _NotTrashed(this.reason);
}
