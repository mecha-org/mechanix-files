import 'dart:async';
import 'dart:io' as io;
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:mechanix_files/core/constants/errno.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_extractor.dart';
import 'package:path/path.dart' as p;

/// Compression was cancelled.
class CompressCancelled implements Exception {
  const CompressCancelled();
}

/// The disk filled up while writing the zip.
class CompressNoSpace implements Exception {
  const CompressNoSpace();
}

/// An item couldn't be read.
class CompressUnreadable implements Exception {
  final String path;

  const CompressUnreadable(this.path);

  @override
  String toString() => 'CompressUnreadable: $path';
}

/// The zip couldn't be created.
class CompressFailed implements Exception {
  final String message;

  const CompressFailed(this.message);

  @override
  String toString() => 'CompressFailed: $message';
}

/// Packs files and folders into a .zip on a background isolate.
class ZipCompressor {
  ZipCompressor._();

  static const zipExtension = '.zip';

  /// [name] with ".zip" added unless it already ends with it.
  static String withZipExtension(String name) =>
      name.toLowerCase().endsWith(zipExtension) ? name : '$name$zipExtension';

  /// The folder all [paths] are in, or null if they are in different folders.
  static String? commonParent(List<String> paths) {
    if (paths.isEmpty) return null;
    final parent = p.dirname(p.normalize(paths.first));
    for (final path in paths.skip(1)) {
      if (p.dirname(p.normalize(path)) != parent) return null;
    }
    return parent;
  }

  /// Free zip name in [dir]: "Photos.zip", "report.zip" for report.pdf, or
  /// "[multipleName].zip" for several items.
  static String suggestedName(
    List<String> paths,
    String dir, {
    required String multipleName,
  }) {
    String stem;
    if (paths.length == 1) {
      final path = p.normalize(paths.single);
      final isDir =
          io.FileSystemEntity.typeSync(path, followLinks: false) ==
          io.FileSystemEntityType.directory;
      stem = isDir ? p.basename(path) : p.basenameWithoutExtension(path);
      if (stem.isEmpty) stem = p.basename(path);
    } else {
      stem = multipleName;
    }
    return p.basename(ZipExtractor.uniquePath(dir, '$stem$zipExtension'));
  }

  /// Packs [paths] into [zipPath] and returns the path written ("name (1).zip"
  /// if taken meanwhile). Writes a hidden ".part" file, renamed when done.
  static Future<String> compress(
    List<String> paths,
    String zipPath, {
    CopyProgress? progress,
  }) async {
    if (progress?.isCancelled ?? false) throw const CompressCancelled();
    final dir = p.dirname(zipPath);
    final partPath = ZipExtractor.uniquePath(
      dir,
      '.${p.basename(zipPath)}.part',
    );

    // One port keeps progress, errors and exit in order.
    final messages = ReceivePort();
    final done = Completer<void>();
    final exited = Completer<void>();
    Object? failure;

    final isolate = await Isolate.spawn(
      _compressWorker,
      _CompressJob(
        sendPort: messages.sendPort,
        sources: [for (final path in paths) p.normalize(path)],
        partPath: partPath,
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
        finish(switch (message.kind) {
          _FailKind.noSpace => const CompressNoSpace(),
          _FailKind.unreadable => CompressUnreadable(message.path ?? ''),
          _FailKind.other => CompressFailed(message.message),
        });
      } else if (message is List) {
        // Uncaught worker error: [error, stack].
        finish(CompressFailed('${message.first}'));
      } else if (message == null) {
        // Worker exited.
        if (!exited.isCompleted) exited.complete();
        finish(const CompressFailed('Compression stopped'));
      }
    });

