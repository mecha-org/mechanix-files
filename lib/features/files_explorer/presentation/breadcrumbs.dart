import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

class ExplorerBreadcrumbs extends StatelessWidget {
  final String currentPath;
  final int selectionCount;
  final bool isSelectionMode;

  const ExplorerBreadcrumbs({
    super.key,
    required this.currentPath,
    required this.selectionCount,
    required this.isSelectionMode,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final headerStyle = theme.textTheme.titleLarge?.copyWith(
      color: colorScheme.onSurface,
    );

    /// ---------------- SELECTION MODE HEADER ----------------
    if (isSelectionMode) {
      if (selectionCount > 0) {
        return Text(
          AppLocalizations.of(context)!.selectedItems(selectionCount),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: headerStyle,
        );
      }

      if (selectionCount == 0) {
        return Text(
          AppLocalizations.of(context)!.noSelection,
          style: headerStyle,
        );
      }
    }

    /// ---------------- CURRENT FOLDER ----------------
    final breadcrumbs = _buildBreadcrumbs(context);

    // Long folder names are cut in the middle so both ends stay readable.
    return MiddleEllipsisText(
      breadcrumbs.last['label']!,
      style: headerStyle,
      keepExtension: false,
    );
  }

  List<Map<String, String>> _buildBreadcrumbs(BuildContext context) {
    final breadcrumbs = <Map<String, String>>[];

    final homeDir = AppPaths.homeDir;
    final downloadsDir = AppPaths.downloadsDir;
    final documentsDir = AppPaths.documentsDir;
    final recentDir = AppPaths.recentDir;

    if (currentPath == '/' || currentPath.isEmpty) {
      return [
        {'label': AppLocalizations.of(context)!.root, 'path': '/'},
      ];
    }

    /// Recent
    if (currentPath == recentDir) {
      return [
        {'label': AppLocalizations.of(context)!.recent, 'path': recentDir},
      ];
    }

    /// Home hierarchy
    if (currentPath.startsWith(homeDir)) {
      breadcrumbs.add({
        'label': AppLocalizations.of(context)!.home,
        'path': homeDir,
      });

      final relative = currentPath.substring(homeDir.length);

      final segments = relative.split('/').where((e) => e.isNotEmpty).toList();

      String accumulated = homeDir;

      for (final segment in segments) {
        accumulated = '$accumulated/$segment';

        breadcrumbs.add({
          'label': _format(
            segment,
            accumulated,
            downloadsDir,
            documentsDir,
            context,
          ),
          'path': accumulated,
        });
      }

      return breadcrumbs;
    }

    /// Root hierarchy
    breadcrumbs.add({'label': AppLocalizations.of(context)!.root, 'path': '/'});

    final segments = currentPath.split('/').where((e) => e.isNotEmpty).toList();

    String accumulated = '';

    for (final segment in segments) {
      accumulated += '/$segment';

      breadcrumbs.add({'label': segment, 'path': accumulated});
    }

    return breadcrumbs;
  }

  /// The label for [segment] at [path]: a translated name for the
  /// Downloads and Documents folders themselves, else the name as is.
  String _format(
    String segment,
    String path,
    String downloadsDir,
    String documentsDir,
    BuildContext context,
  ) {
    final l10n = AppLocalizations.of(context)!;
    if (path == downloadsDir) return l10n.downloads;
    if (path == documentsDir) return l10n.documents;
    return segment;
  }
}
