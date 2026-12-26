import 'dart:async';
import 'package:file/file.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/models/file_operation_error.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/file_repository.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_compressor.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_extractor.dart';
import 'package:mechanix_files/features/files_explorer/presentation/extract_sheet.dart';
import 'package:mechanix_files/features/files_explorer/presentation/explorer_app_bar.dart';
import 'package:mechanix_files/features/files_explorer/presentation/breadcrumbs.dart';
import 'package:mechanix_files/features/files_explorer/presentation/commons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/trash_confirmation_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/folder_actions_menu.dart';
import 'package:mechanix_files/features/files_explorer/presentation/folder_picker_sheet.dart';
import 'package:mechanix_files/features/files_explorer/presentation/list_view.dart';
import 'package:mechanix_files/features/trash/presentation/trash.dart';
import 'package:mechanix_files/features/files_explorer/presentation/multiselect_actions_menu.dart';
import 'package:mechanix_files/features/files_explorer/presentation/name_sheet.dart';
import 'package:mechanix_files/features/files_explorer/presentation/paste_handler.dart';
import 'package:mechanix_files/features/files_explorer/presentation/storage_sheets.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/search/presentation/search_page.dart';
import 'package:mechanix_files/features/trash/bloc/trash_bloc.dart';
import 'package:mechanix_files/features/trash/bloc/trash_event.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';
import 'package:mechanix_files/features/trash/data/repositories/trash_repository.dart';
import 'package:mechanix_files/features/trash/presentation/delete_confirmation_sheet.dart';
import 'package:mechanix_files/features/trash/presentation/delete_progress_snackbar.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

enum ExplorerMode {
  browsing, // normal explorer
  selecting, // multi-select mode
  moving, // move-to mode
  copying, // copy-to mode
}

int? totalMovedCount;
int? totalCopiedCount;

class FileExplorerPage extends StatefulWidget {
  final String? startPath;
  final List<FileItem> path;

  const FileExplorerPage({super.key, this.startPath, this.path = const []});

  @override
  State<FileExplorerPage> createState() => FileExplorerPageState();
}

class FileExplorerPageState extends State<FileExplorerPage> {
  final FileManagerController controller = FileManagerController();
  List<FileSystemEntity> files = [];
  String currentPath = '';
  final ValueNotifier<bool> selectionModeNotifier = ValueNotifier(false);

  final ValueNotifier<Set<String>> selectedPathsNotifier = ValueNotifier({});

  final ValueNotifier<bool> hasSelectionNotifier = ValueNotifier(false);

  /// Whether items here can be moved to trash. False on a phone, where the
  /// menus offer Delete permanently instead, as GNOME Files does.
  final ValueNotifier<bool> canTrashNotifier = ValueNotifier(true);
  final ScrollController _scrollController = ScrollController();

  final downloadsDir = AppPaths.downloadsDir;
  final documentsDir = AppPaths.documentsDir;
  final homeDir = AppPaths.homeDir;
  final recentDir = AppPaths.recentDir;
  bool isHomePageDir = false;
  bool _copyConflictDialogOpen = false;

  final ValueNotifier<ExplorerMode> modeNotifier = ValueNotifier(
    ExplorerMode.browsing,
  );
  final _focusNode = FocusNode();

  final Map<String, double> _scrollPositions = {};
  bool _shouldRestoreScroll = false;

  @override
  void initState() {
    super.initState();

    _scrollController.addListener(_onScroll);

    controller.getPathNotifier.addListener(_onPathChanged);
    controller.paginatedEntities.addListener(_onEntitiesChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) => _initializeExplorer());