    // Poll for CANCEL.
    final cancelWatch = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (progress?.isCancelled ?? false) {
        isolate.kill(priority: Isolate.immediate);
        finish(const CompressCancelled());
      }
    });

    await done.future;
    cancelWatch.cancel();

    if (failure != null) {
      // Wait for the killed worker to stop before cleaning up.
      await exited.future.timeout(const Duration(seconds: 5), onTimeout: () {});
    }
    messages.close();

    if (failure != null) {
      await _deleteQuietly(partPath);
      throw failure!;
    }

    // Another app may have taken the name meanwhile.
    final target =
        io.FileSystemEntity.typeSync(zipPath, followLinks: false) ==
                io.FileSystemEntityType.notFound
            ? zipPath
            : ZipExtractor.uniquePath(dir, p.basename(zipPath));
    try {
      await io.File(partPath).rename(target);
    } catch (e) {
      await _deleteQuietly(partPath);
      throw CompressFailed(e.toString());
    }
    return target;
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      await io.File(path).delete();
    } catch (_) {
      // Best effort.
    }
  }
}

enum _Kind { file, directory, link }

/// One entry to write.
class _Item {
  final String path;
  final String name;
  final _Kind kind;
  final int size;

  const _Item(this.path, this.name, this.kind, this.size);
}

class _CompressJob {
  final SendPort sendPort;
  final List<String> sources;
  final String partPath;

