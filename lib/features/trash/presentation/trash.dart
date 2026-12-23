import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/presentation/conflict_sheet.dart';
import 'package:mechanix_files/features/trash/bloc/trash_bloc.dart';
import 'package:mechanix_files/features/trash/bloc/trash_event.dart';
import 'package:mechanix_files/features/trash/bloc/trash_state.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';
import 'package:mechanix_files/features/trash/data/repositories/trash_repository.dart';
import 'package:mechanix_files/features/trash/presentation/delete_confirmation_sheet.dart';
import 'package:mechanix_files/features/trash/presentation/delete_progress_snackbar.dart';
import 'package:mechanix_files/features/trash/presentation/list_view.dart';
import 'package:mechanix_files/features/trash/presentation/trash_item_sheet.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:widgets/widgets.dart';

/// Items of the home trash and of mounted drives' trashes.
class TrashPage extends StatefulWidget {
  const TrashPage({super.key});

  @override
  State<TrashPage> createState() => TrashPageState();
}

class TrashPageState extends State<TrashPage> {
  /// Whether items show checkboxes and a tap selects them.
  bool _selecting = false;

  /// Selected items, by [TrashEntry.trashedPath].
  Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    context.read<TrashBloc>().add(LoadTrash());
  }

  List<TrashEntry> get _entries => context.read<TrashBloc>().state.entries;

  List<TrashEntry> _selectedOf(List<TrashEntry> entries) => [
    for (final entry in entries)
      if (_selected.contains(entry.trashedPath)) entry,
  ];

  void _startSelecting() => setState(() {
    _selecting = true;
    _selected = {};
  });

  void _clearSelection() => setState(() {
    _selecting = false;
    _selected = {};
  });

  void _selectAll() => setState(() {
    _selected = {for (final entry in _entries) entry.trashedPath};
  });

  /// Selects or deselects [entry]; selecting goes on until closed.
  void _toggle(TrashEntry entry) {
    if (_emptying) return;
    final selected = Set<String>.of(_selected);
    if (!selected.remove(entry.trashedPath)) selected.add(entry.trashedPath);
    setState(() => _selected = selected);
  }

  /// Drops selected items that left the trash.
  void _pruneSelection(List<TrashEntry> entries) {
    if (_selected.isEmpty) return;
    final existing = {for (final entry in entries) entry.trashedPath};
    final selected = _selected.where(existing.contains).toSet();
    if (selected.length != _selected.length) {
      setState(() => _selected = selected);
    }
  }

  /// Whether the trash is being emptied; actions are off meanwhile.
  bool get _emptying => context.read<TrashBloc>().state.emptying;

  void _showActions(TrashEntry entry) {
    if (_emptying) return;
    showTrashItemSheet(
      context,
      entry: entry,
      onRestore: () => restore([entry]),
      onDelete: () => deletePermanently([entry]),
    );
  }

  /// Page menu: Select, Empty trash.
  void _showMenu() {
    final hasItems = _entries.isNotEmpty;
    MechanixBottomSheet.showModal<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final l10n = AppLocalizations.of(sheetContext)!;
        final theme = Theme.of(sheetContext);
        final colorScheme = theme.colorScheme;
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MechanixListTile(
                key: const ValueKey('trash_menu_select'),
                leadingWidgets: const [
                  ImageIcon(AssetImage(FileIcons.checkCircle), size: 24),
                ],
                label: Text(l10n.select, style: theme.textTheme.titleMedium),
                gap: 12,
                enabled: hasItems,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _startSelecting();
                },
              ),
              MechanixListTile(
                key: const ValueKey('trash_menu_empty'),
                leadingIconColor: colorScheme.error,
                leadingWidgets: const [
                  ImageIcon(AssetImage(FileIcons.delete), size: 24),
                ],
                label: Text(
                  l10n.emptyTrash,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
                gap: 12,
                enabled: hasItems,
                onTap: () {
                  Navigator.pop(sheetContext);
                  emptyTrash();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  /// Asks to confirm, then deletes [entries] for good.
  Future<void> deletePermanently(List<TrashEntry> entries) async {
    if (entries.isEmpty) return;
    final bloc = context.read<TrashBloc>();
    final confirmed = await showDeleteItemsConfirmationSheet(
      context,
      count: entries.length,
      name: entries.first.displayName,
      isFolder: entries.first.isDirectory,
    );
    if (confirmed != true || !mounted) return;

    _clearSelection();
    final completer = Completer<DeleteResult>();
    bloc.add(DeleteFromTrash(entries, completer: completer));
    await _reportDeleted(completer.future, entries.length);
  }

  /// Asks to confirm, then empties all trashes.
  Future<void> emptyTrash() async {
    final l10n = AppLocalizations.of(context)!;
    final bloc = context.read<TrashBloc>();
    final count = _entries.length;
    final confirmed = await showDeletePermanentlyConfirmationSheet(
      context,
      title: l10n.emptyTrashQuestion,
      message: l10n.emptyTrashMessage,
      confirmLabel: l10n.emptyTrash,
    );
    if (confirmed != true || !mounted) return;

    _clearSelection();
    final completer = Completer<DeleteResult>();
    try {
      await runWithDeleteProgress(
        context,
        label: l10n.emptyingTrash,
        job: (progress) {
          bloc.add(EmptyTrash(progress: progress, completer: completer));
          return completer.future;
        },
      );
    } catch (_) {
      // Reported below.
    }
    await _reportDeleted(completer.future, count);
  }

  /// Snackbar for a delete of [count] items.
  Future<void> _reportDeleted(Future<DeleteResult> done, int count) async {
    DeleteResult? result;
    try {
      result = await done;
    } catch (_) {
      // Logged by the bloc; reported as failed.
    }
    if (mounted) showDeleteResult(context, result, count: count);
  }

  /// Asks Replace or Skip for taken paths, then restores [entries].
  Future<void> restore(List<TrashEntry> entries) async {
    _clearSelection();
    final repository = context.read<TrashRepository>();
    final bloc = context.read<TrashBloc>();

    final conflicts = await repository.restoreConflicts(entries);
    final strategies = <String, ConflictResolutionStrategy>{};
    ConflictResolutionStrategy? forRest;
    for (var index = 0; index < conflicts.length; index++) {
      if (!mounted) return;
      var strategy = forRest;
      if (strategy == null) {
        final choice = await showConflictSheet(
          context,
          fileName: conflicts[index].displayName,
          remaining: conflicts.length - index,
        );
        if (choice == null) {
          // Closed: skip this one and the rest.
          strategy = forRest = ConflictResolutionStrategy.skip;
        } else {
          strategy = choice.strategy;
          if (choice.applyToAll) forRest = strategy;
        }
      }
      strategies[conflicts[index].infoPath] = strategy;
    }

    final completer = Completer<RestoreResult>();
    bloc.add(
      RestoreFromTrash(entries, strategies: strategies, completer: completer),
    );
    RestoreResult? result;
    try {
      result = await completer.future;
    } catch (_) {
      // Logged by the bloc; reported as failed.
    }
    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;
    final failedCount = result?.failed.length ?? entries.length;
    if (failedCount > 0) {
      showAppSnackbar(context, l10n.itemsNotRestored(failedCount));
    } else if (result != null && result.restored.isNotEmpty) {
      showAppSnackbar(context, l10n.itemsRestored(result.restored.length));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    // Icons take the button's colour, so disabled ones dim.
    final disabledColor = colorScheme.onSurface.withValues(alpha: 0.38);
    final emptying = context.select((TrashBloc bloc) => bloc.state.emptying);
    final selectedEntries = _selectedOf(
      context.select((TrashBloc bloc) => bloc.state.entries),
    );

    // Back ends selecting first.
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _clearSelection();
      },
      child: Scaffold(
        backgroundColor: colorScheme.surfaceContainerLowest,
        appBar: MechanixAppBar.small(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.transparent,
          leading:
              _selecting
                  ? MechanixIconButton.standard(
                    key: const ValueKey('trash_close_selection_button'),
                    type: IconButtonType.rounded,
                    icon: Icon(Icons.close, color: colorScheme.onSurface),
                    onPressed: _clearSelection,
                  )
                  : MechanixIconButton.standard(
                    key: const ValueKey('trash_back_button'),
                    type: IconButtonType.rounded,
                    icon: const ImageIcon(AssetImage(FileIcons.back)),
                    onPressed: () => Navigator.pop(context),
                  ),
          title: Text(
            !_selecting
                ? l10n.trash
                : _selected.isEmpty
                ? l10n.noSelection
                : l10n.selectedItems(_selected.length),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
          actions: [
            if (_selecting) ...[
              MechanixIconButton.standard(
                key: const ValueKey('trash_select_all_button'),
                type: IconButtonType.rounded,
                foregroundColor: colorScheme.onSurface,
                disabledForegroundColor: disabledColor,
                icon: const ImageIcon(AssetImage(FileIcons.checkCircle)),
                onPressed: _selectAll,
              ),
              // Orphans can't be restored; any others selected can.
              MechanixIconButton.standard(
                key: const ValueKey('trash_restore_button'),
                type: IconButtonType.rounded,
                foregroundColor: colorScheme.onSurface,
                disabledForegroundColor: disabledColor,
                icon: const Icon(Icons.restore),
                onPressed:
                    selectedEntries.any((entry) => !entry.isOrphan)
                        ? () => restore(selectedEntries)
                        : null,
              ),
              MechanixIconButton.standard(
                key: const ValueKey('trash_delete_button'),
                type: IconButtonType.rounded,
                foregroundColor: colorScheme.error,
                disabledForegroundColor: disabledColor,
                icon: const ImageIcon(AssetImage(FileIcons.delete)),
                onPressed:
                    selectedEntries.isNotEmpty
                        ? () => deletePermanently(selectedEntries)
                        : null,
              ),
            ] else
              MechanixIconButton.standard(
                key: const ValueKey('trash_menu_button'),
                type: IconButtonType.rounded,
                foregroundColor: colorScheme.onSurface,
                disabledForegroundColor: disabledColor,
                icon: const ImageIcon(AssetImage(FileIcons.moreVert)),
                onPressed: emptying ? null : _showMenu,
              ),
          ],
        ),
        body: Column(
          children: [
            const MechanixDivider(space: 1),
            Expanded(
              child: BlocConsumer<TrashBloc, TrashState>(
                listenWhen:
                    (previous, current) => previous.entries != current.entries,
                listener: (context, state) => _pruneSelection(state.entries),
                buildWhen:
                    (previous, current) =>
                        previous.entries != current.entries ||
                        previous.loading != current.loading,
                builder: (context, state) {
                  if (state.entries.isEmpty) {
                    if (state.loading) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return Center(
                      child: Text(
                        l10n.trashIsEmpty,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  return TrashListView(
                    entries: state.entries,
                    selecting: _selecting,
                    selected: _selected,
                    onOpen: _showActions,
                    onToggle: _toggle,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