    _openKeyboardAfterLoad();
  }

  void _onPathChanged() {
    final oldPath = currentPath;
    final newPath = controller.getPathNotifier.value;

    if (oldPath.isNotEmpty && _scrollController.hasClients) {
      _scrollPositions[oldPath] = _scrollController.offset;
    }

    _scrollPositions.removeWhere(
      (savedPath, _) => p.isWithin(newPath, savedPath),
    );

    setState(() {
      currentPath = newPath;
      _shouldRestoreScroll = true;
    });
    _updateCanTrash(newPath);
  }

  Future<void> _updateCanTrash(String path) async {
    if (path.isEmpty) return;
    final canTrash = await context.read<TrashRepository>().canTrashIn(path);
    // Another folder may have opened meanwhile.
    if (mounted && currentPath == path) canTrashNotifier.value = canTrash;
  }

  void _onEntitiesChanged() {
    if (_shouldRestoreScroll) {
      _shouldRestoreScroll = false;
      final targetOffset = _scrollPositions[currentPath] ?? 0.0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(targetOffset);
        }
      });
    }
  }

  Future<void> _initializeExplorer() async {
    if (!mounted) return;

    final filesState = context.read<FilesBloc>().state;
    controller.syncSettings(
      showHidden: filesState.showHiddenFiles,
      sortBy: filesState.currentSortBy,
      ascending: filesState.isAscending,
    );

    // 1. Always start from home first
    await controller.openDirectory(AppFileSystem.instance.directory(homeDir));
    if (!mounted) return;

    final initialPath = widget.startPath;
    if (initialPath == null) return;

    final type = AppFileSystem.instance.typeSync(initialPath);

    if (type == FileSystemEntityType.file) {
      final file = AppFileSystem.instance.file(initialPath);

      // 2. Open parent directory
      await controller.openDirectory(file.parent);
      if (!mounted) return;

      // 3. Open the file in Files' own preview: Files was chosen to open it,
      // so it isn't handed on to the type's default app.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        handleFileTap(
          context,
          file,
          initialPath,
          false,
          this,
          controller,
          tryDefaultApp: false,
        );
      });
    } else {
      await controller.openDirectory(
        AppFileSystem.instance.directory(initialPath),
      );
    }
  }

  void _openKeyboardAfterLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      await Future.delayed(const Duration(milliseconds: 300));
      _focusNode.requestFocus();
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasPixels || !position.hasContentDimensions) return;

    final maxScroll = position.maxScrollExtent;
    final currentScroll = position.pixels;

    // Trigger near bottom
    if (currentScroll >= 0.8 * maxScroll) {
      controller.loadNextChunk();
    }
  }

  @override
  void dispose() {
    controller.getPathNotifier.removeListener(_onPathChanged);
    controller.paginatedEntities.removeListener(_onEntitiesChanged);

    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    canTrashNotifier.dispose();

    super.dispose();
  }

  Future<void> handleBack() async {
    // 1. Exit selection mode first
    if (selectionModeNotifier.value) {
      clearSelection();
      return;
    }

    // 2. Normal navigation logic
    if (controller.getCurrentPath.isEmpty) return;

    final current = AppFileSystem.instance.directory(controller.getCurrentPath);
    final parent = current.parent;

    if (parent.path == current.path || await controller.isRootDirectory()) {
      homeNavigation();
      return;
    }

    await controller.goToParentDirectory();
  }

  void homeNavigation() {
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isAtRoot = currentPath == '/' || currentPath.isEmpty;

    final isDocumentsDir = currentPath == documentsDir;
    final isDownloadsDir = currentPath == downloadsDir;
    final isHomeDir = currentPath == homeDir;
    final isRecentDir = currentPath == recentDir;
    // Back from the folder this page opened on returns to Locations.
    final isStartDir = currentPath == widget.startPath;
    isHomePageDir =
        isHomeDir ||
        isDownloadsDir ||
        isDocumentsDir ||
        isAtRoot ||
        isRecentDir ||
        isStartDir;

    return MultiBlocListener(
      listeners: [
        // Global error message handler: the one place errors are shown.
        BlocListener<FilesBloc, FilesState>(
          listenWhen:
              (previous, current) =>
                  previous.error != current.error && current.error != null,
          listener: (context, state) {
            final l10n = AppLocalizations.of(context)!;
            final error = state.error ?? '';
            final failure = state.operationError;
            if (failure != null && _showOperationError(l10n, failure)) return;
            showAppSnackbar(
              context,
              error.startsWith('Failed to copy')
                  ? l10n.copyFailed
                  : error.startsWith('Failed to move')
                  ? l10n.moveFailed
                  : l10n.errorMessage(error),
            );
          },
        ),

        // Move: Show conflict resolution dialog
        BlocListener<FilesBloc, FilesState>(
          listenWhen:
              (prev, curr) => prev.conflictingPaths != curr.conflictingPaths,
          listener: (context, state) async {
            if (!mounted) return;

            if (!_copyConflictDialogOpen &&
                !state.loading &&
                state.conflictingPaths.isNotEmpty &&
                state.isMoveMode) {
              final conflicts =
                  state.conflictingPaths.map((path) {
                    return FileConflict(
                      path: path,
                      fileName: p.basename(path),
                      destination: state.conflictDestinationPath,
                    );
                  }).toList();

              totalMovedCount ??= state.movedPaths.length;
              _copyConflictDialogOpen = true;

              await PasteHandler.handleConflictsSequentially(
                context,
                conflicts,
              );

              if (!mounted) return;

              if (totalMovedCount != null && totalMovedCount! > 0) {
                showMovedSnackbar(
                  totalMovedCount!,
                  state.conflictDestinationPath,
                );
              } else {
                showAppSnackbar(
                  context,
                  AppLocalizations.of(context)!.noItemsMoved,
                );
              }

              context.read<FilesBloc>().add(CancelMoveMode());
              totalMovedCount = null;

              reload();

              _copyConflictDialogOpen = false;
            }
          },
        ),

        //Copy: Show conflict resolution dialog
        BlocListener<FilesBloc, FilesState>(
          listenWhen:
              (prev, curr) =>
                  prev.conflictingPaths != curr.conflictingPaths ||
                  prev.isCopyMode != curr.isCopyMode,
          listener: (context, state) {
            if (!state.loading &&
                state.conflictingPaths.isNotEmpty &&
                state.isCopyMode) {
              totalCopiedCount ??= state.copiedPaths.length;

              resolveCopyConflicts(
                context: context,
                conflictingPaths: state.conflictingPaths,
                destinationPath: state.conflictDestinationPath,
                controller: controller,
              );
            } else if (!state.loading &&
                state.conflictingPaths.isEmpty &&
                !state.isCopyMode &&
                totalCopiedCount != null) {
              if (totalCopiedCount! > 0) {
                showAppSnackbar(
                  context,
                  AppLocalizations.of(context)!.itemsCopied(totalCopiedCount!),
                );
              } else {
                showAppSnackbar(
                  context,
                  AppLocalizations.of(context)!.noItemsCopied,
                );
              }

              context.read<FilesBloc>().add(CancelCopyMode());
              totalCopiedCount = null;
              modeNotifier.value = ExplorerMode.browsing;
              reload();
            }
          },
        ),

        // Controller settings sync
        BlocListener<FilesBloc, FilesState>(
          listenWhen:
              (prev, curr) =>
                  prev.showHiddenFiles != curr.showHiddenFiles ||
                  prev.currentSortBy != curr.currentSortBy ||
                  prev.isAscending != curr.isAscending,
          listener: (context, state) {
            controller.syncSettings(
              showHidden: state.showHiddenFiles,
              sortBy: state.currentSortBy,
              ascending: state.isAscending,
            );
          },
        ),
      ],
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
        appBar: MechanixAppBar.small(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.transparent,
          leading: ExplorerAppBarLeading(state: this),
          actions: [
            // Copied and cut items are pasted from the folder menu, so the
            // app bar has no paste-destination mode.
            ExplorerAppBarActions(state: this),
          ],
          title: ValueListenableBuilder<Set<String>>(
            valueListenable: selectedPathsNotifier,
            builder: (context, selectedPaths, _) {
              return ValueListenableBuilder<bool>(
                valueListenable: selectionModeNotifier,
                builder: (context, isSelectionMode, _) {
                  return ExplorerBreadcrumbs(
                    currentPath: currentPath,
                    selectionCount: selectedPaths.length,
                    isSelectionMode: isSelectionMode,
                  );
                },
              );
            },
          ),
        ),

        body: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: ExplorerListSection(
                    controller: controller,
                    scrollController: _scrollController,
                    selectionModeNotifier: selectionModeNotifier,
                    selectedPathsNotifier: selectedPathsNotifier,
                    onToggleSelection: toggleSelection,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Opens search for the current folder (not its subfolders). A folder
  /// picked there is opened here.
  Future<void> onSearchPressed() async {
    final route = MaterialPageRoute<Directory>(
      builder:
          (_) => SearchPage(
            rootPath: controller.getCurrentPath,
            controller: controller,
            explorerState: this,
          ),
    );
    _searchRoute = route;
    final folder = await Navigator.of(context).push(route);
    if (_searchRoute == route) _searchRoute = null;
    if (!mounted || folder == null) return;
    await controller.openDirectory(folder);
  }

  /// The open search page, if any, so "VIEW" can close it.
  Route<Directory>? _searchRoute;

  /// Closes search when an action from its results leads elsewhere.
  void _closeSearch() {
    final route = _searchRoute;
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
    _searchRoute = null;
  }

  /// Shows the details sheet of [path].
  void showInfo(String path) {
    showFileDetailsSheet(context, path);
  }

  void showMultiselectActions() {
    showMultiselectActionsSheet(context, controller: controller, state: this);
  }

  bool isSelected(String path) => selectedPathsNotifier.value.contains(path);

  void setHasSelection(bool value) {
    if (hasSelectionNotifier.value != value) {
      hasSelectionNotifier.value = value;
    }
  }

  void toggleSelection(String path) {
    final current = Set<String>.from(selectedPathsNotifier.value);

    if (current.contains(path)) {
      current.remove(path);
    } else {
      current.add(path);
    }

    selectedPathsNotifier.value = current;

    final hasSelection = current.isNotEmpty;

    selectionModeNotifier.value = hasSelection;
    setHasSelection(hasSelection);

    // sync mode with selection state
    modeNotifier.value =
        hasSelection ? ExplorerMode.selecting : ExplorerMode.browsing;
  }

  void clearSelection() {
    selectedPathsNotifier.value = {};
    selectionModeNotifier.value = false;
    hasSelectionNotifier.value = false;
  }

  void enableSelect() {
    selectionModeNotifier.value = true;
    selectedPathsNotifier.value = {};
    modeNotifier.value = ExplorerMode.selecting;
  }

  void openMenu() {
    if (selectionModeNotifier.value) {
      showMultiselectActions();
    } else {
      showFolderActionsSheet(context, controller: controller, state: this);
    }
  }

  void handleSelectAll() {
    // final files = controller.paginatedEntities.value;
    final files = controller.filteredEntities;
    final allPaths = {for (final file in files) file.path};
    selectedPathsNotifier.value = allPaths;

    final hasSelection = allPaths.isNotEmpty;
    selectionModeNotifier.value = hasSelection;

    setHasSelection(hasSelection);
  }

  /// The sheet for a copy or move that hit no space or no permission;
  /// false for other errors.
  bool _showOperationError(
    AppLocalizations l10n,
    FileOperationError failure,
  ) {
    final copying = failure.operation == FileOperation.copy;
    switch (failure.kind) {
      case FileErrorKind.noSpace:
        showNotEnoughSpaceSheet(
          context,
          destination: failure.destination,
          needed: failure.needed,
          space: failure.space,
          onTrashClosed: controller.reload,
        );
        return true;
      case FileErrorKind.noPermission:
        final name = p.basename(failure.path ?? '');
        showNotAllowedSheet(
          context,
          title: switch (failure.failedEnd) {
            TransferEnd.destination =>
              copying ? l10n.cantCopyHere : l10n.cantMoveHere,
            TransferEnd.source =>
              copying ? l10n.cantOpenNamed(name) : l10n.cantMoveNamed(name),
          },
        );
        return true;
      case FileErrorKind.other:
        return false;
    }
  }

  /// Copies [items] (default: the selected items) to the clipboard.
  void handleCopy([List<String>? items]) {
    final paths = items ?? selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    context.read<FilesBloc>().add(StartCopyMode(paths));
    clearSelection();
    modeNotifier.value = ExplorerMode.browsing;
    showAppSnackbar(
      context,
      AppLocalizations.of(context)!.readyToPaste(paths.length),
    );
  }

  /// Cuts [items] (default: the selected items): like Copy, they are
  /// pasted from the folder menu (⋮ → Paste), but moved instead of copied.
  void handleCut([List<String>? items]) {
    final paths = items ?? selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    context.read<FilesBloc>().add(StartMoveMode(paths));
    clearSelection();
    modeNotifier.value = ExplorerMode.browsing;
    showAppSnackbar(
      context,
      AppLocalizations.of(context)!.readyToPaste(paths.length),
    );
  }

  /// Moves the selected items into a new folder, named in the New folder sheet.
  Future<void> handleNewFolderWithSelection() async {
    final paths = selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    final bloc = context.read<FilesBloc>();
    modeNotifier.value = ExplorerMode.moving;
    bloc.add(StartMoveMode(paths));
    await bloc.stream
        .firstWhere((s) => s.isMoveMode)
        .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
    clearSelection();
    if (!mounted) return;

    await handleCreateFolderWithItems();

    // Dismissed: leave move mode again.
    if (mounted && bloc.state.isMoveMode) {
      bloc.add(CancelMoveMode());
      modeNotifier.value = ExplorerMode.browsing;
    }
  }

  /// Asks where to move [items] (default: the selected items) in the "Move to"
  /// sheet, then moves them there.
  Future<void> handleMoveWithPicker([List<String>? items]) async {
    final paths = items ?? selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<FilesBloc>();

    final destination = await showFolderPickerSheet(
      context,
      title: l10n.moveTo,
      items: paths,
      showHiddenFiles: controller.showHiddenFiles,
    );
    if (destination == null || !mounted) return;

    clearSelection();
    modeNotifier.value = ExplorerMode.browsing;

    totalMovedCount = paths.length;
    final completer = Completer<void>();
    final bar = PasteProgressBar(
      context,
      (percent) => l10n.movingItems(paths.length, percent),
    );
    bloc.add(
      Move(
        sourcePaths: paths,
        destinationPath: destination,
        completer: completer,
        progress: bar.progress,
      ),
    );

    // With conflicts the listener takes over and shows the result.
    final outcome = await waitForPaste(bloc, completer);
    final cancelled = bar.cancelled;
    bar.close();
    if (!mounted || outcome == PasteOutcome.conflicts) return;
    if (outcome == PasteOutcome.failed) {
      // The error listener shows "Couldn't move the items".
      totalMovedCount = null;
      await controller.reload();
      return;
    }

    totalMovedCount = null;
    await controller.reload();
    if (!mounted) return;
    if (cancelled) {
      showAppSnackbar(context, l10n.moveCancelled);
    } else {
      showMovedSnackbar(paths.length, destination);
    }
  }

  /// "3 items moved to Documents", with VIEW opening [destination].
  void showMovedSnackbar(int count, String destination) {
    final l10n = AppLocalizations.of(context)!;
    showAppSnackbar(
      context,
      l10n.itemsMovedTo(count, p.basename(destination)),
      actionLabel: l10n.view.toUpperCase(),
      onAction: () {
        // From search, VIEW leaves it for the destination folder.
        _closeSearch();
        controller.openDirectory(AppFileSystem.instance.directory(destination));
      },
    );
  }

  void handleSingleItemMove(String moveFilepath) {
    modeNotifier.value = ExplorerMode.moving;
    context.read<FilesBloc>().add(StartMoveMode([moveFilepath]));
  }

  void reload() {
    controller.reload();
  }

  Future<void> handlePaste() async {
    await PasteHandler.handlePaste(
      context: context,
      state: context.read<FilesBloc>().state,
      controller: controller,
      reload: reload,
    );
  }

  Future<void> handleCreateFolderWithItems([String moveFilepath = '']) async {
    final filesState = context.read<FilesBloc>().state;

    final hasSinglePath = moveFilepath.isNotEmpty;
    final hasMoveItems = filesState.movedPaths.isNotEmpty;

    if (!hasSinglePath && !hasMoveItems) {
      return;
    }

    // Ask for a name and create the folder
    final folderPath = await showNewFolderSheet();
    if (folderPath == null || !mounted) return;

    final previousPath = controller.getCurrentPath;

    // Open newly created folder
    await controller.openDirectory(
      AppFileSystem.instance.directory(folderPath),
    );

    if (!mounted) return;

    // Paste inside it
    await PasteHandler.handlePaste(
      context: context,
      state: filesState,
      controller: controller,
      reload: reload,
      moveFilepath: moveFilepath,
      // "3 items moved to <new folder>" with VIEW, as in Move to.
      onMoved: (count) => showMovedSnackbar(count, folderPath),
    );

    // Restore previous location
    await controller.openDirectory(
      AppFileSystem.instance.directory(previousPath),
    );

    reload();

    if (!mounted) return;

    final bloc = context.read<FilesBloc>();

    if (filesState.isMoveMode) {
      bloc.add(CancelMoveMode());
    }

    modeNotifier.value = ExplorerMode.browsing;
  }

  /// Asks for a name and creates the folder in the current folder.
  Future<String?> showNewFolderSheet() async {
    final dir = controller.getCurrentPath;
    final suggested = await generateUniqueFolderName(context, dir);
    if (!mounted) return null;

    final l10n = AppLocalizations.of(context)!;
    final repository = context.read<FileRepository>();

    final name = await showNameSheet(
      context,
      title: l10n.newFolder,
      initialName: suggested,
      showBack: true,
      showClear: true,
      fieldKey: const ValueKey('new_folder_field'),
      validate: (name) => _invalidNameError(l10n, name),
      onSave: (name) async {
        final error = await _nameError(l10n, dir, name);
        if (error != null) return error;
        try {
          await repository.createFolder(dir, name);
          return null;
        } catch (_) {
          return l10n.createFolderFailed;
        }
      },
    );
    if (name == null) return null;

    await controller.reload();
    return p.join(dir, name);
  }

  /// Asks for a new name for [initialName] in the current folder and renames
  /// it.
  Future<String?> showRenameSheet({required String initialName}) async {
    final dir = controller.getCurrentPath;
    final oldPath = p.join(dir, initialName);
    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<FilesBloc>();
    final isDir = AppFileSystem.instance.isDirectorySync(oldPath);

    // Highlights the item while it is being renamed.
    controller.markNewFolder(oldPath);

    final newName = await showNameSheet(
      context,
      title: l10n.rename,
      initialName: initialName,
      showBack: true,
      showClear: true,
      selectBaseName: !isDir,
      fieldKey: const ValueKey('rename_field'),
      validate: (name) => _invalidNameError(l10n, name),
      onChanged: (value) => controller.setLiveRename(oldPath, value),
      onSave: (name) async {
        if (name == initialName) return null;
        return _nameError(l10n, dir, name);
      },
    );

    controller.clearLiveRename();
    controller.clearNewFolder();

    if (newName == null || newName == initialName) return newName;

    bloc.add(
      Rename(oldPath: oldPath, newName: newName, controller: controller),
    );

    if (mounted) {
      showAppSnackbar(
        context,
        l10n.renamed,
        actionLabel: l10n.undo.toUpperCase(),
        onAction:
            () => _undoRename(bloc, l10n, p.join(dir, newName), initialName),
      );
    }
    return newName;
  }

  /// Renames [path] back to [originalName], unless that name was taken
  /// in the meantime.
  Future<void> _undoRename(
    FilesBloc bloc,
    AppLocalizations l10n,
    String path,
    String originalName,
  ) async {
    final error = await _nameError(l10n, p.dirname(path), originalName);
    if (error != null) {
      if (mounted) showAppSnackbar(context, error);
      return;
    }
    bloc.add(
      Rename(oldPath: path, newName: originalName, controller: controller),
    );
  }

  /// Why [name] can't be used in [dir], or null if it can.
  Future<String?> _nameError(AppLocalizations l10n, String dir, String name) =>
      nameErrorIn(l10n, dir, name);

  /// Why [name] isn't a valid file name, or null if it is.
  String? _invalidNameError(AppLocalizations l10n, String name) =>
      invalidNameError(l10n, name);

  void toggleHiddenFiles() {
    controller.toggleShowHiddenFiles();

    context.read<FilesBloc>().add(ToggleHiddenFiles());
  }

  /// One zip job (extract or compress) at a time.
  bool _extracting = false;
  bool _compressing = false;

  /// Why a new zip job can't start now, or null if it can.
  String? _zipJobBusyMessage(AppLocalizations l10n) {
    if (_extracting) return l10n.extractInProgress;
    if (_compressing) return l10n.compressInProgress;
    return null;
  }

  /// Shows the extract sheet for a tapped zip.
  Future<void> handleZipTap(String zipPath) async {
    final busy = _zipJobBusyMessage(AppLocalizations.of(context)!);
    if (busy != null) {
      showAppSnackbar(context, busy);
      return;
    }
    final choice = await showExtractSheet(context, zipPath: zipPath);
    if (!mounted || choice == null) return;
    switch (choice) {
      case ExtractChoice.here:
        await handleExtractHere(zipPath);
      case ExtractChoice.to:
        await handleExtractTo(zipPath);
    }
  }

  /// Extracts next to the zip and opens the folder, with UNDO.
  Future<void> handleExtractHere(String zipPath) async {
    final l10n = AppLocalizations.of(context)!;
    final startPath = controller.getCurrentPath;
    final fromSearch = _searchRoute?.isActive ?? false;

    // Size for the space check; busy meanwhile, so a tap can't start another.
    // A bad zip fails in the extraction.
    ZipSummary? summary;
    _extracting = true;
    try {
      try {
        summary = await ZipExtractor.inspect(zipPath);
      } catch (_) {
        summary = null;
      }
      if (!mounted) return;
      if (!await _canExtractTo(summary, p.dirname(zipPath))) return;
    } finally {
      _extracting = false;
    }

    final folder = await _runExtraction(
      zipPath,
      p.dirname(zipPath),
      (progress) => ZipExtractor.extractHere(
        zipPath,
        progress: progress,
        summary: summary,
      ),
    );
    if (folder == null || !mounted) return;

    final count = await _visibleEntryCount(folder);
    if (!mounted) return;

    // Don't navigate if the user moved on meanwhile.
    final stillThere =
        controller.getCurrentPath == startPath &&
        fromSearch == (_searchRoute?.isActive ?? false);
    if (stillThere) {
      _closeSearch();
      await controller.openDirectory(AppFileSystem.instance.directory(folder));
    } else {
      await controller.reload();
    }
    if (!mounted) return;

    showAppSnackbar(
      context,
      l10n.itemsExtracted(count),
      actionLabel: l10n.undo.toUpperCase(),
      onAction: () => _undoExtractHere(folder),
    );
  }

  /// Deletes the extracted folder; goes up if it is open.
  Future<void> _undoExtractHere(String folder) async {
    try {
      await AppFileSystem.instance.directory(folder).delete(recursive: true);
    } catch (e) {
      AppLogger.e('Failed to undo extract of $folder: $e');
    }
    if (!mounted) return;

    final current = controller.getCurrentPath;
    if (current == folder || p.isWithin(folder, current)) {
      await controller.openDirectory(
        AppFileSystem.instance.directory(p.dirname(folder)),
      );
    } else {
      await controller.reload();
    }
  }

  /// Extracts into a folder picked in the Extract to sheet.
  Future<void> handleExtractTo(String zipPath) async {
    final l10n = AppLocalizations.of(context)!;

    // Check the zip first, so a bad one fails before picking a folder.
    // Busy meanwhile, so another tap can't open a second sheet.
    final ZipSummary summary;
    _extracting = true;
    try {
      summary = await ZipExtractor.inspect(zipPath);
      if (summary.itemCount == 0) throw const ZipEmpty();
    } catch (e) {
      if (mounted) {
        showAppSnackbar(context, _extractErrorMessage(l10n, zipPath, e));
      }
      return;
    } finally {
      _extracting = false;
    }
    if (!mounted) return;

    final destination = await showFolderPickerSheet(
      context,
      title: l10n.extractTo,
      items: [zipPath],
      showHiddenFiles: controller.showHiddenFiles,
      allowItemsFolder: true,
      summary: FolderPickerSummary(
        icon: FileIcons.archiveFile,
        title: p.basename(zipPath),
        subtitle: _zipSubtitle(l10n, zipPath, summary),
      ),
    );
    if (destination == null || !mounted) return;
    _extracting = true;
    try {
      if (!await _canExtractTo(summary, destination)) return;
    } finally {
      _extracting = false;
    }

    final created = await _runExtraction(
      zipPath,
      destination,
      (progress) => ZipExtractor.extractTo(
        zipPath,
        destination,
        progress: progress,
        summary: summary,
      ),
    );
    if (created == null || !mounted) return;

    await controller.reload();
    if (!mounted) return;

    showAppSnackbar(
      context,
      l10n.extractedTo(_folderLabel(l10n, destination)),
      actionLabel: l10n.view.toUpperCase(),
      onAction: () {
        // From search, VIEW leaves it for the destination folder.
        _closeSearch();
        controller.openDirectory(AppFileSystem.instance.directory(destination));
      },
    );
  }

  /// Runs [extract] with a progress snackbar; null if cancelled or failed.
  Future<T?> _runExtraction<T>(
    String zipPath,
    String destination,
    Future<T> Function(CopyProgress progress) extract,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final name = p.basename(zipPath);
    return _runZipJob(
      extract,
      name: name,
      destination: destination,
      // An unreadable zip is the source's problem, not the folder's.
      notAllowedTitle:
          (error) =>
              _failedOnZip(error, destination)
                  ? l10n.cantOpenNamed(name)
                  : l10n.cantExtractHere,
      label: (slot, percent) => l10n.extractingNamed(slot, percent),
      errorMessage: (e) => _extractErrorMessage(l10n, zipPath, e),
      setBusy: (busy) => _extracting = busy,
    );
  }

  /// False, after its sheet, if [destination] isn't writable or the
  /// unpacked zip ([summary], if read) doesn't fit, as copy checks.
  Future<bool> _canExtractTo(ZipSummary? summary, String destination) async {
    if (!canWritePath(destination)) {
      final l10n = AppLocalizations.of(context)!;
      await showNotAllowedSheet(context, title: l10n.cantExtractHere);
      return false;
    }
    if (summary == null) return true;
    final space = await storageSpaceOf(destination);
    if (space == null || summary.uncompressedSize <= space.free) return true;
    if (mounted) {
      await showNotEnoughSpaceSheet(
        context,
        destination: destination,
        needed: summary.uncompressedSize,
        space: space,
        onTrashClosed: controller.reload,
      );
    }
    return false;
  }

  /// Runs [job] with a progress snackbar and CANCEL; null if cancelled or
  /// failed. No space or no permission shows its sheet, else [errorMessage].
  Future<T?> _runZipJob<T>(
    Future<T> Function(CopyProgress progress) job, {
    required String name,
    required String destination,
    required String Function(Object error) notAllowedTitle,
    required String Function(String nameSlot, int percent) label,
    required String Function(Object error) errorMessage,
    required void Function(bool busy) setBusy,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    setBusy(true);

    final progress = CopyProgress();
    // The label with a slot where the name goes; see showProgressSnackbar.
    final labelText = ValueNotifier(label(progressNameSlot, 0));
    void updateLabel() {
      labelText.value = label(
        progressNameSlot,
        (progress.fraction.value * 100).round(),
      );
    }

    progress.fraction.addListener(updateLabel);

    // Skip the snackbar for quick jobs.
    MechanixSnackbarController? bar;
    final showTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      bar = showProgressSnackbar(
        context,
        labelText,
        name: name,
        actionLabel: l10n.cancel.toUpperCase(),
        onAction: progress.cancel,
      );
    });

    Object? error;
    T? result;
    try {
      result = await job(progress);
    } catch (e) {
      error = e;
    } finally {
      setBusy(false);
      showTimer.cancel();
      bar?.close();
      progress.fraction.removeListener(updateLabel);
      progress.dispose();
      labelText.dispose();
    }

    if (error != null) {
      if (!mounted) return null;
      final kind =
          error is CompressNoSpace
              ? FileErrorKind.noSpace
              : FileErrorKind.of(error);
      switch (kind) {
        case FileErrorKind.noSpace:
          // Reloaded below, also after OPEN TRASH.
          await showNotEnoughSpaceSheet(context, destination: destination);
        case FileErrorKind.noPermission:
          await showNotAllowedSheet(context, title: notAllowedTitle(error));
        case FileErrorKind.other:
          showAppSnackbar(context, errorMessage(error));
      }
      if (mounted) await controller.reload();
      return null;
    }
    return result;
  }

  /// Whether [error] is about the zip, not the [destination] folder.
  static bool _failedOnZip(Object error, String destination) {
    final path = error is ExtractFailed ? error.path : null;
    return path != null &&
        path != destination &&
        !p.isWithin(destination, path);
  }

  /// Snackbar text for an extraction error.
  static String _extractErrorMessage(
    AppLocalizations l10n,
    String zipPath,
    Object error,
  ) {
    final name = p.basename(zipPath);
    if (error is ExtractCancelled) return l10n.extractCancelled;
    if (error is ZipPasswordProtected) return l10n.zipPasswordProtected(name);
    if (error is ZipEmpty) return l10n.zipEmpty(name);
    AppLogger.e('Failed to extract $zipPath: $error');
    return l10n.extractFailed(name);
  }

  /// Packs [items] (default: the selected items) into a zip named in the
  /// name sheet. The zip goes next to the items; items from different
  /// folders (search results) ask for a folder first.
  Future<void> handleCompress([List<String>? items]) async {
    final paths = items ?? selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;

    final l10n = AppLocalizations.of(context)!;
    final busy = _zipJobBusyMessage(l10n);
    if (busy != null) {
      showAppSnackbar(context, busy);
      return;
    }

    final String folder;
    final common = ZipCompressor.commonParent(paths);
    if (common != null) {
      folder = common;
    } else {
      final picked = await showFolderPickerSheet(
        context,
        title: l10n.compressTo,
        items: paths,
        showHiddenFiles: controller.showHiddenFiles,
        allowItemsFolder: true,
      );
      if (picked == null || !mounted) return;
      folder = picked;
    }

    // Checked before asking for a name, as copy and move check first.
    if (!canWritePath(folder)) {
      await showNotAllowedSheet(context, title: l10n.cantCompressHere);
      return;
    }

    final suggested = ZipCompressor.suggestedName(
      paths,
      folder,
      multipleName: l10n.archiveDefaultName,
    );
    final name = await showNameSheet(
      context,
      title:
          paths.length == 1 ? l10n.compress : l10n.compressItems(paths.length),
      initialName: suggested,
      showBack: true,
      showClear: true,
      selectBaseName: true,
      fieldKey: const ValueKey('compress_name_field'),
      validate: (name) => _invalidNameError(l10n, name),
      onSave:
          (name) =>
              _nameError(l10n, folder, ZipCompressor.withZipExtension(name)),
    );
    if (name == null || !mounted) return;

    clearSelection();
    modeNotifier.value = ExplorerMode.browsing;

    final zipName = ZipCompressor.withZipExtension(name);
    final startPath = controller.getCurrentPath;
    final fromSearch = _searchRoute?.isActive ?? false;

    final zipPath = await _runZipJob(
      (progress) => ZipCompressor.compress(
        paths,
        p.join(folder, zipName),
        progress: progress,
      ),
      name: zipName,
      destination: folder,
      notAllowedTitle: (_) => l10n.cantCompressHere,
      label: (slot, percent) => l10n.compressingNamed(slot, percent),
      errorMessage: (e) => _compressErrorMessage(l10n, zipName, e),
      setBusy: (busy) => _compressing = busy,
    );
    if (zipPath == null || !mounted) return;

    await controller.reload();
    if (!mounted) return;

    // Still looking at the zip's folder: offer UNDO; otherwise VIEW.
    final zipVisible =
        p.equals(controller.getCurrentPath, folder) &&
        controller.getCurrentPath == startPath &&
        !fromSearch;
    if (zipVisible) {
      showAppSnackbar(
        context,
        l10n.compressedTo(p.basename(zipPath)),
        actionLabel: l10n.undo.toUpperCase(),
        onAction: () => _undoCompress(zipPath),
      );
    } else {
      showAppSnackbar(
        context,
        l10n.compressedTo(p.basename(zipPath)),
        actionLabel: l10n.view.toUpperCase(),
        onAction: () {
          // From search, VIEW leaves it for the zip's folder.
          _closeSearch();
          controller.openDirectory(AppFileSystem.instance.directory(folder));
        },
      );
    }
  }

  /// Deletes a zip made by Compress.
  Future<void> _undoCompress(String zipPath) async {
    try {
      await AppFileSystem.instance.file(zipPath).delete();
    } catch (e) {
      AppLogger.e('Failed to undo compress to $zipPath: $e');
    }
    if (mounted) await controller.reload();
  }

  /// Snackbar text for a compression error.
  static String _compressErrorMessage(
    AppLocalizations l10n,
    String zipName,
    Object error,
  ) {
    if (error is CompressCancelled) return l10n.compressCancelled;
    if (error is CompressUnreadable) {
      return l10n.compressUnreadable(p.basename(error.path));
    }
    AppLogger.e('Failed to compress to $zipName: $error');
    return l10n.compressFailed(zipName);
  }

  /// "5 items · 6 KB".
  static Future<String> _zipSubtitle(
    AppLocalizations l10n,
    String zipPath,
    ZipSummary summary,
  ) async {
    var size = 0;
    try {
      size = await AppFileSystem.instance.file(zipPath).length();
    } catch (_) {
      // Show 0 B.
    }
    return l10n.itemCountWithSize(summary.itemCount, formatBytesDecimal(size));
  }

  /// Item count in [folder], respecting hidden files.
  Future<int> _visibleEntryCount(String folder) async {
    final showHidden = controller.showHiddenFiles;
    try {
      return await AppFileSystem.instance
          .directory(folder)
          .list(followLinks: false)
          .where((e) => showHidden || !p.basename(e.path).startsWith('.'))
          .length;
    } catch (_) {
      return 0;
    }
  }

  /// Display name for [path], e.g. "Documents".
  static String _folderLabel(AppLocalizations l10n, String path) {
    final normalized = p.normalize(path);
    if (normalized == '/') return l10n.root;
    final known = {
      AppPaths.homeDir: l10n.home,
      AppPaths.documentsDir: l10n.documents,
      AppPaths.downloadsDir: l10n.downloads,
      AppPaths.picturesDir: l10n.pictures,
      AppPaths.musicDir: l10n.music,
      AppPaths.videosDir: l10n.videos,
    };
    for (final MapEntry(key: dir, value: label) in known.entries) {
      if (p.normalize(dir) == normalized) return label;
    }
    return p.basename(normalized);
  }

  /// Moves the selected items to trash, or, where there's no trash (a
  /// phone), deletes them permanently, as GNOME Files does.
  Future<void> handleMoveToTrash() async {
    final paths = selectedPathsNotifier.value.toList();
    if (paths.isEmpty) return;
    // Checked now: the folder check may not have finished yet.
    final canTrash = await context.read<TrashRepository>().canTrashIn(
      p.dirname(paths.first),
    );
    if (!mounted) return;
    canTrashNotifier.value = canTrash;
    if (!canTrash) return handleDeletePermanently(paths);

    final confirmed = await showMoveToTrashConfirmationSheet(
      context: context,
      paths: paths,
    );
    if (confirmed != true || !mounted) return;

    clearSelection();
    final result = await _moveToTrash(paths);
    await controller.reload();
    if (!mounted) return;
    if (result == null) {
      final l10n = AppLocalizations.of(context)!;
      showAppSnackbar(context, l10n.itemsNotMovedToTrash(paths.length));
      return;
    }
    if (await _offerDeleteWhereNoTrash(result)) return;
    if (mounted) _reportTrashed(result);
  }

  /// Moves [paths] to trash; null if that failed as a whole.
  Future<TrashResult?> _moveToTrash(List<String> paths) async {
    final completer = Completer<TrashResult>();
    context.read<TrashBloc>().add(MoveToTrash(paths, completer: completer));
    try {
      return await completer.future;
    } catch (_) {
      return null; // Logged by the bloc.
    }
  }

  /// Offers to delete items whose filesystem has no trash, as GNOME does;
  /// protected items (home, a trash) just fail. True if they were deleted,
  /// which reports the result itself.
  Future<bool> _offerDeleteWhereNoTrash(TrashResult result) async {
    final noTrash = [
      for (final MapEntry(key: path, value: reason) in result.failed.entries)
        if (reason == TrashFailure.noTrash) path,
    ];
    if (noTrash.isEmpty) return false;

    final l10n = AppLocalizations.of(context)!;
    final delete = await showDeletePermanentlyConfirmationSheet(
      context,
      title:
          noTrash.length == 1
              ? l10n.cantTrashNamedItem(p.basename(noTrash.single))
              : l10n.cantTrashCountItems(noTrash.length),
      message: l10n.cannotBeUndone,
      confirmLabel: l10n.delete,
    );
    if (delete != true || !mounted) return false;

    final otherFailures = result.failed.length - noTrash.length;
    if (otherFailures > 0) {
      showAppSnackbar(context, l10n.itemsNotMovedToTrash(otherFailures));
    }
    await _deletePaths(noTrash, quiet: otherFailures > 0);
    return true;
  }

  /// "Moved to trash" with OPEN TRASH, as in the design, or the number of
  /// items that couldn't be moved.
  void _reportTrashed(TrashResult result) {
    final l10n = AppLocalizations.of(context)!;
    final notMoved = result.failed.length;
    if (notMoved > 0) {
      showAppSnackbar(context, l10n.itemsNotMovedToTrash(notMoved));
    } else if (result.trashed.isNotEmpty) {
      showAppSnackbar(
        context,
        l10n.itemsMovedToTrash(result.trashed.length),
        actionLabel: l10n.openTrash.toUpperCase(),
        onAction: openTrash,
      );
    }
  }

  /// Asks to confirm, then deletes [paths] for good; for places without a
  /// trash, such as a phone.
  Future<void> handleDeletePermanently(List<String> paths) async {
    if (paths.isEmpty) return;
    final isFolder =
        paths.length == 1 &&
        await AppFileSystem.instance.isDirectory(paths.single);
    if (!mounted) return;
    final confirmed = await showDeleteItemsConfirmationSheet(
      context,
      count: paths.length,
      name: p.basename(paths.first),
      isFolder: isFolder,
    );
    if (confirmed != true || !mounted) return;
    clearSelection();
    await _deletePaths(paths);
  }

  /// Deletes [paths] with progress, then reloads. Reports the result unless
  /// [quiet] (another message is showing).
  Future<void> _deletePaths(List<String> paths, {bool quiet = false}) async {
    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<TrashBloc>();
    DeleteResult? result;
    try {
      result = await runWithDeleteProgress(
        context,
        label: l10n.deletingItems,
        job: (progress) {
          final completer = Completer<DeleteResult>();
          bloc.add(
            DeletePaths(paths, progress: progress, completer: completer),
          );
          return completer.future;
        },
      );
    } catch (_) {
      // Logged by the bloc; reported as failed.
    }
    await controller.reload();
    if (mounted && !quiet) {
      showDeleteResult(context, result, count: paths.length);
    }
  }

  /// Opens the Trash page; reloads this folder when it closes, as items may
  /// have been restored into it.
  Future<void> openTrash() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TrashPage()),
    );
    if (mounted) await controller.reload();
  }
}
