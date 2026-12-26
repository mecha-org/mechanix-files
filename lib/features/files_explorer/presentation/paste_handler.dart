import 'dart:async';

import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/presentation/conflict_sheet.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

class FileConflict {
  final String path;
  final String fileName;
  final String destination;

  const FileConflict({
    required this.path,
    required this.fileName,
    required this.destination,
  });
}

class PasteHandler {
  /// A paste is running.
  static bool _pasting = false;

  /// Pastes the copied or cut items; ignored while a paste runs.
  static Future<void> handlePaste({
    required BuildContext context,
    required FilesState state,
    required FileManagerController controller,
    required VoidCallback reload,
    String? moveFilepath,

    /// Called instead of the default "N items moved" snackbar after a
    /// successful move, e.g. to offer VIEW.
    void Function(int movedCount)? onMoved,
  }) async {
    if (_pasting) return;
    _pasting = true;
    try {
      await _paste(
        context: context,
        state: state,
        controller: controller,
        reload: reload,
        moveFilepath: moveFilepath,
        onMoved: onMoved,
      );
    } finally {
      _pasting = false;
    }
  }

  static Future<void> _paste({
    required BuildContext context,
    required FilesState state,
    required FileManagerController controller,
    required VoidCallback reload,
    String? moveFilepath,
    void Function(int movedCount)? onMoved,
  }) async {
    final bloc = context.read<FilesBloc>();
    final targetPath = controller.getPathNotifier.value;

    /// ---------------- Single item FLOW ----------------
    if (moveFilepath != null && moveFilepath.isNotEmpty) {
      final l10n = AppLocalizations.of(context)!;
      final completer = Completer<void>();

      totalMovedCount = 1;

      final bar = PasteProgressBar(
        context,
        (percent) => l10n.movingItems(1, percent),
      );
      bloc.add(
        Move(
          sourcePaths: [moveFilepath],
          destinationPath: targetPath,
          completer: completer,
          progress: bar.progress,
        ),
      );

      final outcome = await waitForPaste(bloc, completer);
      final cancelled = bar.cancelled;
      bar.close();
      if (!context.mounted || outcome == PasteOutcome.conflicts) return;
      if (outcome == PasteOutcome.failed) {
        // The error listener shows "Couldn't move the items".
        totalMovedCount = null;
        return;
      }

      if (cancelled) {
        showAppSnackbar(context, l10n.moveCancelled);
      } else if (totalMovedCount != null && totalMovedCount! > 0) {
        if (onMoved != null) {
          onMoved(1);
        } else {
          showAppSnackbar(context, AppLocalizations.of(context)!.itemsMoved(1));
        }
      } else {
        showAppSnackbar(
          context,
          AppLocalizations.of(context)!.noItemsMoved,
        );
      }
      totalMovedCount = null;

      return;
    }

    /// ---------------- MOVE FLOW ----------------
    if (state.isMoveMode) {
      final movePathCount = state.movedPaths.length;
      final hasInvalidMove = state.movedPaths.any((sourcePath) {
        final normalizedSource = p.normalize(sourcePath);
        final normalizedTarget = p.normalize(targetPath);

        return normalizedSource == normalizedTarget ||
            p.dirname(normalizedSource) == normalizedTarget ||
            p.isWithin(normalizedSource, normalizedTarget);
      });

      if (hasInvalidMove) {
        await Future.delayed(const Duration(milliseconds: 200));

        if (!context.mounted) return;
        await showInvalidMoveSheet(
          context: context,
          movePathCount: movePathCount,
        );
        return;
      }

      totalMovedCount = movePathCount;
      final l10n = AppLocalizations.of(context)!;
      final completer = Completer<void>();
      final bar = PasteProgressBar(
        context,
        (percent) => l10n.movingItems(movePathCount, percent),
      );
      bloc.add(
        Move(
          sourcePaths: state.movedPaths,
          destinationPath: targetPath,
          completer: completer,
          progress: bar.progress,
        ),
      );

      final outcome = await waitForPaste(bloc, completer);
      final cancelled = bar.cancelled;
      bar.close();
      if (!context.mounted || outcome == PasteOutcome.conflicts) return;
      if (outcome == PasteOutcome.failed) {
        // The cut items stay ready to paste, to try again.
        totalMovedCount = null;
        return;
      }

      bloc.add(CancelMoveMode());
      reload();

      if (cancelled) {
        showAppSnackbar(context, l10n.moveCancelled);
      } else if (onMoved != null) {
        onMoved(movePathCount);
      } else {
        showAppSnackbar(context, l10n.itemsMoved(movePathCount));
      }

      totalMovedCount = null;
      return;
    }

    /// ---------------- COPY FLOW ----------------
    /// Pastes the copied items here, with a "Copying N items · 45%" snackbar
    /// and CANCEL while it runs.
    if (state.isCopyMode) {
      final l10n = AppLocalizations.of(context)!;

      // A folder can't be copied into itself or one of its subfolders: the
      // copy would keep copying its own output until the disk is full.
      final target = p.normalize(targetPath);
      final copiesIntoItself = state.copiedPaths.any((sourcePath) {
        final source = p.normalize(sourcePath);
        return source == target || p.isWithin(source, target);
      });
      if (copiesIntoItself) {
        // The copied items stay ready to paste somewhere else.
        showAppSnackbar(context, l10n.cannotCopyIntoItself);
        return;
      }


      final completer = Completer<void>();
      final copyPathCount = state.copiedPaths.length;
      totalCopiedCount = copyPathCount;

      final bar = PasteProgressBar(
        context,
        (percent) => l10n.copyingItems(copyPathCount, percent),
      );

      bloc.add(
        Copy(
          sourcePaths: state.copiedPaths,
          destinationPath: targetPath,
          controller: controller,
          completer: completer,
          progress: bar.progress,
        ),
      );

      // Done or cancelled; with name conflicts the copy listener asks
      // about them and shows the result instead.
      final outcome = await waitForPaste(bloc, completer);

      final cancelled = bar.cancelled;
      bar.close();

      if (!context.mounted || outcome == PasteOutcome.conflicts) return;
      if (outcome == PasteOutcome.failed) {
        // The copied items stay ready to paste, to try again.
        totalCopiedCount = null;
        reload();
        return;
      }

      bloc.add(CancelCopyMode());
      reload();

      showAppSnackbar(
        context,
        cancelled ? l10n.copyCancelled : l10n.itemsCopied(copyPathCount),
      );

      totalCopiedCount = null;
      return;
    }
  }

