import 'dart:async';
import 'package:file/file.dart';
import 'package:mechanix_files/core/constants/errno.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/models/file_operation_error.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/file_repository.dart';
import 'package:path/path.dart' as p;

/// Bytes read and written at a time in a copy with progress.
const _chunkBytes = 1 << 20;

class FileRepositoryImpl implements FileRepository {
  final FileSystem _fs;
  final StorageProbe _probe;

  FileRepositoryImpl({FileSystem? fs, StorageProbe probe = const StorageProbe()})
    : _fs = fs ?? AppFileSystem.instance,
      _probe = probe;

  @override
  Future<List<FileSystemEntity>> getPaginatedFileSystemList({
    String path = '/',
    int page = 1,
    int pageSize = 50,
  }) async {
    try {
      final Directory dir = _fs.directory(path);

      if (!dir.existsSync()) {
        return [];
      }

      final int start = (page - 1) * pageSize;

      // Use skip/take directly on the stream for pagination
      final items =
          await dir
              .list(recursive: false, followLinks: false)
              .skip(start)
              .take(pageSize)
              .toList();

      return items;
    } catch (e, stackTrace) {
      AppLogger.e("Failed to list file system at $path: $e, $stackTrace");
      return [];
    }
  }

  @override
  Future<void> createFolder(String path, String folderName) async {
    final dir = _fs.directory(path).childDirectory(folderName);
    if (!dir.existsSync()) {
      dir.createSync();
    }
  }

  @override
  Future<void> renameEntity(String oldPath, String newName) async {
    final newPath = p.join(p.dirname(oldPath), newName);
    final type = _fs.typeSync(oldPath);

    if (type == FileSystemEntityType.directory) {
      await _fs.directory(oldPath).rename(newPath);
    } else {
      await _fs.file(oldPath).rename(newPath);
    }
  }

  @override
  Future<FileOperationError?> checkBeforeStart(
    FileOperation operation,
    List<String> sourcePaths,
    String destinationPath, {
    CopyProgress? progress,
  }) async {
    FileOperationError blocked(
      FileErrorKind kind,
      TransferEnd failedEnd, {
      String? path,
      int? needed,
      StorageSpace? space,
    }) => FileOperationError(
      operation: operation,
      kind: kind,
      failedEnd: failedEnd,
      destination: destinationPath,
      path: path,
      needed: needed,
      space: space,
    );

    if (!_probe.canWrite(destinationPath)) {
      return blocked(
        FileErrorKind.noPermission,
        TransferEnd.destination,
        path: destinationPath,
      );
    }

    var counted = sourcePaths;
    if (operation == FileOperation.move) {
      // Moving removes the item from its folder.
      for (final source in sourcePaths) {
        if (!_probe.canWrite(p.dirname(source))) {
          return blocked(
            FileErrorKind.noPermission,
            TransferEnd.source,
            path: source,
          );
        }
      }
      // A move within one storage is a rename: only items from other
      // storages take space. One lookup per folder.
      final folders = {for (final source in sourcePaths) p.dirname(source)}
          .toList();
      final storages = await _probe.storagesOf([destinationPath, ...folders]);
      final target = storages.first;
      final storageOf = {
        for (var i = 0; i < folders.length; i++) folders[i]: storages[i + 1],
      };
      counted = [
        for (final source in sourcePaths)
          if (storageOf[p.dirname(source)] != target) source,
      ];
      if (counted.isEmpty) return null;
    }

    // Measured once: the progress bar uses the same total.
    final space = await _probe.spaceOf(destinationPath);
    if (space == null && progress == null) return null;
    final needed = await _totalBytes(counted, progress);
    // Cancelled while counting: the copy stops at once.
    if (progress?.isCancelled ?? false) return null;
    progress?.totalBytes = needed;
    if (space == null || needed <= space.free) return null;
    return blocked(
      FileErrorKind.noSpace,
      TransferEnd.destination,
      needed: needed,
      space: space,
    );
  }

  /// Runs [action]; a file-system failure is rethrown as failed at
  /// [failedEnd], with the failing path or [path].
  Future<T> _on<T>(
    TransferEnd failedEnd,
    String path,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on FileSystemException catch (e) {
      throw TransferException(failedEnd, e.path ?? path, e);
    }
  }

  @override
  Future<void> copyEntities(
    List<String> sourcePaths,
    String destinationPath, {
    ConflictResolutionStrategy strategy = ConflictResolutionStrategy.replace,
    CopyProgress? progress,
  }) async {
    await _copyAll(sourcePaths, destinationPath, strategy, progress);
    _finish(progress);
  }

