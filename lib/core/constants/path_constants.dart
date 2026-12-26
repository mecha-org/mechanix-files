import 'dart:io';

import 'package:mechanix_files/features/trash/services/trash_locations.dart';
import 'package:mechanix_files/features/trash/services/trash_system.dart';

class AppPaths {
  static String homeDir = Platform.environment['HOME'] ?? '/home/mecha';
  static String downloadsDir =
      '${Platform.environment['HOME'] ?? '/home/mecha'}/Downloads';
  static String documentsDir =
      '${Platform.environment['HOME'] ?? '/home/mecha'}/Documents';

  static String videosDir =
      '${Platform.environment['HOME'] ?? '/home/mecha'}/Videos';
  static String picturesDir =
      '${Platform.environment['HOME'] ?? '/home/mecha'}/Pictures';
  static String musicDir =
      '${Platform.environment['HOME'] ?? '/home/mecha'}/Music';

  /// Where the home trash keeps trashed items (`$XDG_DATA_HOME/Trash/files`).
  static String get trashFilesDir =>
      TrashLocations.homeOf(LocalTrashSystem()).filesDir;

  /// Virtual recent page (not filesystem path)
  static const String recentDir = '/recent';

  /// PDFium native library
  static const String pdfiumModulePath = '/usr/lib64/libpdfium.so';
}
