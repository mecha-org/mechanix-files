import 'package:flutter/material.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// What to do with a tapped zip.
enum ExtractChoice {
  /// Pick a folder.
  to,

  /// Next to the zip.
  here,
}

/// Asks Extract to or Extract here; null if dismissed.
Future<ExtractChoice?> showExtractSheet(
  BuildContext context, {
  required String zipPath,
}) {
  return MechanixBottomSheet.showModal<ExtractChoice>(
    context: context,
    showDragHandle: true,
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
                  l10n.extractNamed(p.basename(zipPath)),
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
                        key: const ValueKey('extract_to_button'),
                        size: ButtonSize.medium,
                        label: l10n.extractToEllipsis,
                        widthSizing: ButtonLayoutSizing.fill,
                        onPressed:
                            () => Navigator.pop(sheetContext, ExtractChoice.to),
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: MechanixButton.filled(
                        key: const ValueKey('extract_here_button'),
                        size: ButtonSize.medium,
                        label: l10n.extractHere,
                        widthSizing: ButtonLayoutSizing.fill,
                        backgroundColor: colorScheme.surfaceContainerHigh,
                        foregroundColor: colorScheme.onSurface,
                        onPressed:
                            () =>
                                Navigator.pop(sheetContext, ExtractChoice.here),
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