  const _CompressJob({
    required this.sendPort,
    required this.sources,
    required this.partPath,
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

enum _FailKind { noSpace, unreadable, other }

class _Failed {
  final _FailKind kind;
  final String message;
  final String? path;

  const _Failed(this.kind, this.message, {this.path});
}

/// Thrown inside the worker for an item that can't be read.
class _Unreadable implements Exception {
  final String path;

  const _Unreadable(this.path);
}

/// Reports bytes read, for progress within a file.
class _CountingInputStream extends InputFileStream {
  final void Function(int bytes) onRead;

  _CountingInputStream(String path, this.onRead)
    : super.withFileBuffer(FileBuffer(FileHandle(path)));

  @override
  InputStream readBytes(int count) {
    final bytes = super.readBytes(count);
    if (bytes.length > 0) onRead(bytes.length);
    return bytes;
  }

  @override
  int readInto(Uint8List into, int at, int count) {
    final got = super.readInto(into, at, count);
    if (got > 0) onRead(got);
    return got;
  }
}

/// Already-compressed formats, written at deflate level 0: recompressing
/// saves nothing. Level 0, not "stored", which archive reads twice.
const _precompressedExtensions = {
  // Archives
  '.zip', '.gz', '.tgz', '.bz2', '.xz', '.zst', '.7z', '.rar', '.jar',
  '.apk', '.deb', '.rpm',
  // Images
  '.jpg', '.jpeg', '.png', '.gif', '.webp', '.heic', '.heif', '.avif',
  // Audio and video
  '.mp3', '.m4a', '.aac', '.ogg', '.oga', '.opus', '.flac', '.mp4', '.m4v',
  '.mkv', '.webm', '.mov', '.avi',
  // Documents that are zips or compressed inside
  '.pdf', '.docx', '.xlsx', '.pptx', '.odt', '.ods', '.odp', '.epub',
};

/// Whether [path] is already compressed; see [_precompressedExtensions].
bool _isPrecompressed(String path) =>
    _precompressedExtensions.contains(p.extension(path).toLowerCase());

/// Lists every entry under [sources], top-level names made unique.
List<_Item> _collect(List<String> sources, String skipPath) {
  final items = <_Item>[];
  final topNames = <String>{};

  String uniqueTop(String name) {
    if (topNames.add(name)) return name;
    final ext = p.extension(name);
    final base = ext.isEmpty ? name : p.basenameWithoutExtension(name);
    var counter = 1;
    while (!topNames.add('$base ($counter)$ext')) {
      counter++;
    }
    return '$base ($counter)$ext';
  }

  void add(String path, String name) {
    if (path == skipPath) return;
    final type = io.FileSystemEntity.typeSync(path, followLinks: false);
    switch (type) {
      case io.FileSystemEntityType.link:
        items.add(_Item(path, name, _Kind.link, 0));
      case io.FileSystemEntityType.file:
        final int size;
        try {
          size = io.File(path).lengthSync();
        } on io.FileSystemException {
          throw _Unreadable(path);
        }
        items.add(_Item(path, name, _Kind.file, size));
      case io.FileSystemEntityType.directory:
        items.add(_Item(path, name, _Kind.directory, 0));
        final List<io.FileSystemEntity> children;
        try {
          children = io.Directory(path).listSync(followLinks: false);
        } on io.FileSystemException {
          throw _Unreadable(path);
        }
        children.sort((a, b) => a.path.compareTo(b.path));
        for (final child in children) {
          add(child.path, '$name/${p.basename(child.path)}');
        }
      default:
        // Pipes, sockets, devices: reading could block.
        break;
    }
  }

  for (final source in sources) {
    add(source, uniqueTop(p.basename(source)));
  }
  return items;
}

void _compressWorker(_CompressJob job) {
  final send = job.sendPort;
  OutputFileStream? output;
  try {
    final List<_Item> items;
    try {
      items = _collect(job.sources, job.partPath);
    } on _Unreadable catch (e) {
      send.send(_Failed(_FailKind.unreadable, 'unreadable', path: e.path));
      return;
    }

    // Progress counts bytes read.
    final total = items.fold<int>(0, (sum, item) => sum + item.size);
    var written = 0;
    var lastSent = 0;

    void report(int bytes) {
      // Throttle to ~256 KB.
      if (bytes - lastSent < 256 * 1024 && bytes < total) return;
      lastSent = bytes;
      send.send(_Progress(bytes, total));
    }

    output = OutputFileStream(job.partPath);
    final encoder = ZipEncoder(streamed: true);
    encoder.startEncode(output, level: DeflateLevel.defaultCompression);

    for (final item in items) {
      switch (item.kind) {
        case _Kind.directory:
          final entry = ArchiveFile.directory(item.name);
          try {
            final stat = io.FileStat.statSync(item.path);
            entry.mode = stat.mode;
            entry.lastModTime = stat.modified.millisecondsSinceEpoch ~/ 1000;
          } catch (_) {
            // Keep the defaults.
          }
          encoder.add(entry);

        case _Kind.link:
          final String target;
          try {
            target = io.Link(item.path).targetSync();
          } on io.FileSystemException {
            throw _Unreadable(item.path);
          }
          final entry = ArchiveFile.symlink(item.name, target)..mode = 0x1ff;
          encoder.add(entry);

        case _Kind.file:
          final before = written;
          final work = item.size;
          var read = 0;
          final _CountingInputStream input;
          final io.FileStat stat;
          try {
            stat = io.FileStat.statSync(item.path);
            input = _CountingInputStream(item.path, (bytes) {
              read += bytes;
              final at = before + (read > work ? work : read);
              if (at > written) {
                written = at;
                report(written);
              }
            });
          } on io.FileSystemException {
            throw _Unreadable(item.path);
          }
          try {
            final entry =
                ArchiveFile.stream(item.name, input)
                  ..mode = stat.mode
                  ..lastModTime = stat.modified.millisecondsSinceEpoch ~/ 1000;
            encoder.add(entry, level: _isPrecompressed(item.path) ? 0 : null);
          } finally {
            input.closeSync();
          }
          written = before + work;
          report(written);
      }
    }

    encoder.endEncode();
    output.closeSync();
    output = null;
    send.send(_Progress(total, total));
    send.send(const _Done());
  } on _Unreadable catch (e) {
    send.send(_Failed(_FailKind.unreadable, 'unreadable', path: e.path));
  } on io.FileSystemException catch (e) {
    if (e.osError?.errorCode == Errno.noSpace) {
      send.send(_Failed(_FailKind.noSpace, e.toString()));
    } else if (e.path != null && e.path != job.partPath) {
      send.send(_Failed(_FailKind.unreadable, e.toString(), path: e.path));
    } else {
      send.send(_Failed(_FailKind.other, e.toString()));
    }
  } catch (e) {
    send.send(_Failed(_FailKind.other, e.toString()));
  } finally {
    try {
      output?.closeSync();
    } catch (_) {
      // Already failing.
    }
  }
}
