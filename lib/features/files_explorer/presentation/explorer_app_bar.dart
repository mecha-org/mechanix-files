import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:flutter/material.dart';
import 'package:widgets/widgets.dart';

/// The explorer app bar's leading button: close in selection mode,
/// otherwise back (up a folder, or home from a location's top folder).
class ExplorerAppBarLeading extends StatelessWidget {
  final FileExplorerPageState state;

  const ExplorerAppBarLeading({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ValueListenableBuilder<bool>(
      valueListenable: state.selectionModeNotifier,
      builder: (context, selecting, _) {
        if (selecting) {
          return MechanixIconButton.standard(
            key: const ValueKey('explorer_close_selection_button'),
            icon: Icon(Icons.close, color: colorScheme.onSurface),
            onPressed: state.clearSelection,
          );
        }

        return MechanixIconButton.standard(
          key: const ValueKey('explorer_back_button'),
          icon: ImageIcon(
            const AssetImage(FileIcons.back),
            color: colorScheme.onSurface,
          ),
          onPressed: () {
            if (state.isHomePageDir) {
              state.homeNavigation();
            } else {
              state.handleBack();
            }
          },
        );
      },
    );
  }
}

/// The explorer app bar's actions for the current mode: browsing (search,
/// menu), selecting (select all, copy, move, menu) or picking a paste
/// destination (paste here, menu).
class ExplorerAppBarActions extends StatelessWidget {
  final FileExplorerPageState state;

  const ExplorerAppBarActions({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final menuButton = MechanixIconButton.standard(
      key: const ValueKey('explorer_menu_button'),
      type: IconButtonType.rounded,
      icon: ImageIcon(
        const AssetImage(FileIcons.moreVert),
        color: colorScheme.onSurface,
      ),
      onPressed: state.openMenu,
    );

    return ValueListenableBuilder<bool>(
      valueListenable: state.selectionModeNotifier,
      builder: (context, selecting, _) {
        if (!selecting) {
          return Row(
            key: const ValueKey('normal_actions'),
            mainAxisSize: MainAxisSize.min,
            children: [
              // Nothing to search in an empty folder.
              ValueListenableBuilder(
                valueListenable: state.controller.paginatedEntities,
                builder: (context, entities, _) {
                  final canSearch = entities.isNotEmpty;
                  return MechanixIconButton.standard(
                    key: const ValueKey('explorer_search_button'),
                    type: IconButtonType.rounded,
                    icon: ImageIcon(
                      const AssetImage(FileIcons.search),
                      color: colorScheme.onSurface,
                    ),
                    onPressed: canSearch ? state.onSearchPressed : null,
                  );
                },
              ),
              menuButton,
            ],
          );
        }

        return ValueListenableBuilder<Set<String>>(
          valueListenable: state.selectedPathsNotifier,
          builder: (context, selectedPaths, _) {
            final hasSelection = selectedPaths.isNotEmpty;

            return Row(
              key: const ValueKey('selection_actions'),
              mainAxisSize: MainAxisSize.min,
              children: [
                MechanixIconButton.standard(
                  key: const ValueKey('explorer_trash_button'),
                  type: IconButtonType.rounded,
                  icon: ImageIcon(
                    const AssetImage(FileIcons.delete),
                    color: colorScheme.onSurface,
                  ),
                  onPressed: hasSelection ? state.handleMoveToTrash : null,
                ),
                menuButton,
              ],
            );
          },
        );
      },
    );
  }
}
