import 'dart:async';
import 'dart:io' as io;
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:path/path.dart' as p;

/// Contents of a zip, read without unpacking.
class ZipSummary {
  /// Top-level names, in zip order.
  final List<String> topLevelNames;

  /// Top-level names that are folders.
  final Set<String> topLevelFolders;

  /// Bytes once unpacked.
  final int uncompressedSize;

  const ZipSummary({
    required this.topLevelNames,
    required this.topLevelFolders,
    required this.uncompressedSize,
  });

  int get itemCount => topLevelNames.length;
}

/// Extraction was cancelled.
class ExtractCancelled implements Exception {
  const ExtractCancelled();
}

/// The zip is password-protected.
class ZipPasswordProtected implements Exception {
  const ZipPasswordProtected();
}

/// The zip is empty.
class ZipEmpty implements Exception {
  const ZipEmpty();
}

/// The zip couldn't be extracted.
class ExtractFailed implements Exception {
  final String message;

  /// The file that failed, when known: the zip or an extracted item.
  final String? path;

  const ExtractFailed(this.message, {this.path});

  @override
  String toString() => 'ExtractFailed: $message';
}

/// Unpacks .zip files on a background isolate.
class ZipExtractor {
  ZipExtractor._();

  static bool isZip(String path) => p.extension(path).toLowerCase() == '.zip';

  /// Reads what [zipPath] holds.
  static Future<ZipSummary> inspect(String zipPath) async {
    try {
      return await Isolate.run(() => _inspectSync(zipPath));
    } on ArchivePasswordException {
      throw const ZipPasswordProtected();
    } on io.FileSystemException catch (e) {
      throw ExtractFailed(e.toString(), path: e.path);
    } catch (e) {
      throw ExtractFailed(e.toString());
    }
  }

  /// Unpacks [zipPath] into a new folder named after it; returns the folder.
  /// A zip holding only a folder of its own name isn't wrapped again.
  static Future<String> extractHere(
    String zipPath, {
    CopyProgress? progress,
    ZipSummary? summary,
  }) async {
    final parent = p.dirname(zipPath);
    final stem = p.basenameWithoutExtension(zipPath);
    summary ??= await inspect(zipPath);
    if (summary.itemCount == 0) throw const ZipEmpty();

    final alreadyWrapped =
        summary.itemCount == 1 &&
        summary.topLevelNames.single == stem &&
        summary.topLevelFolders.contains(stem);

    if (alreadyWrapped) {
      final created = await _extract(
        zipPath,
        parent,
        summary: summary,
        progress: progress,
      );
      return created.single;
    }

    final folder = uniquePath(parent, stem);
    await io.Directory(folder).create();
    try {
      await _extract(zipPath, folder, summary: summary, progress: progress);
    } catch (_) {
      await _delete(folder);
      rethrow;
    }
    return folder;
  }

  /// Unpacks [zipPath] into [destination], renaming clashes to "name (1)".
  /// Returns the created top-level paths.
  static Future<List<String>> extractTo(
    String zipPath,
    String destination, {
    CopyProgress? progress,
    ZipSummary? summary,
  }) async {
    summary ??= await inspect(zipPath);
    if (summary.itemCount == 0) throw const ZipEmpty();
    return _extract(zipPath, destination, summary: summary, progress: progress);
  }

  /// [name] in [dir], or "name (1)", "name (2)"… if taken.
  static String uniquePath(
    String dir,
    String name, {
    Set<String> reserved = const {},
  }) {
    final ext = p.extension(name);
    final base = ext.isEmpty ? name : p.basenameWithoutExtension(name);
    var candidate = p.join(dir, name);
    var counter = 1;
    while (reserved.contains(candidate) ||
        io.FileSystemEntity.typeSync(candidate, followLinks: false) !=
            io.FileSystemEntityType.notFound) {
      candidate = p.join(dir, '$base ($counter)$ext');
      counter++;
    }
    return candidate;
  }

