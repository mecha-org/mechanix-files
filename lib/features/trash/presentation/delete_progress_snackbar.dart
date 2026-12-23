import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/trash/data/models/delete_progress.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:widgets/widgets.dart';

/// Runs [job] with a "[label] · N of M" snackbar and CANCEL, after 300 ms.
Future<T> runWithDeleteProgress<T>(
  BuildContext context, {
  required String Function(int done, int total) label,
  required Future<T> Function(DeleteProgress progress) job,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final progress = DeleteProgress();
  String text() {
    final count = progress.count.value;
    return label(count.done, count.total);
  }

  final labelText = ValueNotifier(text());
  void updateLabel() => labelText.value = text();
  progress.count.addListener(updateLabel);

  MechanixSnackbarController? bar;
  final showTimer = Timer(const Duration(milliseconds: 300), () {
    if (!context.mounted) return;
    bar = showProgressSnackbar(
      context,
      labelText,
      actionLabel: l10n.cancel.toUpperCase(),
      onAction: progress.cancel,
    );
  });

  try {
    return await job(progress);
  } finally {
    showTimer.cancel();
    bar?.close();
    progress.count.removeListener(updateLabel);
    progress.dispose();
    labelText.dispose();
  }
}

/// "N items deleted permanently", or "Couldn't delete N" if any failed. A
/// null [result] (the delete threw) counts all [count] items as failed.
void showDeleteResult(
  BuildContext context,
  DeleteResult? result, {
  required int count,
}) {
  final l10n = AppLocalizations.of(context)!;
  if (result == null || result.failed.isNotEmpty) {
    showAppSnackbar(
      context,
      l10n.itemsNotDeleted(result?.failed.length ?? count),
    );
  } else if (result.deleted.isNotEmpty) {
    showAppSnackbar(context, l10n.itemsDeleted(result.deleted.length));
  }
}
