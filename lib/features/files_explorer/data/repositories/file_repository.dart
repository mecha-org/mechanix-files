import 'package:file/file.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/models/file_operation_error.dart';

abstract class FileRepository {
  Future<void> createFolder(String path, String folderName);

  Future<void> renameEntity(String oldPath, String newName);

  /// What stops [operation] of [sourcePaths] into [destinationPath],
  /// checked before starting as KDE does: write access, then space. Null if
  /// nothing is known to. The size measured is kept in [progress].
  Future<FileOperationError?> checkBeforeStart(
    FileOperation operation,
    List<String> sourcePaths,
    String destinationPath, {
    CopyProgress? progress,
  });

  /// Copies [sourcePaths] into [destinationPath]. Failures are thrown as
  /// [TransferException].
  Future<void> copyEntities(
    List<String> sourcePaths,
    String destinationPath, {
    ConflictResolutionStrategy strategy = ConflictResolutionStrategy.replace,
    CopyProgress? progress,
  });

  /// Moves [sourcePaths] into [destinationPath]; to another storage by
  /// copying, then deleting the originals, with [progress]. Failures are
  /// thrown as [TransferException].
  Future<void> moveEntities(
    List<String> sourcePaths,
    String destinationPath, {
    ConflictResolutionStrategy strategy = ConflictResolutionStrategy.replace,
    CopyProgress? progress,
  });

  Future<FileStat> getFileDetails(String path);

  Future<bool> entityExists(String path);

  Future<List<FileSystemEntity>> getPaginatedFileSystemList({
    String path,
    int page,
    int pageSize,
  });
}
