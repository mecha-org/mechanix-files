import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/trash/bloc/trash_event.dart';
import 'package:mechanix_files/features/trash/bloc/trash_state.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/features/trash/data/repositories/trash_repository.dart';

class TrashBloc extends Bloc<TrashEvent, TrashState> {
  final TrashRepository trashRepository;

  TrashBloc({required this.trashRepository}) : super(const TrashState()) {
    on<MoveToTrash>(_onMoveToTrash);
    on<LoadTrash>(_onLoadTrash);
    on<RestoreFromTrash>(_onRestoreFromTrash);
    on<DeleteFromTrash>(_onDeleteFromTrash);
    on<EmptyTrash>(_onEmptyTrash);
    on<DeletePaths>(_onDeletePaths);

    // Relists when other programs change a trash.
    _trashChanges = trashRepository.changes().listen((_) => add(LoadTrash()));
  }

  StreamSubscription<void>? _trashChanges;

  /// Listings started; only the latest one sets the entries.
  int _listings = 0;

  @override
  Future<void> close() async {
    await _trashChanges?.cancel();
    return super.close();
  }

  Future<void> _onLoadTrash(LoadTrash event, Emitter<TrashState> emit) async {
    emit(state.copyWith(loading: true));
    try {
      await _measure(await _list(emit), emit);
    } catch (e, stack) {
      AppLogger.e('Listing the trash', error: e, stack: stack);
      emit(state.copyWith(loading: false));
    }
  }

  Future<void> _onMoveToTrash(MoveToTrash event, Emitter<TrashState> emit) =>
      // Relisting also starts watching a drive trash created by this move.
      _run(() => trashRepository.moveToTrash(event.paths), event.completer, emit);

  Future<void> _onRestoreFromTrash(
    RestoreFromTrash event,
    Emitter<TrashState> emit,
  ) => _run(
    () => trashRepository.restore(event.entries, strategies: event.strategies),
    event.completer,
    emit,
  );

  Future<void> _onDeleteFromTrash(
    DeleteFromTrash event,
    Emitter<TrashState> emit,
  ) => _run(
    () => trashRepository.deletePermanently(event.entries),
    event.completer,
    emit,
  );

  Future<void> _onEmptyTrash(EmptyTrash event, Emitter<TrashState> emit) async {
    emit(state.copyWith(emptying: true));
    try {
      await _run(
        () => trashRepository.emptyTrash(progress: event.progress),
        event.completer,
        emit,
      );
    } finally {
      emit(state.copyWith(emptying: false));
    }
  }

  /// Not in a trash, so nothing to relist.
  Future<void> _onDeletePaths(DeletePaths event, Emitter<TrashState> emit) =>
      _run(
        () => trashRepository.deletePaths(
          event.paths,
          progress: event.progress,
        ),
        event.completer,
        emit,
        relist: false,
      );

  /// Runs [operation] and completes [completer] with its result or error;
  /// relists the trash first unless not [relist].
  Future<void> _run<T>(
    Future<T> Function() operation,
    Completer<T>? completer,
    Emitter<TrashState> emit, {
    bool relist = true,
  }) async {
    final T result;
    try {
      result = await operation();
    } catch (e, stack) {
      AppLogger.e('Trash operation', error: e, stack: stack);
      completer?.completeError(e, stack);
      return;
    }
    List<TrashEntry>? entries;
    if (relist) {
      try {
        entries = await _list(emit);
      } catch (e, stack) {
        AppLogger.e('Listing the trash', error: e, stack: stack);
      }
    }
    completer?.complete(result);
    await _measure(entries, emit);
  }

  /// Lists all trashes into [TrashState.entries]; null, with nothing set,
  /// if a newer listing started meanwhile (listings run in parallel).
  Future<List<TrashEntry>?> _list(Emitter<TrashState> emit) async {
    final listing = ++_listings;
    final entries = await trashRepository.listTrash();
    if (listing != _listings) return null;
    emit(state.copyWith(loading: false, entries: entries));
    return entries;
  }

  /// Sets [TrashState.size], unless a newer listing replaced [entries].
  Future<void> _measure(
    List<TrashEntry>? entries,
    Emitter<TrashState> emit,
  ) async {
    if (entries == null) return;
    // Called right after its listing, so that listing is the latest one.
    final listing = _listings;
    try {
      final size = await trashRepository.trashSize(entries);
      if (listing == _listings) emit(state.copyWith(size: size));
    } catch (e, stack) {
      AppLogger.e('Measuring the trash', error: e, stack: stack);
    }
  }
}
