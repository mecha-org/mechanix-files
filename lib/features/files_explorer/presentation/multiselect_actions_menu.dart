import 'dart:ui';

import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Opens the menu for the selected items in a bottom sheet.
Future<void> showMultiselectActionsSheet(
  BuildContext context, {
  required FileManagerController controller,
  required FileExplorerPageState state,
}) {
  return MechanixBottomSheet.showModal<void>(
    context: context,
    showDragHandle: true,
    builder:
        (sheetContext) => MultiselectActionsMenu(
          controller: controller,
          state: state,
          closeMultiselectActionsSheet: () => Navigator.of(sheetContext).pop(),
        ),
  );
}

/// Selection menu: a header with the number of selected items and their
/// total size, then Select all, Move, Copy, New folder with N items and
/// Move to trash.
class MultiselectActionsMenu extends StatefulWidget {
  final FileManagerController controller;
  final FileExplorerPageState state;
  final VoidCallback closeMultiselectActionsSheet;

  const MultiselectActionsMenu({
    super.key,
    required this.controller,
    required this.state,
    required this.closeMultiselectActionsSheet,
  });

  @override
  State<MultiselectActionsMenu> createState() => _MultiselectActionsMenuState();
}

class _MultiselectActionsMenuState extends State<MultiselectActionsMenu> {
  late final List<String> _paths =
      widget.state.selectedPathsNotifier.value.toList();

  /// As in Dolphin: items their folder won't let go of can't be moved.
  late final bool _canMove = _paths.map(p.dirname).toSet().every(canWritePath);

  /// Total size of the selection; folders are added up in the background.
  late final Future<int> _size = _totalSize(_paths);

  static Future<int> _totalSize(List<String> paths) async {
    final fs = AppFileSystem.instance;
    var total = 0;
    for (final path in paths) {
      try {
        if (await fs.isDirectory(path)) {
          total += await loadFolderSize(path) ?? 0;
        } else {
          total += (await fs.file(path).stat()).size;
        }
      } catch (_) {
        // Unreadable item: leave it out.
      }
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final state = widget.state;
    final close = widget.closeMultiselectActionsSheet;
    final count = _paths.length;
    final hasSelection = count > 0;
    final labelStyle = theme.textTheme.titleMedium;

    Widget item({
      required String icon,
      required String label,
      required VoidCallback onTap,
      bool enabled = true,
      Key? key,
    }) {
      return MechanixListTile(
        key: key,
        leadingWidgets: [ImageIcon(AssetImage(icon), size: 24)],
        label: Text(label, style: labelStyle),
        gap: 12,
        enabled: enabled,
        onTap: onTap,
      );
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          /// Header: "3 items selected", total size
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.itemsSelected(count),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                FutureBuilder<int>(
                  future: _size,
                  builder: (context, size) {
                    return Text(
                      size.connectionState == ConnectionState.done
                          ? formatBytesDecimal(size.data ?? 0)
                          : l10n.calculating,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          /// Line between the header and the menu items
          MechanixDivider(space: 1, thickness: 1, color: colorScheme.outline),
          // The items scroll when the sheet is shorter than the menu; the
          // header stays in place.
          Flexible(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),

                    item(
                      icon: FileIcons.checkCircle,
                      label: l10n.selectAll,
                      onTap: () {
                        close();
                        state.handleSelectAll();
                      },
                    ),
                    item(
                      icon: FileIcons.move,
                      label: l10n.moveTo,
                      enabled: hasSelection && _canMove,
                      onTap: () {
                        close();
                        state.handleMoveWithPicker();
                      },
                    ),
                    item(
                      icon: FileIcons.copy,
                      label: l10n.copy,
                      enabled: hasSelection,
                      onTap: () {
                        close();
                        state.handleCopy();
                      },
                    ),
                    item(
                      key: const ValueKey('selection_menu_new_folder'),
                      icon: FileIcons.createFolder,
                      label: l10n.newFolderWithItems(count),
                      enabled: hasSelection && _canMove,
                      onTap: () {
                        close();
                        state.handleNewFolderWithSelection();
                      },
                    ),
                    item(
                      key: const ValueKey('selection_menu_compress'),
                      icon: FileIcons.archiveFile,
                      label: l10n.compressItems(count),
                      enabled: hasSelection,
                      onTap: () {
                        close();
                        state.handleCompress();
                      },
                    ),
                    item(
                      icon: FileIcons.delete,
                      // No trash on a phone: delete files permanently, as in GNOME.
                      label:
                          state.canTrashNotifier.value
                              ? l10n.moveToTrash
                              : l10n.deletePermanently,
                      enabled: hasSelection,
                      onTap: () {
                        close();
                        state.handleMoveToTrash();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
