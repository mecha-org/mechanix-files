import 'package:flutter/material.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/core/utils/error_sheet.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/trash/presentation/trash.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';

/// "Not enough space · Needs 1.2 GB · 340 MB free", with a usage bar and
/// OPEN TRASH. Without [needed], only the free space.
Future<void> showNotEnoughSpaceSheet(
  BuildContext context, {
  required String destination,
  int? needed,
  StorageSpace? space,
  VoidCallback? onTrashClosed,
}) async {
  space ??= await storageSpaceOf(destination);
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context)!;
  final free = formatBytesDecimal(space?.free ?? 0);

  final openTrash = await showErrorSheet(
    context,
    title: l10n.notEnoughSpace,
    message:
        needed == null
            ? l10n.spaceFree(free)
            : l10n.spaceNeededFree(formatBytesDecimal(needed), free),
    usage: space?.usage,
    actionLabel: l10n.openTrash,
  );
  if (!openTrash || !context.mounted) return;

  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const TrashPage()),
  );
  onTrashClosed?.call();
}

/// Padlock sheet, e.g. "Can't copy here · You don't have permission."
Future<void> showNotAllowedSheet(BuildContext context, {required String title}) {
  return showErrorSheet(
    context,
    icon: ErrorSheetIcon.lock,
    title: title,
    message: AppLocalizations.of(context)!.noPermissionMessage,
  );
}
