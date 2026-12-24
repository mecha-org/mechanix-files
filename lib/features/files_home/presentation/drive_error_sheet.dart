import 'package:flutter/material.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:widgets/widgets.dart';

/// Tells why a drive can't be opened, with OK, as a mobile error dialog.
Future<void> showDriveErrorSheet(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return MechanixBottomSheet.showModal<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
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
              MechanixButton.filled(
                key: const ValueKey('drive_error_ok_button'),
                size: ButtonSize.medium,
                label: l10n.ok.toUpperCase(),
                widthSizing: ButtonLayoutSizing.fill,
                onPressed: () => Navigator.pop(sheetContext),
              ),
            ],
          ),
        ),
      );
    },
  );
}
