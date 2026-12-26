import 'package:file/file.dart';
import 'dart:ui';

import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/commons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_explorer/presentation/single_select_action_menu.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

class ExplorerListSection extends StatelessWidget {
  final FileManagerController controller;
  final ScrollController scrollController;
  final ValueNotifier<bool> selectionModeNotifier;
  final ValueNotifier<Set<String>> selectedPathsNotifier;
  final Function(String path) onToggleSelection;

  const ExplorerListSection({
    super.key,
    required this.controller,
    required this.scrollController,
    required this.selectionModeNotifier,
    required this.selectedPathsNotifier,
    required this.onToggleSelection,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<FileExplorerPageState>();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ValueListenableBuilder<bool>(
      valueListenable: selectionModeNotifier,
      builder: (context, isSelectionMode, _) {
        return ValueListenableBuilder<Set<String>>(
          valueListenable: selectedPathsNotifier,
          builder: (context, selectedPaths, _) {
            return ValueListenableBuilder<List<FileSystemEntity>>(
              valueListenable: controller.paginatedEntities,
              builder: (context, entities, _) {
                if (entities.isEmpty) {
                  final l10n = AppLocalizations.of(context)!;

                  // An empty folder, with a hint.
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.emptyFolderMessage,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colorScheme.onSurface,
                            fontFamily: MechanixFontFamily.geist,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.emptyFolderHint,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontFamily: MechanixFontFamily.geist,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                    },
                  ),
                  child: ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.only(bottom: 80),
                    itemCount: entities.length,
                    itemBuilder: (context, index) {
                      final entity = entities[index];
                      final title = controller.getDisplayName(entity);

                      final modified = entity.statSync().modified;
                      final isSelected = selectedPaths.contains(entity.path);
                      final isNew = entity.path == controller.newFolderPath;
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 1,
                        ), // spacing between items
                        child: GestureDetector(
                          onSecondaryTap:
                              () => _handleContextMenu(context, entity, state),
                          child: MechanixListTile(
                            selected: isNew || isSelected,
                            selectedColor: colorScheme.surfaceContainerHigh,
                            minHeight: 64,
                            gap: 16,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            leadingIconColor: colorScheme.onSurfaceVariant,
                            leadingWidgets: [
                              if (isSelectionMode)
                                MechanixCheckbox(
                                  value: isSelected,
                                  onChanged:
                                      (_) =>
                                          state?.toggleSelection(entity.path),
                                ),
                              FileIconTile(icon: entity.iconPath),
                            ],

                            /// Title + Date
                            label: MiddleEllipsisText(
                              title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: colorScheme.onSurface,
                              ),
                            ),
                            supportingText: formatModifiedTime(
                              context,
                              modified,
                            ),
                            trailingWidgets: [
                              if (FileManager.isDirectory(entity))
                                Icon(
                                  Icons.chevron_right,
                                  color: colorScheme.onSurfaceVariant,
                                  size: 24,
                                ),
                            ],
                            onLongPress:
                                () =>
                                    _handleContextMenu(context, entity, state),
                            onTap: () async {
                              if (isSelectionMode) {
                                state?.toggleSelection(entity.path);
                                return;
                              }

                              if (FileManager.isDirectory(entity)) {
                                await controller.openDirectory(entity);
                              } else {
                                handleFileTap(
                                  context,
                                  entity,
                                  entity.path,
                                  isSelectionMode,
                                  state,
                                  controller,
                                );
                              }
                            },
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _handleContextMenu(
    BuildContext context,
    FileSystemEntity entity,
    FileExplorerPageState? state,
  ) {
    if (state == null) return;

    showSingleSelectActionsSheet(
      context,
      path: entity.path,
      controller: controller,
      state: state,
    );
  }
}

/// A file or folder icon on a small square tile, as in the design.
class FileIconTile extends StatelessWidget {
  final String icon;

  const FileIconTile({super.key, required this.icon});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(4),
      ),
      child: ImageIcon(
        AssetImage(icon),
        size: 24,
        color: colorScheme.onSurface,
      ),
    );
  }
}
