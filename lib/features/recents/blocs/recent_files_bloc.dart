import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/recents/data/models/recent_files.dart';
import 'package:mechanix_files/features/recents/blocs/recent_file_state.dart';
import 'package:mechanix_files/features/recents/data/repositories/recent_files_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'recent_file_event.dart';

class RecentFilesBloc extends Bloc<RecentFilesEvent, RecentFileState> {
  final RecentFilesRepository recentFilesRepository;

  RecentFilesBloc({required this.recentFilesRepository})
    : super(const RecentFileState()) {
    on<LoadRecentFiles>(_onLoadRecentFiles);
    on<AddToRecentFiles>(_onAddToRecentFiles);
    on<RemoveFromRecentFiles>(_onRemoveFromRecentFiles);
  }

  Future<void> _onLoadRecentFiles(
    LoadRecentFiles event,
    Emitter<RecentFileState> emit,
  ) async {
    emit(state.copyWith(loading: true));
    try {
      emit(state.copyWith(loading: false, files: await _existingFiles()));
    } catch (e, stack) {
      AppLogger.e('Loading recent files', error: e, stack: stack);
      emit(state.copyWith(loading: false));
    }
  }

  /// Saves the open, then moves the file to the top with its new time.
  Future<void> _onAddToRecentFiles(
    AddToRecentFiles event,
    Emitter<RecentFileState> emit,
  ) async {
    await recentFilesRepository.addRecentFile(event.path);
    try {
      emit(state.copyWith(files: await _existingFiles()));
    } catch (e, stack) {
      AppLogger.e('Loading recent files', error: e, stack: stack);
    }
  }

  Future<void> _onRemoveFromRecentFiles(
    RemoveFromRecentFiles event,
    Emitter<RecentFileState> emit,
  ) async {
    // Not saved: kept on screen, so it doesn't come back on the next load.
    if (!await recentFilesRepository.removeRecentFile(event.path)) return;
    emit(
      state.copyWith(
        files: [
          for (final file in state.files)
            if (file.path != event.path) file,
        ],
      ),
    );
  }

  /// Saved recent files that still exist, newest first.
  Future<List<RecentFile>> _existingFiles() async {
    final fileSystem = AppFileSystem.instance;
    final recentFiles = await recentFilesRepository.getRecentFiles();
    return [
      for (final recent in recentFiles)
        if (fileSystem.file(recent.path).existsSync()) recent,
    ];
  }
}
