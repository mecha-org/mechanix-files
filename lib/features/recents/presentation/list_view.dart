import 'dart:ui';

import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:mechanix_files/features/files_explorer/presentation/list_view.dart'
    show FileIconTile;
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/recents/data/models/recent_files.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Recently opened files, in the explorer's row style.
class RecentFilesList extends StatelessWidget {
  final List<RecentFile> files;
  final ScrollController scrollController;
  final void Function(String fullPath) onTap;

  /// Long-press or right-click: the file's menu.
  final void Function(String fullPath) onOpenMenu;

  const RecentFilesList({
    super.key,
    required this.files,
    required this.scrollController,
    required this.onTap,
    required this.onOpenMenu,
  });

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
      ),
      child: ListView.builder(
        controller: scrollController,
        itemCount: files.length,
        itemBuilder: (context, index) {
          final file = files[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: RecentFileTile(
              file: file,
              onTap: () => onTap(file.path),
              onOpenMenu: () => onOpenMenu(file.path),
            ),
          );
        },
      ),
    );
  }
}

class RecentFileTile extends StatelessWidget {
  final RecentFile file;
  final VoidCallback onTap;
  final VoidCallback onOpenMenu;

  const RecentFileTile({
    super.key,
    required this.file,
    required this.onTap,
    required this.onOpenMenu,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final name = p.basename(file.path);
    final icon =
        FileItem(
          name: name,
          type: p.extension(file.path).toLowerCase(),
        ).iconPath;

    return GestureDetector(
      onSecondaryTap: onOpenMenu,
      child: MechanixListTile(
        key: ValueKey('recent_item_${file.path}'),
        minHeight: 64,
        gap: 16,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leadingIconColor: colorScheme.onSurfaceVariant,
        leadingWidgets: [FileIconTile(icon: icon)],
        label: MiddleEllipsisText(
          name,
          style: theme.textTheme.titleMedium?.copyWith(
            color: colorScheme.onSurface,
          ),
        ),
        supportingText: _supportingText(context),
        onLongPress: onOpenMenu,
        onTap: onTap,
      ),
    );
  }

  /// "12:30 PM · Documents": when it was opened in the app, and its folder.
  String _supportingText(BuildContext context) {
    final parent = p.dirname(file.path);
    final folder = parent == '/' ? '/' : p.basename(parent);
    return '${formatModifiedTime(context, file.openedAt)} · $folder';
  }
}