  /// Shows 100% when [progress] ran to the end.
  void _finish(CopyProgress? progress) {
    if (progress != null && !progress.isCancelled) progress.report(1, 1);
  }

  /// Copies without the final 100%, so a move can copy item by item.
  Future<void> _copyAll(
    List<String> sourcePaths,
    String destinationPath,
    ConflictResolutionStrategy strategy,
    CopyProgress? progress,
  ) async {
    // Items that will really be copied: not onto themselves, and not
    // over an existing name when skipping.
    final toCopy = <String>[];
    for (final srcPath in sourcePaths) {
      final destPath = p.join(destinationPath, p.basename(srcPath));

      // Copying into the folder the item is already in.
      if (p.normalize(srcPath) == p.normalize(destPath)) continue;

      if (strategy == ConflictResolutionStrategy.skip &&
          (await _fs.file(destPath).exists() ||
              await _fs.directory(destPath).exists())) {
        continue;
      }
      toCopy.add(srcPath);
    }

    // Bytes to copy, for the progress percentage, unless measured already.
    if (progress != null) {
      progress.totalBytes ??= await _totalBytes(toCopy, progress);
    }
    void advance(int bytes) => progress?.addBytes(bytes);

    for (final srcPath in toCopy) {
      if (progress?.isCancelled ?? false) return;
      final name = p.basename(srcPath);
      final destPath = p.join(destinationPath, name);

      final type = _fs.file(srcPath).statSync().type;

      final exists =
          await _fs.file(destPath).exists() ||
          await _fs.directory(destPath).exists();

      if (exists) {
        if (strategy == ConflictResolutionStrategy.replace) {
          // Delete existing before overwriting
          await _on(
            TransferEnd.destination,
            destPath,
            () async =>
                await _fs.directory(destPath).exists()
                    ? await _fs.directory(destPath).delete(recursive: true)
                    : await _fs.file(destPath).delete(),
          );
        }
      }

      if (type == FileSystemEntityType.file) {
        await _copyFile(_fs.file(srcPath), destPath, progress, advance);
      } else if (type == FileSystemEntityType.directory) {
        await _copyDirectory(
          _fs.directory(srcPath),
          _fs.directory(destPath),
          progress,
          advance,
        );
      } else {
        AppLogger.e('Unknown or unsupported entity: $srcPath');
      }
    }
  }

  Future<void> _copyDirectory(
    Directory source,
    Directory destination, [
    CopyProgress? progress,
    void Function(int bytes)? advance,
  ]) async {
    if (!destination.existsSync()) {
      await _on(
        TransferEnd.destination,
        destination.path,
        () => destination.create(recursive: true),
      );
    }

    final entries = await _on(
      TransferEnd.source,
      source.path,
      () => source.list(recursive: false).toList(),
    );
    for (final entity in entries) {
      if (progress?.isCancelled ?? false) return;
      final newPath = p.join(destination.path, p.basename(entity.path));

      if (entity is File) {
        await _copyFile(entity, newPath, progress, advance);
      } else if (entity is Directory) {
        await _copyDirectory(entity, _fs.directory(newPath), progress, advance);
      }
    }
  }

  /// Copies one file; a partly written copy is removed.
  Future<void> _copyFile(
    File source,
    String destPath,
    CopyProgress? progress,
    void Function(int bytes)? advance,
  ) async {
    if (progress == null) {
      try {
        await source.copy(destPath);
      } on FileSystemException catch (e) {
        // copy() names the source either way: if it reads, the
        // destination failed.
        final readable = await _canRead(source);
        throw TransferException(
          readable ? TransferEnd.destination : TransferEnd.source,
          readable ? destPath : source.path,
          e,
        );
      }
      return;
    }

    final input = await _on(TransferEnd.source, source.path, source.open);
    RandomAccessFile? output;
    var complete = false;
    try {
      output = await _on(
        TransferEnd.destination,
        destPath,
        () => _fs.file(destPath).open(mode: FileMode.write),
      );
      while (!progress.isCancelled) {
        final chunk = await _on(
          TransferEnd.source,
          source.path,
          () => input.read(_chunkBytes),
        );
        if (chunk.isEmpty) {
          complete = true;
          break;
        }
        // Throws at once when the disk is full.
        await _on(
          TransferEnd.destination,
          destPath,
          () => output!.writeFrom(chunk),
        );
        advance?.call(chunk.length);
      }
    } finally {
      await _closeQuietly(input);
      if (output != null) {
        await _closeQuietly(output);
        if (!complete) await _deleteQuietly(destPath);
      }
    }
  }

