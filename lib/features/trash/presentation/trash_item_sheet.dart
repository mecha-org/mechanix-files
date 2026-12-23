import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/features/trash/presentation/list_view.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Menu for a trashed item: Restore (not for orphans), Delete permanently.
Future<void> showTrashItemSheet(
  BuildContext context, {
  required TrashEntry entry,
  required VoidCallback onRestore,
  required VoidCallback onDelete,
}) {
  return MechanixBottomSheet.showModal<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder:
        (sheetContext) => TrashItemSheet(
          entry: entry,
          onRestore: () {
            Navigator.pop(sheetContext);
            onRestore();
          },
          onDelete: () {
            Navigator.pop(sheetContext);
            onDelete();
          },
        ),
  );
}

class TrashItemSheet extends StatelessWidget {
  final TrashEntry entry;
  final VoidCallback onRestore;
  final VoidCallback onDelete;

  const TrashItemSheet({
    super.key,
    required this.entry,
    required this.onRestore,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final originalPath = entry.originalPath;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          /// Header: icon, name, original folder
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              children: [
                ImageIcon(
                  AssetImage(trashIconPath(entry)),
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
                        entry.displayName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                      MiddleEllipsisText(
                        originalPath == null
                            ? l10n.unknownLocation
                            : p.dirname(originalPath),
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
          MechanixDivider(space: 1, thickness: 1, color: colorScheme.outline),
          if (!entry.isOrphan)
            MechanixListTile(
              key: const ValueKey('trash_restore'),
              leadingWidgets: const [Icon(Icons.restore, size: 24)],
              label: Text(l10n.restore, style: theme.textTheme.titleMedium),
              gap: 12,
              onTap: onRestore,
            ),
          MechanixListTile(
            key: const ValueKey('trash_delete_permanently'),
            leadingIconColor: colorScheme.error,
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.delete), size: 24),
            ],
            label: Text(
              l10n.deletePermanently,
              style: theme.textTheme.titleMedium?.copyWith(
                color: colorScheme.error,
              ),
            ),
            gap: 12,
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}
