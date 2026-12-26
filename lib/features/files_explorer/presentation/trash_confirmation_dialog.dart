import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Confirms moving [paths] to Trash; true if confirmed.
Future<bool?> showMoveToTrashConfirmationSheet({
  required BuildContext context,
  required List<String> paths,
}) {
  final itemCount = paths.length;
  return MechanixBottomSheet.showModal<bool>(
    context: context,
    showDragHandle: true,
    isDismissible: false,
    enableDrag: false,
    builder: (sheetContext) {
      final l10n = AppLocalizations.of(sheetContext)!;
      final theme = Theme.of(sheetContext);
      final colorScheme = theme.colorScheme;

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  itemCount == 1
                      ? l10n.moveNamedItemToTrash(p.basename(paths.single))
                      : l10n.moveCountItemsToTrash(itemCount),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: MechanixButton.outline(
                        key: const ValueKey('trash_cancel_button'),
                        size: ButtonSize.medium,
                        icon: ImageIcon(
                          const AssetImage(FileIcons.close),
                          color: colorScheme.onSurface,
                        ),
                        label: l10n.cancel,
                        widthSizing: ButtonLayoutSizing.fill,
                        onPressed: () => Navigator.pop(sheetContext, false),
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: MechanixButton.filled(
                        key: const ValueKey('trash_confirm_button'),
                        size: ButtonSize.medium,
                        label: l10n.moveToTrash,
                        widthSizing: ButtonLayoutSizing.fill,
                        backgroundColor: colorScheme.surfaceContainerHigh,
                        foregroundColor: colorScheme.error,
                        onPressed: () => Navigator.pop(sheetContext, true),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
