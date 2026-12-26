import 'dart:ui';

import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/services/open_with_service.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/commons.dart' as utils;
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/commons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/trash/services/trash_locations.dart';
import 'package:mechanix_files/features/trash/services/trash_system.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Menu for one long-pressed item: a header with its name, date and size,
/// then Copy, Cut, New folder with this item, Move to, Compress · Open with
/// (files) ·
/// Rename, Info, Move to trash.
class SingleSelectActionsMenu extends StatelessWidget {
  final String path;
  final FileManagerController controller;
  final FileExplorerPageState state;
  final VoidCallback closeSingleSelectActionsSheet;

  const SingleSelectActionsMenu({
    super.key,
    required this.path,
    required this.controller,
    required this.state,
    required this.closeSingleSelectActionsSheet,
  });

  @override
  Widget build(BuildContext context) {
    final fileItem = FileItem(
      name: p.basename(path),
      type: p.extension(path).isEmpty ? 'dir' : p.extension(path),
      modified: DateTime.now(),
    );

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final fs = AppFileSystem.instance;
    final isFile = fs.isFileSync(path);
    final close = closeSingleSelectActionsSheet;
    final inTrash = _isInTrash(path);
    // As in Dolphin: an item its folder won't let go of can't be moved.
    final canMove = canWritePath(p.dirname(path));

    // "16 Mar 2026 · 2.4 MB" (no size for folders).
    String subtitle = '';
    try {
      final stat = fs.statSync(path);
      final date = utils.formatModifiedTime(context, stat.modified);
      subtitle =
          isFile ? '$date · ${utils.formatBytesDecimal(stat.size)}' : date;
    } catch (_) {
      // Unreadable: no subtitle.
    }

    Widget item({
      required Widget icon,
      required String label,
      required VoidCallback onTap,
      bool enabled = true,
      Key? key,
    }) {
      return MechanixListTile(
        key: key,
        leadingWidgets: [icon],
        label: Text(label, style: theme.textTheme.titleMedium),
        gap: 12,
        enabled: enabled,
        onTap: onTap,
      );
    }

    ImageIcon asset(String name) => ImageIcon(AssetImage(name), size: 24);

    Widget divider() =>
        MechanixDivider(space: 1, thickness: 1, color: colorScheme.outline);

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          /// Header: icon, name, date · size
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              children: [
                ImageIcon(
                  AssetImage(fileItem.iconPath),
                  size: 24,
                  color: colorScheme.onSurface,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MiddleEllipsisText(
                        fileItem.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          divider(),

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
                    /// Copy, Cut, New folder with this item, Move to
                    item(
                      icon: asset(FileIcons.copy),
                      label: l10n.copy,
                      onTap: () {
                        close();
                        state.handleCopy([path]);
                      },
                    ),
                    item(
                      key: const ValueKey('single_select_cut'),
                      icon: const Icon(Icons.content_cut, size: 24),
                      label: l10n.cut,
                      enabled: canMove,
                      onTap: () {
                        close();
                        state.handleCut([path]);
                      },
                    ),
                    item(
                      icon: asset(FileIcons.createFolder),
                      label: l10n.newFolderWithSingleItem,
                      enabled: canMove,
                      onTap: () {
                        close();
                        state.handleCreateFolderWithItems(path);
                      },
                    ),
                    item(
                      icon: asset(FileIcons.move),
                      label: l10n.moveTo,
                      enabled: canMove,
                      onTap: () {
                        close();
                        state.handleMoveWithPicker([path]);
                      },
                    ),
                    if (!inTrash)
                      item(
                        key: const ValueKey('single_select_compress'),
                        icon: asset(FileIcons.archiveFile),
                        label: l10n.compress,
                        onTap: () {
                          close();
                          state.handleCompress([path]);
                        },
                      ),

                    /// Open with (files only): the portal's app chooser over D-Bus.
                    if (isFile) ...[
                      divider(),
                      item(
                        key: const ValueKey('single_select_open_with'),
                        icon: const Icon(Icons.open_in_new, size: 24),
                        label: l10n.openWith,
                        onTap: () async {
                          close();
                          final result = await OpenWithService.openWith(path);
                          if (result != OpenWithResult.failed || !state.mounted)
                            return;

                          // No other app: use the app's own preview when it has one.
                          if (hasInAppPreview(path)) {
                            handleFileTap(
                              state.context,
                              fs.file(path),
                              path,
                              false,
                              state,
                              controller,
                              tryDefaultApp: false,
                            );
                          } else {
                            showAppSnackbar(state.context, l10n.cannotOpenFile);
                          }
                        },
                      ),
                    ],

                    divider(),

                    /// Rename, Info, Move to trash
                    item(
                      icon: asset(FileIcons.rename),
                      label: l10n.rename,
                      onTap: () {
                        close();
                        state.showRenameSheet(initialName: fileItem.name);
                      },
                    ),
                    item(
                      icon: asset(FileIcons.info),
                      label: l10n.fileInfo,
                      onTap: () {
                        close();
                        state.showInfo(path);
                      },
                    ),
                    item(
                      icon: asset(FileIcons.delete),
                      // No trash on a phone: delete files permanently, as in GNOME.
                      label:
                          state.canTrashNotifier.value
                              ? l10n.moveToTrash
                              : l10n.deletePermanently,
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

/// Whether [path] is inside the trash, where Compress isn't offered.
bool _isInTrash(String path) =>
    TrashLocations.isTrashPath(path, dataHome: LocalTrashSystem().dataHome);

/// Opens the menu for [path].
void showSingleSelectActionsSheet(
  BuildContext context, {
  required String path,
  required FileManagerController controller,
  required FileExplorerPageState state,
}) {
  state.selectedPathsNotifier.value = {path};

  MechanixBottomSheet.showModal<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return SingleSelectActionsMenu(
        path: path,
        controller: controller,
        state: state,
        closeSingleSelectActionsSheet: () => Navigator.pop(sheetContext),
      );
    },
  ).whenComplete(() {
    if (state.mounted && !state.selectionModeNotifier.value) {
      state.selectedPathsNotifier.value = {};
    }
  });
}
