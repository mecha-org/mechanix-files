import 'package:flutter/material.dart';
import 'package:mechanix_files/core/services/open_with_service.dart';
import 'package:mechanix_files/core/utils/error_sheet.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

/// How a preview ended, for the screen that opened it.
enum PreviewResult { damaged }

/// Opens the preview built by [builder], in place of the current screen
/// if [replace]; if it can't load [path], the damaged-file sheet shows once
/// it has closed.
Future<void> openPreview(
  BuildContext context,
  String path,
  WidgetBuilder builder, {
  bool replace = false,
}) async {
  // The navigator outlives the tapped item, which a reload can rebuild.
  final navigator = Navigator.of(context);
  final route = MaterialPageRoute<PreviewResult>(builder: builder);
  final result =
      await (replace
          ? navigator.pushReplacement<PreviewResult, PreviewResult>(route)
          : navigator.push(route));
  if (result == PreviewResult.damaged && navigator.mounted) {
    await showDamagedFileSheet(navigator.context, path);
  }
}

/// Closes the preview at [context] as damaged, for [openPreview]. Runs
/// after the frame, so it's safe from build; a second report is ignored.
void reportDamaged(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    // A menu opened from the preview closes with it.
    Navigator.of(context)
      ..popUntil((top) => top == route)
      ..pop(PreviewResult.damaged);
  });
}

/// "Can't open x · File may be damaged.", with OPEN WITH.
Future<void> showDamagedFileSheet(BuildContext context, String path) async {
  final l10n = AppLocalizations.of(context)!;
  final openWith = await showErrorSheet(
    context,
    icon: ErrorSheetIcon.error,
    title: l10n.cantOpenNamed(p.basename(path)),
    message: l10n.fileMayBeDamaged,
    actionLabel: l10n.openWith,
  );
  if (!openWith) return;
  final result = await OpenWithService.openWith(path);
  if (result == OpenWithResult.failed && context.mounted) {
    showAppSnackbar(context, l10n.cannotOpenFile);
  }
}
