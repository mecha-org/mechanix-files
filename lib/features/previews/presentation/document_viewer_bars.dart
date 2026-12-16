import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/features/search/presentation/search_widgets.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:widgets/widgets.dart';

/// Search app bar of the PDF/DOCX previews: back, field, X.
/// Keys: `<keyPrefix>_search_back`, `_search_field`, `_search_clear`.
PreferredSizeWidget buildDocumentSearchAppBar({
  required BuildContext context,
  required String keyPrefix,
  required TextEditingController controller,
  required FocusNode focusNode,
  required VoidCallback onBack,
  required VoidCallback onClear,
  required ValueChanged<String> onChanged,
  required VoidCallback onSubmitted,
}) {
  final l10n = AppLocalizations.of(context)!;
  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;

  return MechanixAppBar.small(
    automaticallyImplyLeading: false,
    backgroundColor: colorScheme.surfaceContainer,
    leading: MechanixIconButton.standard(
      key: ValueKey('${keyPrefix}_search_back'),
      icon: ImageIcon(
        const AssetImage(FileIcons.back),
        color: colorScheme.onSurface,
      ),
      onPressed: onBack,
    ),
    title: TextField(
      key: ValueKey('${keyPrefix}_search_field'),
      controller: controller,
      focusNode: focusNode,
      textInputAction: TextInputAction.search,
      cursorColor: colorScheme.primary,
      style: theme.textTheme.titleMedium?.copyWith(
        color: colorScheme.onSurface,
      ),
      contextMenuBuilder: MechanixTextFieldContextMenu.builder,
      decoration: searchFieldDecoration(
        context,
        hintText: l10n.searchInDocument,
      ),
      onChanged: onChanged,
      // Enter steps to the next match.
      onSubmitted: (_) {
        onSubmitted();
        focusNode.requestFocus();
      },
    ),
    actions: [
      MechanixIconButton.standard(
        key: ValueKey('${keyPrefix}_search_clear'),
        type: IconButtonType.rounded,
        icon: ImageIcon(
          const AssetImage(FileIcons.close),
          color: colorScheme.onSurface,
        ),
        onPressed: onClear,
      ),
    ],
  );
}

/// Bottom bar of the PDF/DOCX previews: search, a label and
/// previous/next. Keys: `<keyPrefix>_search`, `_bottom_label`,
/// `_previous`, `_next`.
class DocumentBottomBar extends StatelessWidget {
  final String keyPrefix;
  final bool searching;
  final String label;
  final VoidCallback onSearch;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final bool showArrows;

  const DocumentBottomBar({
    super.key,
    required this.keyPrefix,
    required this.searching,
    required this.label,
    required this.onSearch,
    required this.onPrevious,
    required this.onNext,
    this.showArrows = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    Widget arrow({required bool up, required VoidCallback? onPressed}) {
      final color =
          onPressed == null
              ? colorScheme.onSurface.withValues(alpha: 0.38)
              : colorScheme.onSurface;
      return MechanixIconButton.standard(
        key: ValueKey(up ? '${keyPrefix}_previous' : '${keyPrefix}_next'),
        type: IconButtonType.rounded,
        icon: RotatedBox(
          quarterTurns: up ? 2 : 0,
          child: ImageIcon(const AssetImage(FileIcons.arrowDown), color: color),
        ),
        onPressed: onPressed,
      );
    }

    return Container(
      color: colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: kToolbarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                if (!searching)
                  MechanixIconButton.standard(
                    key: ValueKey('${keyPrefix}_search'),
                    type: IconButtonType.rounded,
                    icon: ImageIcon(
                      const AssetImage(FileIcons.search),
                      color: colorScheme.onSurface,
                    ),
                    onPressed: onSearch,
                  )
                else
                  const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    key: ValueKey('${keyPrefix}_bottom_label'),
                    textAlign: searching ? TextAlign.start : TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                if (showArrows) ...[
                  arrow(up: true, onPressed: onPrevious),
                  arrow(up: false, onPressed: onNext),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
