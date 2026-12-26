import 'dart:io' as io;

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:file/memory.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';
import 'package:mechanix_files/features/files_explorer/data/models/copy_progress.dart';
import 'package:mechanix_files/features/files_explorer/data/models/file_operation_error.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/files_explorer/data/repositories/file_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

/// Storages as a test sets them: read-only folders, mount points, space.
class FakeStorageProbe extends StorageProbe {
  final Set<String> readOnly;
  final Map<String, String> storageOfFolder;
  final StorageSpace? space;

  const FakeStorageProbe({
    this.readOnly = const {},
    this.storageOfFolder = const {},
    this.space,
  });

  @override
  Future<StorageSpace?> spaceOf(String path) async => space;

  @override
  Future<List<String?>> storagesOf(List<String> paths) async => [
    for (final path in paths) storageOfFolder[path] ?? '/',
  ];

  @override
  bool canWrite(String path) => !readOnly.contains(path);
}

void main() {
  late MemoryFileSystem fs;
  late FileRepositoryImpl repo;

  setUp(() {
    fs = MemoryFileSystem();
    repo = FileRepositoryImpl(fs: fs);
  });

  group('FileRepositoryImpl', () {
    test('createFolder creates directory', () async {
      fs.directory('/root').createSync(recursive: true);

      await repo.createFolder('/root', 'test');

      expect(fs.directory('/root/test').existsSync(), true);
    });

    test('getPaginatedFileSystemList returns paginated items', () async {
      for (int i = 0; i < 10; i++) {
        fs.file('/root/file$i.txt').createSync(recursive: true);
      }

      final result = await repo.getPaginatedFileSystemList(
        path: '/root',
        page: 1,
        pageSize: 5,
      );

      expect(result.length, 5);
    });

    test('renameEntity renames file', () async {
      final file = fs.file('/root/file.txt')..createSync(recursive: true);

      await repo.renameEntity(file.path, 'renamed.txt');

      expect(fs.file('/root/renamed.txt').existsSync(), true);
    });

    test('renameEntity renames directory', () async {
      fs.directory('/root/test').createSync(recursive: true);

      await repo.renameEntity('/root/test', 'renamed');

      expect(fs.directory('/root/renamed').existsSync(), true);
    });

    test('copyEntities copies file', () async {
      fs.directory('/dest').createSync(recursive: true);

      final file =
          fs.file('/src/file.txt')
            ..createSync(recursive: true)
            ..writeAsStringSync('hello');

      await repo.copyEntities([file.path], '/dest');

      expect(fs.file('/dest/file.txt').existsSync(), true);
      expect(fs.file('/dest/file.txt').readAsStringSync(), 'hello');
    });

    test('copyEntities copies directory recursively', () async {
      fs.file('/src/folder/file.txt').createSync(recursive: true);

      fs.directory('/dest').createSync(recursive: true);

      await repo.copyEntities(['/src/folder'], '/dest');

      expect(fs.file('/dest/folder/file.txt').existsSync(), true);
    });

    test('copyEntities skips existing file when strategy is skip', () async {
      fs.directory('/dest').createSync(recursive: true);

      fs.file('/src/file.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('source');

      fs.file('/dest/file.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('destination');

      await repo.copyEntities(
        ['/src/file.txt'],
        '/dest',
        strategy: ConflictResolutionStrategy.skip,
      );

      expect(fs.file('/dest/file.txt').readAsStringSync(), 'destination');
    });

    test('moveEntities moves file', () async {
      final file =
          fs.file('/src/file.txt')
            ..createSync(recursive: true)
            ..writeAsStringSync('hello');

      fs.directory('/dest').createSync(recursive: true);

      await repo.moveEntities([file.path], '/dest');

      expect(fs.file('/dest/file.txt').existsSync(), true);
      expect(fs.file('/src/file.txt').existsSync(), false);
    });

    test('moveEntities skips existing file when strategy is skip', () async {
      fs.file('/src/file.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('source');

      fs.file('/dest/file.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('destination');

      await repo.moveEntities(
        ['/src/file.txt'],
        '/dest',
        strategy: ConflictResolutionStrategy.skip,
      );

      expect(fs.file('/src/file.txt').existsSync(), true);

      expect(fs.file('/dest/file.txt').readAsStringSync(), 'destination');
    });

    test('getFileDetails returns file stat', () async {
      final file = fs.file('/root/file.txt')..createSync(recursive: true);

      final stat = await repo.getFileDetails(file.path);

      expect(stat.type, FileSystemEntityType.file);
    });

    test('entityExists returns true for existing file', () async {
      fs.file('/file.txt').createSync();

      final exists = await repo.entityExists('/file.txt');

      expect(exists, true);
    });

    test('entityExists returns false for missing entity', () async {
      final exists = await repo.entityExists('/missing.txt');

      expect(exists, false);
    });

    test(
      'getPaginatedFileSystemList returns empty when directory does not exist',
      () async {
        final result = await repo.getPaginatedFileSystemList(path: '/invalid');

        expect(result, isEmpty);
      },
    );

    test(
      'copyEntities replaces existing file when strategy is replace',
      () async {
        fs.directory('/dest').createSync(recursive: true);

        fs.file('/src/file.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync('new content');

        fs.file('/dest/file.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync('old content');

        await repo.copyEntities(
          ['/src/file.txt'],
          '/dest',
          strategy: ConflictResolutionStrategy.replace,
        );

        expect(fs.file('/dest/file.txt').readAsStringSync(), 'new content');
      },
    );

    test(
      'copyEntities replaces existing directory when strategy is replace',
      () async {
        fs.file('/src/folder/new.txt').createSync(recursive: true);

        fs.file('/dest/folder/old.txt').createSync(recursive: true);

        await repo.copyEntities(
          ['/src/folder'],
          '/dest',
          strategy: ConflictResolutionStrategy.replace,
        );

        expect(fs.file('/dest/folder/new.txt').existsSync(), true);
        expect(fs.file('/dest/folder/old.txt').existsSync(), false);
      },
    );

    test('copyEntities handles nested directories recursively', () async {
      fs.file('/src/a/b/c/file.txt').createSync(recursive: true);

      fs.directory('/dest').createSync(recursive: true);

      await repo.copyEntities(['/src/a'], '/dest');

      expect(fs.file('/dest/a/b/c/file.txt').existsSync(), true);
    });

    test(
      'moveEntities replaces existing file when strategy is replace',
      () async {
        fs.file('/src/file.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync('source');

        fs.file('/dest/file.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync('destination');

        await repo.moveEntities(
          ['/src/file.txt'],
          '/dest',
          strategy: ConflictResolutionStrategy.replace,
        );

        expect(fs.file('/dest/file.txt').readAsStringSync(), 'source');
        expect(fs.file('/src/file.txt').existsSync(), false);
      },
    );

    test(
      'moveEntities replaces existing directory when strategy is replace',
      () async {
        fs.file('/src/folder/new.txt').createSync(recursive: true);

        fs.file('/dest/folder/old.txt').createSync(recursive: true);

        await repo.moveEntities(
          ['/src/folder'],
          '/dest',
          strategy: ConflictResolutionStrategy.replace,
        );

        expect(fs.file('/dest/folder/new.txt').existsSync(), true);
        expect(fs.file('/dest/folder/old.txt').existsSync(), false);
        expect(fs.directory('/src/folder').existsSync(), false);
      },
    );

    test('getFileDetails returns directory stat', () async {
      fs.directory('/root/test').createSync(recursive: true);

      final stat = await repo.getFileDetails('/root/test');

      expect(stat.type, FileSystemEntityType.directory);
    });

    test('entityExists returns true for existing directory', () async {
      fs.directory('/folder').createSync(recursive: true);

      final exists = await repo.entityExists('/folder');

      expect(exists, true);
    });

    test('createFolder does not fail if folder already exists', () async {
      fs.directory('/root/test').createSync(recursive: true);

      await repo.createFolder('/root', 'test');

      expect(fs.directory('/root/test').existsSync(), true);
    });
  });

  group('checkBeforeStart', () {
    late MemoryFileSystem fs;

    FileRepositoryImpl repoWith(FakeStorageProbe probe) =>
        FileRepositoryImpl(fs: fs, probe: probe);

    setUp(() {
      fs = MemoryFileSystem();
      fs.file('/home/video.mp4')
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(3000, 0));
      fs.directory('/usb').createSync();
    });

    test('a read-only destination stops it', () async {
      final error = await repoWith(
        const FakeStorageProbe(readOnly: {'/usb'}),
      ).checkBeforeStart(FileOperation.copy, ['/home/video.mp4'], '/usb');

      expect(error?.kind, FileErrorKind.noPermission);
      expect(error?.failedEnd, TransferEnd.destination);
    });

    test('a move from a read-only folder blames the source', () async {
      final error = await repoWith(
        const FakeStorageProbe(readOnly: {'/home'}),
      ).checkBeforeStart(FileOperation.move, ['/home/video.mp4'], '/usb');

      expect(error?.kind, FileErrorKind.noPermission);
      expect(error?.failedEnd, TransferEnd.source);
      expect(error?.path, '/home/video.mp4');
    });

    test('not enough room stops it, with the sizes', () async {
      final error = await repoWith(
        const FakeStorageProbe(space: StorageSpace(total: 10000, free: 1000)),
      ).checkBeforeStart(FileOperation.copy, ['/home/video.mp4'], '/usb');

      expect(error?.kind, FileErrorKind.noSpace);
      expect(error?.needed, 3000);
      expect(error?.space?.free, 1000);
    });

    test('enough room or unknown space lets it start', () async {
      expect(
        await repoWith(
          const FakeStorageProbe(space: StorageSpace(total: 10000, free: 5000)),
        ).checkBeforeStart(FileOperation.copy, ['/home/video.mp4'], '/usb'),
        isNull,
      );
      expect(
        await repoWith(
          const FakeStorageProbe(),
        ).checkBeforeStart(FileOperation.copy, ['/home/video.mp4'], '/usb'),
        isNull,
      );
    });

    test('a move within one storage needs no room', () async {
      final error = await repoWith(
        const FakeStorageProbe(space: StorageSpace(total: 10000, free: 0)),
      ).checkBeforeStart(FileOperation.move, ['/home/video.mp4'], '/usb');

      expect(error, isNull);
    });

    test('a move to another storage counts its size', () async {
      final error = await repoWith(
        const FakeStorageProbe(
          storageOfFolder: {'/usb': '/usb'},
          space: StorageSpace(total: 10000, free: 1000),
        ),
      ).checkBeforeStart(FileOperation.move, ['/home/video.mp4'], '/usb');

      expect(error?.kind, FileErrorKind.noSpace);
      expect(error?.needed, 3000);
    });
  });

  test('checkBeforeStart keeps the measured size for the progress bar', () async {
    final fs = MemoryFileSystem();
    fs.file('/home/video.mp4')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(3000, 0));
    fs.directory('/usb').createSync();
    final progress = CopyProgress();
    addTearDown(progress.dispose);

    // Unknown space still measures, for the progress bar.
    await FileRepositoryImpl(fs: fs, probe: const FakeStorageProbe())
        .checkBeforeStart(
          FileOperation.copy,
          ['/home/video.mp4'],
          '/usb',
          progress: progress,
        );

    expect(progress.totalBytes, 3000);
  });

  group('copy failures', () {
    late MemoryFileSystem fs;
    late FileRepositoryImpl repo;

    setUp(() {
      fs = MemoryFileSystem();
      repo = FileRepositoryImpl(fs: fs);
      fs.file('/home/a.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('hello');
    });

    Matcher onDestination() => isA<TransferException>().having(
      (e) => e.failedEnd,
      'failedEnd',
      TransferEnd.destination,
    );

    test('a missing destination is the destination\'s failure', () async {
      await expectLater(
        repo.copyEntities(['/home/a.txt'], '/gone'),
        throwsA(onDestination()),
      );
    });

    test('with progress too, and nothing is left behind', () async {
      final progress = CopyProgress();
      addTearDown(progress.dispose);
      await expectLater(
        repo.copyEntities(['/home/a.txt'], '/gone', progress: progress),
        throwsA(onDestination()),
      );
      expect(fs.file('/gone/a.txt').existsSync(), isFalse);
    });

    test('a copy with progress writes the whole file', () async {
      fs.directory('/docs').createSync();
      final progress = CopyProgress();
      addTearDown(progress.dispose);

      await repo.copyEntities(['/home/a.txt'], '/docs', progress: progress);

      expect(fs.file('/docs/a.txt').readAsStringSync(), 'hello');
      expect(progress.fraction.value, 1);
    });
  });

  group('moving to another storage', () {
    // Two real storages: /dev/shm and the temp folder, where they differ.
    final shm = io.Directory('/dev/shm');
    final apart = _onDifferentStorages(shm.path, io.Directory.systemTemp.path);
    final skip = apart ? false : 'needs /dev/shm on its own storage';

    late io.Directory from;
    late io.Directory to;
    final repo = FileRepositoryImpl(fs: const LocalFileSystem());

    setUp(() {
      if (!apart) return;
      from = io.Directory.systemTemp.createTempSync('move_from');
      to = shm.createTempSync('move_to');
    });

    tearDown(() {
      if (!apart) return;
      from.deleteSync(recursive: true);
      to.deleteSync(recursive: true);
    });

    test('copies the item, then deletes the original', () async {
      final file = io.File('${from.path}/a.txt')..writeAsStringSync('hello');
      io.File('${from.path}/folder/b.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('world');
      final progress = CopyProgress();
      addTearDown(progress.dispose);

      await repo.moveEntities(
        [file.path, '${from.path}/folder'],
        to.path,
        progress: progress,
      );

      expect(io.File('${to.path}/a.txt').readAsStringSync(), 'hello');
      expect(io.File('${to.path}/folder/b.txt').readAsStringSync(), 'world');
      expect(file.existsSync(), isFalse);
      expect(io.Directory('${from.path}/folder').existsSync(), isFalse);
      expect(progress.fraction.value, 1);
    }, skip: skip);

    test('cancelled: the original stays', () async {
      final file = io.File('${from.path}/a.txt')..writeAsStringSync('hello');
      final progress = CopyProgress()..cancel();
      addTearDown(progress.dispose);

      await repo.moveEntities([file.path], to.path, progress: progress);

      expect(file.existsSync(), isTrue);
      expect(io.File('${to.path}/a.txt').existsSync(), isFalse);
    }, skip: skip);
  });
}

/// Whether [first] and [second] are on different mounts.
bool _onDifferentStorages(String first, String second) {
  if (!io.Platform.isLinux || !io.Directory(first).existsSync()) return false;
  final mounts = parseMounts(io.File('/proc/self/mounts').readAsStringSync());
  String? storageOf(String path) =>
      mountOf(io.Directory(path).resolveSymbolicLinksSync(), mounts)
          ?.mountPoint;
  return storageOf(first) != storageOf(second);
}