  static Future<List<String>> _extract(
    String zipPath,
    String destination, {
    required ZipSummary summary,
    CopyProgress? progress,
  }) async {
    // Reserve names first so a cancel knows what to remove.
    final renames = <String, String>{};
    final taken = <String>{};
    for (final name in summary.topLevelNames) {
      final target = uniquePath(destination, name, reserved: taken);
      taken.add(target);
      renames[name] = p.basename(target);
    }
    final created = [
      for (final name in summary.topLevelNames)
        p.join(destination, renames[name]!),
    ];

    // One port keeps progress, errors and exit in order.
    final messages = ReceivePort();
    final done = Completer<void>();
    final exited = Completer<void>();
    Object? failure;

    final isolate = await Isolate.spawn(
      _extractWorker,
      _ExtractJob(
        sendPort: messages.sendPort,
        zipPath: zipPath,
        destination: destination,
        renames: renames,
        totalBytes: summary.uncompressedSize,
      ),
      onError: messages.sendPort,
      onExit: messages.sendPort,
    );

    void finish([Object? error]) {
      if (done.isCompleted) return;
      failure ??= error;
      done.complete();
    }

    messages.listen((message) {
      if (message is _Progress) {
        progress?.report(message.done, message.total);
      } else if (message is _Done) {
        finish();
      } else if (message is _Failed) {
        finish(
          message.passwordProtected
              ? const ZipPasswordProtected()
              : ExtractFailed(message.message, path: message.path),
        );
      } else if (message is List) {
        // Uncaught worker error: [error, stack].
        finish(ExtractFailed('${message.first}'));
      } else if (message == null) {
        // Worker exited.
        if (!exited.isCompleted) exited.complete();
        finish(const ExtractFailed('Extraction stopped'));
      }
    });

    // Poll for CANCEL.
    final cancelWatch = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (progress?.isCancelled ?? false) {
        isolate.kill(priority: Isolate.immediate);
        finish(const ExtractCancelled());
      }
    });

    await done.future;
    cancelWatch.cancel();

    if (failure != null) {
      // Wait for the killed worker to stop before cleaning up.
      await exited.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
    }
    messages.close();

    if (failure != null) {
      for (final path in created) {
        await _delete(path);
      }
      throw failure!;
    }
    return created;
  }

  static Future<void> _delete(String path) async {
    try {
      final type = io.FileSystemEntity.typeSync(path, followLinks: false);
      if (type == io.FileSystemEntityType.directory) {
        await io.Directory(path).delete(recursive: true);
      } else if (type != io.FileSystemEntityType.notFound) {
        await io.File(path).delete();
      }
    } catch (_) {
      // Best effort.
    }
  }
}

/// [name] as a safe relative path; null if it escapes the destination or
/// is __MACOSX.
String? _safeRelative(String name) {
  final normalized = p.posix.normalize(name.replaceAll('\\', '/'));
  if (normalized == '.' ||
      normalized == '..' ||
      normalized.startsWith('/') ||
      normalized.startsWith('../') ||
      RegExp(r'^[a-zA-Z]:').hasMatch(normalized)) {
    return null;
  }
  final top = p.posix.split(normalized).first;
  if (top == '__MACOSX') return null;
  return normalized;
}

ZipSummary _inspectSync(String zipPath) {
  final input = InputFileStream(zipPath);
  try {
    final archive = ZipDecoder().decodeStream(input);
    final names = <String>{};
    final folders = <String>{};
    var size = 0;
    for (final entry in archive) {
      final rel = _safeRelative(entry.name);
      if (rel == null || entry.isSymbolicLink) continue;
      final segments = p.posix.split(rel);
      final top = segments.first;
      names.add(top);
      if (segments.length > 1 || !entry.isFile) folders.add(top);
      if (entry.isFile) size += entry.size;
    }
    return ZipSummary(
      topLevelNames: names.toList(),
      topLevelFolders: folders,
      uncompressedSize: size,
    );
  } finally {
    input.closeSync();
  }
}

