import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:mechanix_files/features/files_explorer/presentation/list_view.dart'
    show FileIconTile;
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/trash/data/models/trash_entry.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Trashed items: name, deletion time and the folder they came from.
class TrashListView extends StatelessWidget {
  final List<TrashEntry> entries;

  /// Whether items show checkboxes and a tap selects them.
  final bool selecting;

  /// Selected items, by [TrashEntry.trashedPath].
  final Set<String> selected;

  /// Tap (not selecting), long-press or right-click.
  final ValueChanged<TrashEntry> onOpen;

  /// Tap while selecting, or a checkbox.
  final ValueChanged<TrashEntry> onToggle;

  const TrashListView({
    super.key,
    required this.entries,
    required this.onOpen,
    required this.onToggle,
    this.selecting = false,
    this.selected = const {},
  });

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
      ),
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 80),
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final entry = entries[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: TrashListTile(
              entry: entry,
              selecting: selecting,
              isSelected: selected.contains(entry.trashedPath),
              onOpen: onOpen,
              onToggle: onToggle,
            ),
          );
        },
      ),
    );
  }
}

class TrashListTile extends StatelessWidget {
  final TrashEntry entry;
  final bool selecting;
  final bool isSelected;
  final ValueChanged<TrashEntry> onOpen;
  final ValueChanged<TrashEntry> onToggle;

  const TrashListTile({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onToggle,
    this.selecting = false,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return GestureDetector(
      onSecondaryTap: () => onOpen(entry),
      child: MechanixListTile(
        key: ValueKey('trash_item_${entry.infoPath}'),
        selected: isSelected,
        selectedColor: colorScheme.surfaceContainerHigh,
        minHeight: 64,
        gap: 16,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leadingIconColor: colorScheme.onSurfaceVariant,
        leadingWidgets: [
          if (selecting)
            MechanixCheckbox(value: isSelected, onChanged: (_) => onToggle(entry)),
          FileIconTile(icon: trashIconPath(entry)),
        ],
        label: MiddleEllipsisText(
          entry.displayName,
          style: theme.textTheme.titleMedium?.copyWith(
            color: colorScheme.onSurface,
          ),
        ),
        supportingText: trashSupportingText(context, entry),
        onLongPress: () => onOpen(entry),
        onTap: () => selecting ? onToggle(entry) : onOpen(entry),
      ),
    );
  }
}

/// Icon by the item's type and original name.
String trashIconPath(TrashEntry entry) =>
    FileItem(
      name: entry.displayName,
      type: entry.isDirectory ? 'dir' : p.extension(entry.displayName),
    ).iconPath;

/// "12:30 PM · Documents", or "Unknown location" for an orphan.
String trashSupportingText(BuildContext context, TrashEntry entry) {
  final originalPath = entry.originalPath;
  if (originalPath == null) {
    return AppLocalizations.of(context)!.unknownLocation;
  }
  final parent = p.dirname(originalPath);
  final folder = parent == '/' ? '/' : p.basename(parent);
  final deletedAt = entry.deletedAt;
  return deletedAt == null
      ? folder
      : '${formatModifiedTime(context, deletedAt)} · $folder';
}
