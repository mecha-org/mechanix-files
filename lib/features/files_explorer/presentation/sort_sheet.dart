import 'package:flutter/material.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:widgets/widgets.dart';

/// Sort options shown in the Sort by sheet, in order.
const sortOptions = [SortBy.name, SortBy.modTime, SortBy.size, SortBy.type];

/// The label for [sortBy], e.g. "Date modified".
String sortLabel(AppLocalizations l10n, SortBy sortBy) {
  switch (sortBy) {
    case SortBy.name:
      return l10n.sortName;
    case SortBy.modTime:
      return l10n.dateModified;
    case SortBy.accessedTime:
      return l10n.accessed;
    case SortBy.type:
      return l10n.type;
    case SortBy.size:
      return l10n.size;
  }
}

/// The order a sort starts in: newest and largest first, names A to Z.
bool defaultAscending(SortBy sortBy) =>
    sortBy != SortBy.modTime && sortBy != SortBy.size;

/// Asks how to sort, starting at [current]. Resolves to the choice on Apply,
/// or null if closed.
Future<SortBy?> showSortSheet(BuildContext context, {required SortBy current}) {
  return MechanixBottomSheet.showModal<SortBy>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (_) => SortSheet(current: current),
  );
}

class SortSheet extends StatefulWidget {
  final SortBy current;

  const SortSheet({super.key, required this.current});

  @override
  State<SortSheet> createState() => _SortSheetState();
}

class _SortSheetState extends State<SortSheet> {
  late SortBy _selected = widget.current;

  void _select(SortBy? value) {
    if (value != null) setState(() => _selected = value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                l10n.sortBy,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: colorScheme.onSurface,
                ),
              ),
            ),

            for (final option in sortOptions)
              _SortOptionRow(
                key: ValueKey('sort_${option.name}'),
                selected: option == _selected,
                label: sortLabel(l10n, option),
                onTap: () => _select(option),
                control: MechanixRadio<SortBy>(
                  value: option,
                  groupValue: _selected,
                  onChanged: _select,
                ),
              ),

            const SizedBox(height: 16),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: MechanixButton.outline(
                      key: const ValueKey('sort_close'),
                      size: ButtonSize.medium,
                      widthSizing: ButtonLayoutSizing.fill,
                      icon: Icons.close,
                      label: l10n.close.toUpperCase(),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MechanixButton.filled(
                      key: const ValueKey('sort_apply'),
                      size: ButtonSize.medium,
                      widthSizing: ButtonLayoutSizing.fill,
                      label: l10n.apply.toUpperCase(),
                      onPressed: () => Navigator.of(context).pop(_selected),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One option: [control] then [label], highlighted when [selected].
class _SortOptionRow extends StatelessWidget {
  final Widget control;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SortOptionRow({
    super.key,
    required this.control,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      color:
          selected ? colorScheme.surfaceContainerHighest : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                SizedBox(width: 48, child: Center(child: control)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
