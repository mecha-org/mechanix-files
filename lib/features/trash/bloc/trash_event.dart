import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/trash/data/models/delete_progress.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';

abstract class TrashEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class MoveToTrash extends TrashEvent {
  final List<String> paths;

  /// Completes with what was moved and what wasn't.
  final Completer<TrashResult>? completer;

  MoveToTrash(this.paths, {this.completer});

  @override
  List<Object?> get props => [paths];
}

/// Lists the items in all trashes into [TrashState.entries].
class LoadTrash extends TrashEvent {}

class RestoreFromTrash extends TrashEvent {
  final List<TrashEntry> entries;

  /// Taken-path strategy by [TrashEntry.infoPath].
  final Map<String, ConflictResolutionStrategy> strategies;

  /// Completes with what was restored, skipped and failed.
  final Completer<RestoreResult>? completer;

  RestoreFromTrash(this.entries, {this.strategies = const {}, this.completer});

  @override
  List<Object?> get props => [entries, strategies];
}

/// Empties all trashes.
class EmptyTrash extends TrashEvent {
  /// Follows the deletes; cancel stops after the current item.
  final DeleteProgress? progress;

  /// Completes with what was deleted and what wasn't.
  final Completer<DeleteResult>? completer;

  EmptyTrash({this.progress, this.completer});
}

/// Deletes items outside any trash for good (e.g. on a phone).
class DeletePaths extends TrashEvent {
  final List<String> paths;

  /// Follows the deletes; cancel stops after the current item.
  final DeleteProgress? progress;

  /// Completes with what was deleted and what wasn't.
  final Completer<DeleteResult>? completer;

  DeletePaths(this.paths, {this.progress, this.completer});

  @override
  List<Object?> get props => [paths];
}

class DeleteFromTrash extends TrashEvent {
  final List<TrashEntry> entries;

  /// Completes with what was deleted and what wasn't.
  final Completer<DeleteResult>? completer;

  DeleteFromTrash(this.entries, {this.completer});

  @override
  List<Object?> get props => [entries];
}
