import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_compressor.dart';
import 'package:mechanix_files/features/files_explorer/data/zip_extractor.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('zip_compressor_test');
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  String path(String rel) => p.join(tmp.path, rel);

  File write(String rel, String content) =>
      File(path(rel))
        ..createSync(recursive: true)
        ..writeAsStringSync(content);

  /// Relative paths under [root] (dirs end with "/") mapped to file content.
  Map<String, String?> tree(String root) {
    final result = <String, String?>{};
    for (final e in Directory(root).listSync(recursive: true)) {
      final rel = p.relative(e.path, from: root);
      if (e is File) {
        result[rel] = e.readAsStringSync();
      } else if (e is Directory) {
        result['$rel/'] = null;
      }
    }
    return result;
  }

  List<String> entryNames(String zipPath) {
    final input = InputFileStream(zipPath);
    try {
      return [for (final f in ZipDecoder().decodeStream(input)) f.name];
    } finally {
      input.closeSync();
    }
  }

  group('naming', () {
    test('withZipExtension adds .zip once', () {
      expect(ZipCompressor.withZipExtension('Photos'), 'Photos.zip');
      expect(ZipCompressor.withZipExtension('Photos.zip'), 'Photos.zip');
      expect(ZipCompressor.withZipExtension('Photos.ZIP'), 'Photos.ZIP');
    });

    test('folder keeps its name, file drops its extension', () {
      Directory(path('src/Photos')).createSync(recursive: true);
      write('src/report.pdf', 'x');
      final dir = path('src');

      expect(
        ZipCompressor.suggestedName(
          [path('src/Photos')],
          dir,
          multipleName: 'Archive',
        ),
        'Photos.zip',
      );
      expect(
        ZipCompressor.suggestedName(
          [path('src/report.pdf')],
          dir,
          multipleName: 'Archive',
        ),
        'report.zip',
      );
    });

    test('several items use the multiple name; taken names get (1)', () {
      write('src/a.txt', 'a');
      write('src/b.txt', 'b');
      write('src/Archive.zip', 'old');
      final dir = path('src');

      expect(
        ZipCompressor.suggestedName(
          [path('src/a.txt'), path('src/b.txt')],
          dir,
          multipleName: 'Archive',
        ),
        'Archive (1).zip',
      );
    });

    test('commonParent is null for items in different folders', () {
      expect(
        ZipCompressor.commonParent(['/a/x', '/a/y']),
        '/a',
      );
      expect(ZipCompressor.commonParent(['/a/x', '/b/y']), isNull);
    });
  });

  group('compress', () {
    test('round-trips a folder through ZipExtractor', () async {
      write('src/Project/readme.md', '# Hello');
      write('src/Project/docs/ünïcode name.txt', 'unicode');
      write('src/Project/.hidden', 'secret');
      Directory(path('src/Project/empty')).createSync(recursive: true);

      final zipPath = await ZipCompressor.compress([
        path('src/Project'),
      ], path('src/Project.zip'));
      expect(zipPath, path('src/Project.zip'));

      Directory(path('out')).createSync();
      await ZipExtractor.extractTo(zipPath, path('out'));

      expect(tree(path('out/Project')), tree(path('src/Project')));
    });

    test('several items sit at the top of the zip', () async {
      write('src/a.txt', 'a');
      write('src/sub/b.txt', 'b');

      final zipPath = await ZipCompressor.compress([
        path('src/a.txt'),
        path('src/sub'),
      ], path('src/Archive.zip'));

      final names = entryNames(zipPath);
      expect(names, contains('a.txt'));
      expect(names.any((n) => n.startsWith('sub/')), isTrue);
      expect(names, contains('sub/b.txt'));
    });

    test('same names from different folders are made unique', () async {
      write('one/notes.txt', '1');
      write('two/notes.txt', '2');

      final zipPath = await ZipCompressor.compress([
        path('one/notes.txt'),
        path('two/notes.txt'),
      ], path('Archive.zip'));

      expect(entryNames(zipPath), ['notes.txt', 'notes (1).txt']);
    });

    test('keeps the executable bit', () async {
      final script = write('src/run.sh', '#!/bin/sh\necho hi\n');
      Process.runSync('chmod', ['755', script.path]);

      final zipPath = await ZipCompressor.compress([
        script.path,
      ], path('src/run.zip'));

      Directory(path('out')).createSync();
      await ZipExtractor.extractTo(zipPath, path('out'));
      final mode = File(path('out/run.sh')).statSync().mode;
      expect(mode & 0x49, isNot(0));
    });

    test('already-compressed files are not compressed again', () async {
      final jpeg = 'not really a jpeg ' * 100;
      write('src/photo.jpg', jpeg);
      write('src/text.txt', 'compressible ' * 100);

      final zipPath = await ZipCompressor.compress([
        path('src/photo.jpg'),
      ], path('src/photo.zip'));
      final textZip = await ZipCompressor.compress([
        path('src/text.txt'),
      ], path('src/text.zip'));

      // Level 0 keeps the photo's bytes as they are; level 6 would shrink
      // this repetitive content to a few dozen bytes.
      expect(File(zipPath).lengthSync(), greaterThan(jpeg.length));
      expect(File(textZip).lengthSync(), lessThan(400));

      final input = InputFileStream(zipPath);
      try {
        final photo = ZipDecoder().decodeStream(input).findFile('photo.jpg')!;
        expect(String.fromCharCodes(photo.readBytes()!), jpeg);
      } finally {
        input.closeSync();
      }
    });

    test('does not follow symlinks', () async {
      write('outside/big.txt', 'should not be zipped');
      Directory(path('src/dir')).createSync(recursive: true);
      Link(path('src/dir/link')).createSync(path('outside'));

      final zipPath = await ZipCompressor.compress([
        path('src/dir'),
      ], path('src/dir.zip'));

      final names = entryNames(zipPath);
      expect(names.any((n) => n.contains('big.txt')), isFalse);
    });

    test('a zip inside the folder being zipped does not include itself',
        () async {
      write('src/a.txt', 'a');

      final zipPath = await ZipCompressor.compress([
        path('src'),
      ], path('src/src.zip'));

      final names = entryNames(zipPath);
      expect(names.any((n) => n.endsWith('.part')), isFalse);
      expect(names, contains('src/a.txt'));
    });

    test('reports progress up to 100%', () async {
      write('src/big.bin', 'x' * (2 * 1024 * 1024));
      final progress = CopyProgress();
      final seen = <double>[];
      progress.fraction.addListener(() => seen.add(progress.fraction.value));

      await ZipCompressor.compress([
        path('src/big.bin'),
      ], path('src/big.zip'), progress: progress);

      expect(seen, isNotEmpty);
      expect(seen.last, 1.0);
      progress.dispose();
    });

    test('progress moves through a large already-compressed file', () async {
      // .mp4 is written without compression, in one read.
      write('src/video.mp4', 'v' * (8 * 1024 * 1024));
      final progress = CopyProgress();
      final seen = <double>[];
      progress.fraction.addListener(() => seen.add(progress.fraction.value));

      await ZipCompressor.compress([
        path('src/video.mp4'),
      ], path('src/video.zip'), progress: progress);

      expect(seen.where((f) => f > 0.1 && f < 0.4), isNotEmpty);
      expect(seen.where((f) => f > 0.6 && f < 0.9), isNotEmpty);
      expect(seen.last, 1.0);
      progress.dispose();
    });

    test('a name taken meanwhile gets (1)', () async {
      write('src/a.txt', 'a');
      write('src/a.zip', 'someone else');

      final zipPath = await ZipCompressor.compress([
        path('src/a.txt'),
      ], path('src/a.zip'));

      expect(zipPath, path('src/a (1).zip'));
      expect(File(path('src/a.zip')).readAsStringSync(), 'someone else');
    });

    test('an unreadable file fails, naming it, and leaves no zip', () async {
      if (Process.runSync('id', ['-u']).stdout.toString().trim() == '0') {
        markTestSkipped('root can read everything');
        return;
      }
      write('src/ok.txt', 'ok');
      final secret = write('src/secret.txt', 'no');
      Process.runSync('chmod', ['000', secret.path]);

      await expectLater(
        ZipCompressor.compress([
          path('src/ok.txt'),
          secret.path,
        ], path('src/Archive.zip')),
        throwsA(
          isA<CompressUnreadable>().having(
            (e) => e.path,
            'path',
            secret.path,
          ),
        ),
      );
      expect(
        Directory(path('src')).listSync().map((e) => p.basename(e.path)),
        unorderedEquals(['ok.txt', 'secret.txt']),
      );
      Process.runSync('chmod', ['644', secret.path]);
    });

    test('a cancelled job leaves nothing behind', () async {
      write('src/big.bin', 'x' * (1024 * 1024));
      final progress = CopyProgress()..cancel();

      await expectLater(
        ZipCompressor.compress([
          path('src/big.bin'),
        ], path('src/big.zip'), progress: progress),
        throwsA(isA<CompressCancelled>()),
      );
      expect(
        Directory(path('src')).listSync().map((e) => p.basename(e.path)),
        ['big.bin'],
      );
      progress.dispose();
    });
  });
}
