import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:widgets/widgets.dart';

/// Icon beside an error's title.
enum ErrorSheetIcon {
  /// Circle with "!": can't open, unsupported, damaged.
  error,

  /// Padlock: no permission.
  lock,
}

/// Error sheet with CLOSE, an optional [actionLabel] button and an optional
/// storage [usage] bar (0–1). True if the action was pressed.
Future<bool> showErrorSheet(
  BuildContext context, {
  required String title,
  required String message,
  ErrorSheetIcon? icon,
  double? usage,
  String? actionLabel,
}) async {
  final pressed = await MechanixBottomSheet.showModal<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder:
        (sheetContext) => ErrorSheet(
          title: title,
          message: message,
          icon: icon,
          usage: usage,
          actionLabel: actionLabel,
        ),
  );
  return pressed ?? false;
}

class ErrorSheet extends StatelessWidget {
  final String title;
  final String message;
  final ErrorSheetIcon? icon;
  final double? usage;
  final String? actionLabel;

  const ErrorSheet({
    super.key,
    required this.title,
    required this.message,
    this.icon,
    this.usage,
    this.actionLabel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final action = actionLabel;
    final fill = usage;

    final close = MechanixButton.outline(
      key: const ValueKey('error_sheet_close_button'),
      size: ButtonSize.medium,
      icon: ImageIcon(
        const AssetImage(FileIcons.close),
        color: colorScheme.onSurface,
      ),
      label: l10n.close.toUpperCase(),
      widthSizing: ButtonLayoutSizing.fill,
      onPressed: () => Navigator.pop(context, false),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (icon != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: _icon(icon!, colorScheme),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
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
                    ],
                  ),
                ),
              ],
            ),
            if (fill != null) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                key: const ValueKey('error_sheet_usage'),
                value: fill.clamp(0.0, 1.0),
                minHeight: 4,
                color: colorScheme.onSurfaceVariant,
                backgroundColor: colorScheme.surfaceContainerHigh,
              ),
            ],
            const SizedBox(height: 24),
            if (action == null)
              close
            else
              Row(
                children: [
                  Expanded(child: close),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MechanixButton.filled(
                      key: const ValueKey('error_sheet_action_button'),
                      size: ButtonSize.medium,
                      label: action.toUpperCase(),
                      widthSizing: ButtonLayoutSizing.fill,
                      backgroundColor: colorScheme.surfaceContainerHigh,
                      foregroundColor: colorScheme.onSurface,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static Widget _icon(ErrorSheetIcon icon, ColorScheme colorScheme) =>
      switch (icon) {
        ErrorSheetIcon.error => Icon(
          Icons.error_outline,
          size: 24,
          color: colorScheme.error,
        ),
        ErrorSheetIcon.lock => ImageIcon(
          const AssetImage(FileIcons.lock),
          size: 24,
          color: colorScheme.error,
        ),
      };
}
