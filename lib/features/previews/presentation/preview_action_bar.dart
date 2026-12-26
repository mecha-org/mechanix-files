import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_event.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Preview app bar: back, file name, copy and info.
PreferredSizeWidget buildPreviewAppBar({
  required BuildContext context,
  required String path,
  required BuildContext rootContext,
  FileExplorerPageState? state,
  Color? backgroundColor,
}) {
  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;

  return MechanixAppBar.small(
    automaticallyImplyLeading: false,
    backgroundColor: backgroundColor ?? Colors.transparent,
    leading: MechanixIconButton.standard(
      key: const ValueKey('preview_back_button'),
      icon: ImageIcon(
        const AssetImage(FileIcons.back),
        color: colorScheme.onSurface,
      ),
      onPressed: () => Navigator.pop(context),
    ),
    title: Text(
      p.basename(path),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleLarge?.copyWith(color: colorScheme.onSurface),
    ),
    actions: [
      /// COPY
      MechanixIconButton.standard(
        key: const ValueKey('preview_copy_button'),
        type: IconButtonType.rounded,
        icon: ImageIcon(
          const AssetImage(FileIcons.copy),
          color: colorScheme.onSurface,
        ),
        // Like Copy elsewhere: onto the clipboard, pasted from a folder's
        // menu (⋮ → Paste). The preview stays open.
        onPressed: () {
          rootContext.read<FilesBloc>().add(StartCopyMode([path]));
          state?.clearSelection();
          state?.modeNotifier.value = ExplorerMode.browsing;
          showAppSnackbar(
            context,
            AppLocalizations.of(context)!.readyToPaste(1),
          );
        },
      ),

      /// INFO
      MechanixIconButton.standard(
        key: const ValueKey('preview_info_button'),
        type: IconButtonType.rounded,
        icon: ImageIcon(
          const AssetImage(FileIcons.info),
          color: colorScheme.onSurface,
        ),
        onPressed: () => showFileDetailsSheet(rootContext, path),
      ),
    ],
  );
}
