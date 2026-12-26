import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/services/open_with_service.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/commons.dart' as utils;
import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/presentation/commons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/recents/blocs/recent_file_event.dart';
import 'package:mechanix_files/features/recents/blocs/recent_files_bloc.dart';
import 'package:mechanix_files/features/recents/presentation/recent_files.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Menu for a recent file, as the explorer's: a header with its name, date
/// and size, then Copy · Open with · Info, Remove from Recent.
void showRecentFileSheet(
  BuildContext context, {
  required String path,
  required RecentFilesExplorerPageState state,
}) {
  MechanixBottomSheet.showModal<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder:
        (sheetContext) => RecentFileSheet(
          path: path,
          state: state,
          close: () => Navigator.pop(sheetContext),
        ),
  );
}

class RecentFileSheet extends StatelessWidget {
  final String path;
  final RecentFilesExplorerPageState state;
  final VoidCallback close;

  const RecentFileSheet({
    super.key,
    required this.path,
    required this.state,
    required this.close,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final name = p.basename(path);
    final icon =
        FileItem(name: name, type: p.extension(path).toLowerCase()).iconPath;

    // "16 Mar 2026 · 2.4 MB".
    var subtitle = '';
    try {
      final stat = AppFileSystem.instance.statSync(path);
      subtitle =
          '${utils.formatModifiedTime(context, stat.modified)} · '
          '${utils.formatBytesDecimal(stat.size)}';
    } catch (_) {
      // Unreadable: no subtitle.
    }

    Widget item({
      required Key key,
      required Widget icon,
      required String label,
      required VoidCallback onTap,
    }) {
      return MechanixListTile(
        key: key,
        leadingWidgets: [icon],
        label: Text(label, style: theme.textTheme.titleMedium),
        gap: 12,
        onTap: () {
          close();
          onTap();
        },
      );
    }

    Widget divider() =>
        MechanixDivider(space: 1, thickness: 1, color: colorScheme.outline);

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              children: [
                ImageIcon(
                  AssetImage(icon),
                  size: 24,
                  color: colorScheme.onSurface,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MiddleEllipsisText(
                        name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          divider(),
          item(
            key: const ValueKey('recent_copy'),
            icon: const ImageIcon(AssetImage(FileIcons.copy), size: 24),
            label: l10n.copy,
            onTap: () => _copy(state.context),
          ),
          divider(),
          item(
            key: const ValueKey('recent_open_with'),
            icon: const Icon(Icons.open_in_new, size: 24),
            label: l10n.openWith,
            onTap: () => _openWith(l10n),
          ),
          divider(),
          item(
            key: const ValueKey('recent_info'),
            icon: const ImageIcon(AssetImage(FileIcons.info), size: 24),
            label: l10n.fileInfo,
            onTap: () => showFileDetailsSheet(state.context, path),
          ),
          item(
            key: const ValueKey('recent_remove'),
            icon: const ImageIcon(AssetImage(FileIcons.delete), size: 24),
            label: l10n.removeFromRecent,
            onTap:
                () => state.context.read<RecentFilesBloc>().add(
                  RemoveFromRecentFiles(path),
                ),
          ),
        ],
      ),
    );
  }

  /// Same as the explorer's Copy: pasted from a folder's menu (⋮ → Paste).
  void _copy(BuildContext context) {
    context.read<FilesBloc>().add(StartCopyMode([path]));
    showAppSnackbar(context, AppLocalizations.of(context)!.readyToPaste(1));
  }

  /// The portal's app chooser; if no other app can, the in-app preview.
  Future<void> _openWith(AppLocalizations l10n) async {
    final result = await OpenWithService.openWith(path);
    if (result != OpenWithResult.failed || !state.mounted) return;
    if (hasInAppPreview(path)) {
      await handleTap(state.context, path, state);
    } else {
      showAppSnackbar(state.context, l10n.cannotOpenFile);
    }
  }
}
