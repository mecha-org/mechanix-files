import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:widgets/widgets.dart';

/// Confirms a permanent delete; true if confirmed.
Future<bool?> showDeletePermanentlyConfirmationSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) {
  return MechanixBottomSheet.showModal<bool>(
    context: context,
    useRootNavigator: true,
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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colorScheme.onPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSecondaryFixedVariant,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: MechanixButton.outline(
                      key: const ValueKey('delete_permanently_cancel_button'),
                      size: ButtonSize.medium,
                      icon: ImageIcon(
                        const AssetImage(FileIcons.close),
                        color: colorScheme.onSurface,
                      ),
                      label: l10n.close.toUpperCase(),
                      widthSizing: ButtonLayoutSizing.fill,
                      onPressed: () => Navigator.pop(sheetContext, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MechanixButton.filled(
                      key: const ValueKey('delete_permanently_confirm_button'),
                      size: ButtonSize.medium,
                      label: confirmLabel.toUpperCase(),
                      widthSizing: ButtonLayoutSizing.fill,
                      backgroundColor: colorScheme.surfaceContainerHigh,
                      foregroundColor: colorScheme.error,
                      onPressed: () => Navigator.pop(sheetContext, true),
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

/// "Delete “some.pdf”?" or "Delete 3 items?", as in the design.
Future<bool?> showDeleteItemsConfirmationSheet(
  BuildContext context, {
  required int count,
  String name = '',
  bool isFolder = false,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showDeletePermanentlyConfirmationSheet(
    context,
    title:
        count == 1
            ? l10n.deleteNamedItem(name)
            : l10n.deleteCountItems(count),
    message:
        count == 1
            ? (isFolder
                ? l10n.folderWillBeDeletedPermanently
                : l10n.fileWillBeDeletedPermanently)
            : l10n.selectedWillBeDeletedPermanently,
    confirmLabel: l10n.delete,
  );
}