  Future<bool> _canRead(File file) async {
    try {
      await (await file.open()).close();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _closeQuietly(RandomAccessFile file) async {
    try {
      await file.close();
    } on FileSystemException {
      // Already failing.
    }
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      final type = await _fs.type(path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        await _fs.directory(path).delete(recursive: true);
      } else if (type != FileSystemEntityType.notFound) {
        await _fs.file(path).delete();
      }
    } on FileSystemException {
      // Already gone.
    }
  }

  /// Total size of the files in [paths], counting folders' contents; stops
  /// early when [progress] is cancelled.
  Future<int> _totalBytes(List<String> paths, [CopyProgress? progress]) async {
    var total = 0;
    bool cancelled() => progress?.isCancelled ?? false;
    for (final path in paths) {
      if (cancelled()) break;
      try {
        final type = _fs.typeSync(path, followLinks: false);
        if (type == FileSystemEntityType.file) {
          total += _fs.file(path).lengthSync();
        } else if (type == FileSystemEntityType.directory) {
          await for (final entity in _fs
              .directory(path)
              .list(recursive: true, followLinks: false)
              .handleError((_) {})) {
            if (cancelled()) break;
            if (entity is File) {
              try {
                total += await entity.length();
              } catch (_) {}
            }
          }
        }
      } catch (_) {
        // Unreadable: not counted.
      }
    }
    return total;
  }

  @override
  Future<void> moveEntities(
    List<String> sourcePaths,
    String destinationPath, {
    ConflictResolutionStrategy strategy = ConflictResolutionStrategy.replace,
    CopyProgress? progress,
  }) async {
    for (final path in sourcePaths) {
      if (progress?.isCancelled ?? false) return;
      final name = p.basename(path);
      final newPath = p.join(destinationPath, name);

      // Skip if the source and destination paths are the same.
      if (p.normalize(path) == p.normalize(newPath)) {
        continue;
      }

      final isFile = await _fs.file(path).exists();
      final entity = isFile ? _fs.file(path) : _fs.directory(path);

      final destFile = _fs.file(newPath);
      final destDir = _fs.directory(newPath);

      final destExists = await destFile.exists() || await destDir.exists();

      if (destExists) {
        switch (strategy) {
          case ConflictResolutionStrategy.skip:
            continue;
          case ConflictResolutionStrategy.replace:
            await _on(TransferEnd.destination, newPath, () async {
              if (await destDir.exists()) {
                await destDir.delete(recursive: true);
              } else if (await destFile.exists()) {
                await destFile.delete();
              }
            });
            break;
        }
      }

      try {
        await entity.rename(newPath);
      } on FileSystemException catch (e) {
        if (e.osError?.errorCode != Errno.crossDevice) {
          throw _renameFailure(e, path, destinationPath);
        }
        // Another storage: copy, then delete the original, as KDE does.
        // Failed or cancelled: the copy goes, the original stays.
        try {
          await _copyAll(
            [path],
            destinationPath,
            ConflictResolutionStrategy.replace,
            progress,
          );
        } catch (_) {
          await _deleteQuietly(newPath);
          rethrow;
        }
        if (progress?.isCancelled ?? false) {
          await _deleteQuietly(newPath);
          return;
        }
        await _on(TransferEnd.source, path, () => entity.delete(recursive: true));
      }
    }
    _finish(progress);
  }

  /// A failed rename needs write access to both folders: the one that
  /// lacks it is the failed end.
  TransferException _renameFailure(
    FileSystemException error,
    String source,
    String destinationPath,
  ) {
    final sourceFolderWritable = _probe.canWrite(p.dirname(source));
    return sourceFolderWritable
        ? TransferException(TransferEnd.destination, destinationPath, error)
        : TransferException(TransferEnd.source, source, error);
  }

  @override
  Future<FileStat> getFileDetails(String path) async {
    final entity =
        _fs.file(path).existsSync() ? _fs.file(path) : _fs.directory(path);
    return entity.statSync();
  }

  @override
  Future<bool> entityExists(String path) async {
    final fileExists = await _fs.file(path).exists();
    if (fileExists) return true;

    final dirExists = await _fs.directory(path).exists();
    return dirExists;
  }
}
