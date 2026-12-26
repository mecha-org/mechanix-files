import 'dart:io' as io;

import 'package:equatable/equatable.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:path/path.dart' as p;

enum FileOperation { copy, move }

/// Which end of a copy or move failed.
enum TransferEnd { source, destination }

/// A file-system failure during a copy or move, at [failedEnd] and [path].
class TransferException implements Exception {
  final TransferEnd failedEnd;
  final String path;
  final Object cause;

  const TransferException(this.failedEnd, this.path, this.cause);

  @override
  String toString() => 'TransferException(${failedEnd.name}, $path): $cause';
}

/// Why a copy or move into [destination] failed or couldn't start, for
/// its error sheet.
class FileOperationError extends Equatable {
  final FileOperation operation;
  final FileErrorKind kind;
  final TransferEnd failedEnd;
  final String destination;

  /// The item that failed, if known.
  final String? path;

  /// Bytes needed and the destination's space, when checked before
  /// starting.
  final int? needed;
  final StorageSpace? space;

  const FileOperationError({
    required this.operation,
    required this.kind,
    required this.failedEnd,
    required this.destination,
    this.path,
    this.needed,
    this.space,
  });

  /// From an error thrown by the copy or move.
  factory FileOperationError.from(
    Object error, {
    required FileOperation operation,
    required String destination,
  }) {
    if (error is TransferException) {
      return FileOperationError(
        operation: operation,
        kind: FileErrorKind.of(error.cause),
        failedEnd: error.failedEnd,
        destination: destination,
        path: error.path,
      );
    }
    // Not from a known step: only a full disk is certain to be the
    // destination's.
    final kind = FileErrorKind.of(error);
    final path = error is io.FileSystemException ? error.path : null;
    final inDestination =
        path != null && (path == destination || p.isWithin(destination, path));
    return FileOperationError(
      operation: operation,
      kind:
          kind == FileErrorKind.noSpace || inDestination
              ? kind
              : FileErrorKind.other,
      failedEnd: TransferEnd.destination,
      destination: destination,
      path: path,
    );
  }

  @override
  List<Object?> get props => [
    operation,
    kind,
    failedEnd,
    destination,
    path,
    needed,
    space?.total,
    space?.free,
  ];
}