  static Future<void> showInvalidMoveSheet({
    required BuildContext context,
    required int movePathCount,
  }) async {
    await MechanixBottomSheet.showModal<void>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.only(
            left: 16,
            right: 16,
            bottom: 16,
            top: 32,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.cannotMoveFileOverItself,
                  style: Theme.of(context).textTheme.titleMedium,
                ),

                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: MechanixButton.outline(
                        size: ButtonSize.medium,
                        widthSizing: ButtonLayoutSizing.fill,
                        label: AppLocalizations.of(context)!.cancel,
                        onPressed: () {
                          context.read<FilesBloc>().add(CancelMoveMode());

                          Navigator.pop(sheetContext);
                        },
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: MechanixButton.filled(
                        size: ButtonSize.medium,
                        widthSizing: ButtonLayoutSizing.fill,
                        label: movePathCount > 1
                                ? AppLocalizations.of(context)!.skipAll
                                : AppLocalizations.of(context)!.skip,
                        onPressed: () {
                          Navigator.pop(sheetContext);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Future<void> handleConflictsSequentially(
    BuildContext context,
    List<FileConflict> conflicts,
  ) async {
    final filesBloc = context.read<FilesBloc>();

    // Set by "Apply to all" (or Close, which skips the rest).
    ConflictResolutionStrategy? forRest;

    for (var i = 0; i < conflicts.length; i++) {
      final conflict = conflicts[i];
      if (!context.mounted) return;

      var strategy = forRest;
      if (strategy == null) {
        final choice = await showConflictSheet(
          context,
          fileName: conflict.fileName,
          remaining: conflicts.length - i,
        );
        if (choice == null) {
          strategy = forRest = ConflictResolutionStrategy.skip;
        } else {
          strategy = choice.strategy;
          if (choice.applyToAll) forRest = strategy;
        }
      }

      if (strategy == ConflictResolutionStrategy.skip &&
          totalMovedCount != null &&
          totalMovedCount! > 0) {
        totalMovedCount = totalMovedCount! - 1;
      }

      filesBloc.add(
        ContinueMoveWithConflictResolution(
          sourcePaths: [conflict.path],
          destinationPath: conflict.destination,
          strategy: strategy,
        ),
      );

      try {
        await filesBloc.stream
            .firstWhere(
              (s) =>
                  (!s.conflictingPaths.contains(conflict.path) && !s.loading) ||
                  (!s.isMoveMode),
            )
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        AppLogger.i(
          'Warning: waiting for conflict resolution timed out for ${conflict.fileName}: $e',
        );
      }
    }
  }
}

/// Asks about the first of [conflictingPaths] (copy) and resolves it, or all of
/// them with "Apply to all".
Future<void> resolveCopyConflicts({
  required BuildContext context,
  required List<String> conflictingPaths,
  required String destinationPath,
  required FileManagerController controller,
}) async {
  if (conflictingPaths.isEmpty) return;
  final bloc = context.read<FilesBloc>();

  final choice = await showConflictSheet(
    context,
    fileName: p.basename(conflictingPaths.first),
    remaining: conflictingPaths.length,
  );

  final strategy = choice?.strategy ?? ConflictResolutionStrategy.skip;
  final paths =
      choice == null || choice.applyToAll
          ? conflictingPaths
          : [conflictingPaths.first];

  if (strategy == ConflictResolutionStrategy.skip && totalCopiedCount != null) {
    totalCopiedCount = (totalCopiedCount! - paths.length).clamp(0, 1 << 30);
  }

  bloc.add(
    ContinueCopyWithConflictResolution(
      sourcePaths: paths,
      destinationPath: destinationPath,
      strategy: strategy,
      controller: controller,
    ),
  );
}

/// "Copying 3 items · 45%" (or Moving) with CANCEL while a paste runs;
/// shown only after a moment, so quick ones don't flash.
class PasteProgressBar {
  final CopyProgress progress = CopyProgress();
  final ValueNotifier<String> _label;
  late final Timer _showTimer;
  MechanixSnackbarController? _bar;

  PasteProgressBar(BuildContext context, String Function(int percent) label)
    : _label = ValueNotifier(label(0)) {
    progress.fraction.addListener(() {
      _label.value = label((progress.fraction.value * 100).round());
    });
    final cancelLabel = AppLocalizations.of(context)!.cancel.toUpperCase();
    _showTimer = Timer(const Duration(milliseconds: 300), () {
      if (!context.mounted) return;
      _bar = showProgressSnackbar(
        context,
        _label,
        actionLabel: cancelLabel,
        onAction: progress.cancel,
      );
    });
  }

  bool get cancelled => progress.isCancelled;

  /// Hides the bar; call once, when the paste ends.
  void close() {
    _showTimer.cancel();
    _bar?.close();
    progress.dispose();
    _label.dispose();
  }
}

/// How a copy or move sent to the bloc ended.
enum PasteOutcome {
  /// Finished (or cancelled) without asking anything.
  done,

  /// Some names already exist: the conflict listener asks about them and
  /// shows the result.
  conflicts,

  /// The bloc reported an error.
  failed,
}

/// Waits until the operation behind [completer] finishes, hits name conflicts,
/// or fails.
Future<PasteOutcome> waitForPaste(FilesBloc bloc, Completer<void> completer) {
  return Future.any([
    completer.future.then((_) => PasteOutcome.done),
    bloc.stream
        .firstWhere(
          (s) =>
              s.error != null ||
              (!s.loading && s.conflictingPaths.isNotEmpty),
        )
        .then(
          (s) => s.error != null ? PasteOutcome.failed : PasteOutcome.conflicts,
        ),
  ]);
}
