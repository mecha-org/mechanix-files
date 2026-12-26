import 'dart:async';
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:mechanix_files/core/constants/errno.dart';
import 'package:mechanix_files/core/services/open_with_service.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/error_sheet.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_extractor.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/previews/presentation/audio.dart';
import 'package:mechanix_files/features/previews/presentation/code_preview.dart';
import 'package:mechanix_files/features/previews/presentation/docx_preview.dart';
import 'package:mechanix_files/features/previews/presentation/image.dart';
import 'package:mechanix_files/features/previews/presentation/pdf_preview.dart';
import 'package:mechanix_files/features/previews/presentation/preview_failure.dart';
import 'package:mechanix_files/features/previews/presentation/video.dart';
import 'package:mechanix_files/features/recents/blocs/recent_file_event.dart';
import 'package:mechanix_files/features/recents/blocs/recent_files_bloc.dart';
import 'package:mechanix_files/features/recents/presentation/recent_files.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

double textWidth(String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: ui.TextDirection.ltr,
  )..layout();

  return painter.width;
}

/// Whether the app has its own preview for the file at [path].
bool hasInAppPreview(String path) {
  final type = p.extension(path).toLowerCase();
  return textFileTypes.contains(type) ||
      audioFileTypes.contains(type) ||
      videoFileTypes.contains(type) ||
      imageFileTypes.contains(type) ||
      type == '.pdf' ||
      docxFileTypes.contains(type);
}

/// Opens a tapped file: in its default app if it has one (portal OpenFile,
/// `ask: false`), else in the app's own preview, else the "unsupported"
/// sheet. An unreadable file shows the "no permission" sheet.
Future<void> handleFileTap(
  BuildContext context,
  io.FileSystemEntity file,
  String fullPath,
  bool isSelectionMode,
  FileExplorerPageState? state,
  FileManagerController controller, {
  bool tryDefaultApp = true,
}) async {
  final fileType = p.extension(fullPath).toLowerCase();

  if (isSelectionMode) {
    state?.toggleSelection(fullPath);
    return;
  }

  if (!await canOpenFile(context, fullPath) || !context.mounted) return;

  // Zips open the extract sheet.
  if (state != null && ZipExtractor.isZip(fullPath)) {
    await state.handleZipTap(fullPath);
    return;
  }

  // Default (or last chosen) app, without the app chooser.
  if (tryDefaultApp && await OpenWithService.openDefault(fullPath)) {
    if (context.mounted) {
      context.read<RecentFilesBloc>().add(AddToRecentFiles(fullPath));
    }
    return;
  }
  if (!context.mounted) return;

  // Determine supported type
  final isText = textFileTypes.contains(fileType);
  final isAudio = audioFileTypes.contains(fileType);
  final isVideo = videoFileTypes.contains(fileType);
  final isImage = imageFileTypes.contains(fileType);
  final isPdf = fileType == '.pdf';
  final isDocx = docxFileTypes.contains(fileType);

  final isSupported =
      isText || isAudio || isVideo || isImage || isPdf || isDocx;

  if (isSupported) {
    // Add to recent once (only for supported types)
    context.read<RecentFilesBloc>().add(AddToRecentFiles(fullPath));
  } else {
    await showUnsupportedFileSheet(context, fullPath);
    return;
  }

  if (isText) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) =>
            CodePreview(rootContext: context, filePath: fullPath, state: state),
      ),
    );
    return;
  }

  if (isAudio) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) => AudioPreview(filePath: fullPath, state: state),
      ),
    );
    return;
  }

  if (isVideo) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) => VideoPreview(
          filePath: fullPath,
          rootContext: context,
          state: state,
        ),
      ),
    );
    return;
  }

  if (isPdf) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) =>
            PdfPreview(rootContext: context, filePath: fullPath, state: state),
      ),
    );
    return;
  }

  if (isDocx) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) =>
            DocxPreview(rootContext: context, filePath: fullPath, state: state),
      ),
    );
    return;
  }

  if (isImage) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) => ImagePreview(imagePath: fullPath, state: state),
      ),
    );
    return;
  }
}

/// Opens a file from Recent in the app's own preview.
Future<void> handleTap(
  BuildContext context,
  String fullPath,
  RecentFilesExplorerPageState? state,
) async {
  if (!await canOpenFile(context, fullPath) || !context.mounted) return;
  final fileType = p.extension(fullPath).toLowerCase();

  // Determine supported type
  final isText = textFileTypes.contains(fileType);
  final isAudio = audioFileTypes.contains(fileType);
  final isVideo = videoFileTypes.contains(fileType);
  final isImage = imageFileTypes.contains(fileType);
  final isPdf = fileType == '.pdf';
  final isDocx = docxFileTypes.contains(fileType);

  final isSupported =
      isText || isAudio || isVideo || isImage || isPdf || isDocx;

  if (isSupported) {
    // Add to recent once (only for supported types)
    context.read<RecentFilesBloc>().add(AddToRecentFiles(fullPath));
  } else {
    await showUnsupportedFileSheet(context, fullPath);
    return;
  }
  if (isText) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) => CodePreview(rootContext: context, filePath: fullPath),
      ),
    );
    return;
  }

  if (isAudio) {
    unawaited(
      openPreview(context, fullPath, (_) => AudioPreview(filePath: fullPath)),
    );
    return;
  }

  if (isVideo) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) => VideoPreview(filePath: fullPath, rootContext: context),
      ),
    );
    return;
  }

  if (isPdf) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) => PdfPreview(rootContext: context, filePath: fullPath),
      ),
    );
    return;
  }

  if (isDocx) {
    unawaited(
      openPreview(
        context,
        fullPath,
        (_) => DocxPreview(rootContext: context, filePath: fullPath),
      ),
    );
    return;
  }

  if (isImage) {
    unawaited(
      openPreview(context, fullPath, (_) => ImagePreview(imagePath: fullPath)),
    );
    return;
  }
}

/// False, after the no-permission sheet, if [path] can't be read; other
/// errors are left to the preview.
Future<bool> canOpenFile(BuildContext context, String path) async {
  // Opening a file on a phone goes over USB: its app reports this instead.
  if (await isOnSlowMount(path)) return true;
  try {
    final file = await AppFileSystem.instance.file(path).open();
    await file.close();
    return true;
  } on io.FileSystemException catch (e) {
    final code = e.osError?.errorCode;
    if (code != Errno.accessDenied && code != Errno.notPermitted) return true;
    if (context.mounted) {
      final l10n = AppLocalizations.of(context)!;
      await showErrorSheet(
        context,
        icon: ErrorSheetIcon.lock,
        title: l10n.cantOpenNamed(p.basename(path)),
        message: l10n.noPermissionMessage,
      );
    }
    return false;
  }
}

/// "Can't open x · Unsupported file type.", with OPEN WITH.
Future<void> showUnsupportedFileSheet(BuildContext context, String path) async {
  final l10n = AppLocalizations.of(context)!;
  final openWith = await showErrorSheet(
    context,
    icon: ErrorSheetIcon.error,
    title: l10n.cantOpenNamed(p.basename(path)),
    message: l10n.unsupportedFileTypeErrorMessage,
    actionLabel: l10n.openWith,
  );
  if (!openWith) return;
  final result = await OpenWithService.openWith(path);
  if (result == OpenWithResult.failed && context.mounted) {
    showAppSnackbar(context, l10n.cannotOpenFile);
  }
}