class _ExtractJob {
  final SendPort sendPort;
  final String zipPath;
  final String destination;
  final Map<String, String> renames;
  final int totalBytes;

  const _ExtractJob({
    required this.sendPort,
    required this.zipPath,
    required this.destination,
    required this.renames,
    required this.totalBytes,
  });
}

class _Progress {
  final int done;
  final int total;

  const _Progress(this.done, this.total);
}

class _Done {
  const _Done();
}

class _Failed {
  final String message;
  final String? path;
  final bool passwordProtected;

  const _Failed(this.message, {this.path, this.passwordProtected = false});
}

/// Reports bytes written on each flush (~1 MB), for progress within a file.
class _CountingOutputStream extends OutputFileStream {
  final void Function(int written) onFlush;

  _CountingOutputStream(String path, this.onFlush)
    : super.withFileHandle(FileHandle(path, mode: FileAccess.write));

  @override
  void flush() {
    super.flush();
    onFlush(length);
  }
}

void _extractWorker(_ExtractJob job) {
  final send = job.sendPort;
  InputFileStream? input;
  try {
    input = InputFileStream(job.zipPath);
    final archive = ZipDecoder().decodeStream(input);
    var written = 0;
    var lastSent = 0;

    void report(int bytes) {
      // Throttle to ~256 KB.
      if (bytes - lastSent < 256 * 1024 && bytes < job.totalBytes) return;
      lastSent = bytes;
      send.send(_Progress(bytes, job.totalBytes));
    }

    // Executables by mode, chmod'ed at the end.
    final executables = <int, List<String>>{};

    for (final entry in archive) {
      final rel = _safeRelative(entry.name);
      if (rel == null || entry.isSymbolicLink) continue;

      final segments = p.posix.split(rel);
      segments[0] = job.renames[segments.first] ?? segments.first;
      final outPath = p.joinAll([job.destination, ...segments]);

      if (!entry.isFile) {
        io.Directory(outPath).createSync(recursive: true);
        continue;
      }

      io.Directory(p.dirname(outPath)).createSync(recursive: true);
      final before = written;
      final output = _CountingOutputStream(
        outPath,
        (bytes) => report(before + bytes),
      );
      try {
        entry.writeContent(output);
      } finally {
        output.closeSync();
      }
      try {
        io.File(outPath).setLastModifiedSync(
          DateTime.fromMillisecondsSinceEpoch(entry.lastModTime * 1000),
        );
      } catch (_) {
        // Keep the write time.
      }

      // Only executables need more than 0644; owner keeps read/write.
      final permissions = entry.unixPermissions;
      if (permissions & 0x49 != 0) {
        executables
            .putIfAbsent(permissions | 0x180, () => [])
            .add(outPath);
      }

      written += entry.size;
      report(written);
    }

    _applyPermissions(executables);
    send.send(_Progress(written, job.totalBytes));
    send.send(const _Done());
  } on ArchivePasswordException catch (e) {
    send.send(_Failed(e.message, passwordProtected: true));
  } on io.FileSystemException catch (e) {
    send.send(_Failed(e.toString(), path: e.path));
  } catch (e) {
    send.send(_Failed(e.toString()));
  } finally {
    input?.closeSync();
  }
}

/// Runs chmod on [byMode] (mode → paths) in batches; dart:io has no chmod.
void _applyPermissions(Map<int, List<String>> byMode) {
  for (final MapEntry(key: mode, value: paths) in byMode.entries) {
    final octal = mode.toRadixString(8);
    for (var i = 0; i < paths.length; i += 200) {
      final batch = paths.sublist(
        i,
        i + 200 > paths.length ? paths.length : i + 200,
      );
      try {
        io.Process.runSync('chmod', [octal, '--', ...batch]);
      } catch (_) {
        // Not supported here (e.g. vfat).
      }
    }
  }
}
