import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/features/trash/data/models/delete_progress.dart';
import 'package:mechanix_files/features/trash/data/models/trash_result.dart';
import 'package:mechanix_files/features/trash/data/repositories/trash_repository_impl.dart';
import 'package:mechanix_files/features/trash/data/trash_info.dart';
import 'package:mechanix_files/features/trash/services/trash_system.dart';

class FakeTrashSystem implements TrashSystem {
  FakeTrashSystem({this.mounts = const ['/']});

  final List<String> mounts;

  @override
  String get homeDir => '/home/test';

  @override
  String get dataHome => '/home/test/.local/share';

  @override
  Future<int> userId() async => 1000;

  @override
  Future<List<String>> mountPoints() async => mounts;

  @override
  Future<void> makePrivate(String directory) async {}
}

void main() {
  const homeTrash = '/home/test/.local/share/Trash';
  const usb = '/media/test/USB';
  final deletedAt = DateTime(2026, 12, 21, 9, 5, 3);

  late MemoryFileSystem fs;
  late TrashRepositoryImpl repo;

  TrashRepositoryImpl repoWith(List<String> mounts) => TrashRepositoryImpl(
    fs: fs,
    system: FakeTrashSystem(mounts: mounts),
    clock: () => deletedAt,
  );

  TrashInfo? infoOf(String path) =>
      TrashInfo.parse(fs.file(path).readAsStringSync());

  setUp(() async {
    fs = MemoryFileSystem();
    fs.directory('/home/test/Documents').createSync(recursive: true);
    fs.directory(usb).createSync(recursive: true);
    repo = repoWith(const ['/', usb, '/boot']);
  });

  group('moveToTrash', () {
    test('moves a file and writes its .trashinfo', () async {
      fs.file('/home/test/Documents/a.txt').writeAsStringSync('a');

      final result = await repo.moveToTrash(['/home/test/Documents/a.txt']);

      expect(result.failed, isEmpty);
      expect(result.trashed.single.name, 'a.txt');
      expect(fs.file('/home/test/Documents/a.txt').existsSync(), false);
      expect(fs.file('$homeTrash/files/a.txt').readAsStringSync(), 'a');
      final info =
          fs.file('$homeTrash/info/a.txt.trashinfo').readAsStringSync();
      expect(
        info,
        '[Trash Info]\n'
        'Path=/home/test/Documents/a.txt\n'
        'DeletionDate=2026-12-21T09:05:03\n',
      );
    });

    test('gives a second item with the same name a new name', () async {
      fs.file('/home/test/Documents/a.txt').writeAsStringSync('1');
      await repo.moveToTrash(['/home/test/Documents/a.txt']);
      fs.file('/home/test/Documents/a.txt').writeAsStringSync('2');

      final result = await repo.moveToTrash(['/home/test/Documents/a.txt']);

      expect(result.trashed.single.name, 'a.2.txt');
      expect(fs.file('$homeTrash/files/a.2.txt').readAsStringSync(), '2');
      expect(fs.file('$homeTrash/info/a.2.txt.trashinfo').existsSync(), true);
      // The first item keeps its info file and stays listed.
      expect(fs.file('$homeTrash/info/a.txt.trashinfo').existsSync(), true);
      expect(await repo.listTrash(), hasLength(2));
    });

    test('keeps every item with the same name', () async {
      for (var copy = 0; copy < 3; copy++) {
        fs.file('/home/test/Documents/a.txt').writeAsStringSync('$copy');
        await repo.moveToTrash(['/home/test/Documents/a.txt']);
      }

      final names = (await repo.listTrash()).map((entry) => entry.name).toSet();

      expect(names, {'a.txt', 'a.2.txt', 'a.3.txt'});
    });

    test('skips a name left in files/ without info', () async {
      fs.file('$homeTrash/files/a.txt').createSync(recursive: true);
      fs.file('/home/test/Documents/a.txt').writeAsStringSync('new');

      final result = await repo.moveToTrash(['/home/test/Documents/a.txt']);

      expect(result.trashed.single.name, 'a.2.txt');
      expect(fs.file('$homeTrash/info/a.txt.trashinfo').existsSync(), false);
    });

    test('moves a folder with its contents', () async {
      fs.file('/home/test/Documents/dir/x.txt').createSync(recursive: true);

      final result = await repo.moveToTrash(['/home/test/Documents/dir']);

      expect(result.trashed.single.name, 'dir');
      expect(fs.file('$homeTrash/files/dir/x.txt').existsSync(), true);
    });

    test('moves a symlink itself, not its target', () async {
      fs.file('/home/test/Documents/target.txt').writeAsStringSync('t');
      fs.link('/home/test/Documents/link').createSync('target.txt');

      await repo.moveToTrash(['/home/test/Documents/link']);

      expect(fs.link('$homeTrash/files/link').existsSync(), true);
      expect(fs.file('/home/test/Documents/target.txt').existsSync(), true);
    });

    test('percent-encodes the original path', () async {
      fs.file('/home/test/Documents/my report#1.txt').createSync();

      await repo.moveToTrash(['/home/test/Documents/my report#1.txt']);

      final raw =
          fs
              .file('$homeTrash/info/my report#1.txt.trashinfo')
              .readAsStringSync();
      expect(raw, contains('Path=/home/test/Documents/my%20report%231.txt'));
      expect(
        infoOf('$homeTrash/info/my report#1.txt.trashinfo')!.path,
        '/home/test/Documents/my report#1.txt',
      );
    });

    test('uses the drive\'s own trash with a relative path', () async {
      fs.file('$usb/photos/p.jpg').createSync(recursive: true);

      final result = await repo.moveToTrash(['$usb/photos/p.jpg']);

      expect(result.failed, isEmpty);
      expect(result.trashed.single.location.topdir, usb);
      expect(fs.file('$usb/.Trash-1000/files/p.jpg').existsSync(), true);
      expect(
        infoOf('$usb/.Trash-1000/info/p.jpg.trashinfo')!.path,
        'photos/p.jpg',
      );
      expect(fs.file('$homeTrash/files/p.jpg').existsSync(), false);
    });

    test('refuses items on non-removable mounts', () async {
      fs.file('/boot/kernel').createSync(recursive: true);

      final result = await repo.moveToTrash(['/boot/kernel']);

      expect(result.failed, {'/boot/kernel': TrashFailure.noTrash});
      expect(fs.file('/boot/kernel').existsSync(), true);
    });

    test('refuses protected items, not offering them for delete', () async {
      fs.file('$homeTrash/files/old.txt').createSync(recursive: true);

      // Home, an item in the trash, a drive's own folder, and a folder that
      // holds the trash: never noTrash, so never offered for delete.
      final result = await repo.moveToTrash([
        '/home/test',
        '$homeTrash/files/old.txt',
        usb,
        '/home/test/.local',
      ]);

      expect(result.trashed, isEmpty);
      expect(result.failed, hasLength(4));
      expect(result.failed.values, everyElement(TrashFailure.notTrashable));
      expect(fs.file('$homeTrash/files/old.txt').existsSync(), true);
    });

    test('reports missing items and still moves the rest', () async {
      fs.file('/home/test/Documents/b.txt').createSync();

      final result = await repo.moveToTrash([
        '/home/test/Documents/missing.txt',
        '/home/test/Documents/b.txt',
      ]);

      expect(result.failed, {
        '/home/test/Documents/missing.txt': TrashFailure.notFound,
      });
      expect(result.trashed.single.name, 'b.txt');
    });

    test('shortens names too long for the info file', () async {
      final long = '${'x' * 250}.txt';
      fs.file('/home/test/Documents/$long').createSync();

      final result = await repo.moveToTrash(['/home/test/Documents/$long']);

      final name = result.trashed.single.name;
      expect('$name.trashinfo'.length, lessThanOrEqualTo(255));
      expect(name, endsWith('.txt'));
      expect(
        infoOf('$homeTrash/info/$name.trashinfo')!.path,
        '/home/test/Documents/$long',
      );
    });
  });

  group('listTrash', () {
    test('lists items with their original path, newest first', () async {
      var now = DateTime(2026, 12, 21, 10);
      repo = TrashRepositoryImpl(
        fs: fs,
        system: FakeTrashSystem(mounts: const ['/', usb]),
        clock: () => now,
      );
      fs.file('/home/test/Documents/old.txt').writeAsStringSync('o');
      fs.directory('/home/test/Documents/dir').createSync();
      await repo.moveToTrash(['/home/test/Documents/old.txt']);
      now = DateTime(2026, 12, 21, 11);
      await repo.moveToTrash(['/home/test/Documents/dir']);

      final entries = await repo.listTrash();

      expect(entries.map((entry) => entry.displayName), ['dir', 'old.txt']);
      expect(entries.first.isDirectory, true);
      expect(entries.last.originalPath, '/home/test/Documents/old.txt');
      expect(entries.last.size, 1);
      expect(entries.last.deletedAt, DateTime(2026, 12, 21, 10));
    });

    test('includes a mounted drive\'s trash with absolute paths', () async {
      fs.file('$usb/photos/p.jpg').createSync(recursive: true);
      await repo.moveToTrash(['$usb/photos/p.jpg']);

      final entries = await repo.listTrash();

      expect(entries.single.originalPath, '$usb/photos/p.jpg');
      expect(entries.single.location.topdir, usb);
    });

    test('ignores info files whose item is gone', () async {
      fs.file('/home/test/Documents/a.txt').createSync();
      await repo.moveToTrash(['/home/test/Documents/a.txt']);
      fs.file('$homeTrash/files/a.txt').deleteSync();

      expect(await repo.listTrash(), isEmpty);
    });

    test('lists items without readable info as orphans, last', () async {
      fs.file('/home/test/Documents/a.txt').createSync();
      await repo.moveToTrash(['/home/test/Documents/a.txt']);
      fs.file('$homeTrash/files/lost.txt').writeAsStringSync('ab');
      fs.directory('$homeTrash/files/broken').createSync();
      fs.file('$homeTrash/info/broken.trashinfo').writeAsStringSync('junk');

      final entries = await repo.listTrash();

      expect(entries.first.name, 'a.txt');
      expect(entries.first.isOrphan, false);
      final orphans = entries.skip(1);
      expect(orphans.map((entry) => entry.name).toSet(), {'lost.txt', 'broken'});
      expect(orphans.every((entry) => entry.isOrphan && entry.deletedAt == null), true);
      final lost = orphans.firstWhere((entry) => entry.name == 'lost.txt');
      expect(lost.size, 2);
      expect(lost.displayName, 'lost.txt');
    });
  });

  group('deletePermanently', () {
    test('deletes a file and its info file', () async {
      fs.file('/home/test/Documents/a.txt').createSync();
      await repo.moveToTrash(['/home/test/Documents/a.txt']);
      final entry = (await repo.listTrash()).single;

      final result = await repo.deletePermanently([entry]);

      expect(result.deleted, [entry.trashedPath]);
      expect(result.failed, isEmpty);
      expect(fs.file(entry.trashedPath).existsSync(), false);
      expect(fs.file(entry.infoPath).existsSync(), false);
      expect(await repo.listTrash(), isEmpty);
    });

    test('deletes a folder with its contents', () async {
      fs.file('/home/test/Documents/dir/sub/x.txt').createSync(recursive: true);
      await repo.moveToTrash(['/home/test/Documents/dir']);
      final entry = (await repo.listTrash()).single;

      await repo.deletePermanently([entry]);

      expect(fs.directory(entry.trashedPath).existsSync(), false);
      expect(fs.file(entry.infoPath).existsSync(), false);
    });

    test('deletes a symlink, not its target', () async {
      fs.file('/home/test/target.txt').createSync();
      fs.link('/home/test/Documents/l').createSync('/home/test/target.txt');
      await repo.moveToTrash(['/home/test/Documents/l']);
      final entry = (await repo.listTrash()).single;

      await repo.deletePermanently([entry]);

      expect(fs.link(entry.trashedPath).existsSync(), false);
      expect(fs.file('/home/test/target.txt').existsSync(), true);
    });

    test('deletes an orphan and its unreadable info file', () async {
      fs.file('$homeTrash/files/broken.txt').createSync(recursive: true);
      fs.file('$homeTrash/info/broken.txt.trashinfo')
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
      final entry = (await repo.listTrash()).single;
      expect(entry.isOrphan, true);

      await repo.deletePermanently([entry]);

      expect(fs.file('$homeTrash/files/broken.txt').existsSync(), false);
      expect(
        fs.file('$homeTrash/info/broken.txt.trashinfo').existsSync(),
        false,
      );
    });
  });

  group('emptyTrash', () {
    test('empties the home trash and drive trashes', () async {
      fs.file('/home/test/Documents/a.txt').createSync();
      fs.file('/home/test/Documents/dir/x.txt').createSync(recursive: true);
      fs.file('$usb/p.jpg').createSync();
      await repo.moveToTrash([
        '/home/test/Documents/a.txt',
        '/home/test/Documents/dir',
        '$usb/p.jpg',
      ]);
      // An orphan and an info file without its item.
      fs.file('$homeTrash/files/lost.txt').createSync();
      fs.file('$homeTrash/info/gone.trashinfo').writeAsStringSync(
        const TrashInfo(path: '/home/test/gone').encode(),
      );

      final progress = DeleteProgress();
      final seen = <int>[];
      progress.count.addListener(() => seen.add(progress.count.value.done));

      final result = await repo.emptyTrash(progress: progress);

      expect(result.failed, isEmpty);
      expect(result.deleted, hasLength(4));
      expect(seen, [0, 1, 2, 3, 4]);
      expect(progress.count.value, (done: 4, total: 4));
      expect(await repo.listTrash(), isEmpty);
      for (final dir in [
        '$homeTrash/files',
        '$homeTrash/info',
        '$usb/.Trash-1000/files',
        '$usb/.Trash-1000/info',
      ]) {
        expect(fs.directory(dir).listSync(), isEmpty, reason: dir);
      }
    });
  });

  group('emptyTrash cancel', () {
    test('stops after the current item and keeps the rest listed', () async {
      for (final name in ['a.txt', 'b.txt', 'c.txt']) {
        fs.file('/home/test/Documents/$name').createSync();
      }
      await repo.moveToTrash([
        '/home/test/Documents/a.txt',
        '/home/test/Documents/b.txt',
        '/home/test/Documents/c.txt',
      ]);
      final progress = DeleteProgress();
      progress.count.addListener(() {
        if (progress.count.value.done == 1) progress.cancel();
      });

      final result = await repo.emptyTrash(progress: progress);

      expect(result.deleted, hasLength(1));
      final left = await repo.listTrash();
      expect(left, hasLength(2));
      expect(left.every((entry) => !entry.isOrphan), true);
    });
  });

  group('canTrashIn', () {
    const phone = '/run/user/1000/gvfs/mtp:host=Phone/Internal storage';

    test('allows home and removable drives, not phones or system', () async {
      repo = repoWith(const ['/', usb, '/boot', '/run/user/1000/gvfs']);
      fs.directory(phone).createSync(recursive: true);
      fs.directory('/boot/efi').createSync(recursive: true);

      expect(await repo.canTrashIn('/home/test/Documents'), true);
      expect(await repo.canTrashIn(usb), true);
      expect(await repo.canTrashIn(phone), false);
      expect(await repo.canTrashIn('/boot/efi'), false);
      expect(await repo.canTrashIn('$homeTrash/files'), false);
    });
  });

  group('deletePaths', () {
    test('deletes files and folders for good, reports missing', () async {
      fs.file('/home/test/Documents/a.txt').createSync();
      fs.file('/home/test/Documents/dir/x.txt').createSync(recursive: true);

      final result = await repo.deletePaths([
        '/home/test/Documents/a.txt',
        '/home/test/Documents/dir',
        '/home/test/Documents/gone.txt',
      ]);

      expect(result.deleted, [
        '/home/test/Documents/a.txt',
        '/home/test/Documents/dir',
      ]);
      expect(result.failed, {
        '/home/test/Documents/gone.txt': TrashFailure.notFound,
      });
      expect(fs.directory('/home/test/Documents').listSync(), isEmpty);
      expect(fs.directory(homeTrash).existsSync(), false);
    });

    test('stops when cancelled', () async {
      for (final name in ['a', 'b', 'c']) {
        fs.file('/home/test/Documents/$name').createSync();
      }
      final progress = DeleteProgress();
      progress.count.addListener(() {
        if (progress.count.value.done == 1) progress.cancel();
      });

      final result = await repo.deletePaths([
        '/home/test/Documents/a',
        '/home/test/Documents/b',
        '/home/test/Documents/c',
      ], progress: progress);

      expect(result.deleted, ['/home/test/Documents/a']);
      expect(fs.directory('/home/test/Documents').listSync(), hasLength(2));
    });
  });

  group('restore', () {
    test('moves the item back and removes its info file', () async {
      fs.file('/home/test/Documents/a.txt').writeAsStringSync('a');
      await repo.moveToTrash(['/home/test/Documents/a.txt']);
      final entry = (await repo.listTrash()).single;

      final result = await repo.restore([entry]);

      expect(result.restored, ['/home/test/Documents/a.txt']);
      expect(fs.file('/home/test/Documents/a.txt').readAsStringSync(), 'a');
      expect(fs.file(entry.trashedPath).existsSync(), false);
      expect(fs.file(entry.infoPath).existsSync(), false);
    });

    test('recreates a deleted parent folder', () async {
      fs.file('/home/test/Documents/sub/a.txt').createSync(recursive: true);
      await repo.moveToTrash(['/home/test/Documents/sub/a.txt']);
      fs.directory('/home/test/Documents/sub').deleteSync();
      final entry = (await repo.listTrash()).single;

      await repo.restore([entry]);

      expect(fs.file('/home/test/Documents/sub/a.txt').existsSync(), true);
    });

    test('restores a folder on a drive', () async {
      fs.file('$usb/dir/x.txt').createSync(recursive: true);
      await repo.moveToTrash(['$usb/dir']);
      final entry = (await repo.listTrash()).single;

      await repo.restore([entry]);

      expect(fs.file('$usb/dir/x.txt').existsSync(), true);
      expect(fs.directory('$usb/.Trash-1000/files/dir').existsSync(), false);
    });

    test('skips a taken path unless told to replace', () async {
      fs.file('/home/test/Documents/a.txt').writeAsStringSync('old');
      await repo.moveToTrash(['/home/test/Documents/a.txt']);
      fs.file('/home/test/Documents/a.txt').writeAsStringSync('new');
      final entry = (await repo.listTrash()).single;

      expect(await repo.restoreConflicts([entry]), [entry]);
      final skipped = await repo.restore([entry]);
      expect(skipped.skipped, 1);
      expect(fs.file('/home/test/Documents/a.txt').readAsStringSync(), 'new');
      expect(fs.file(entry.infoPath).existsSync(), true);

      final replaced = await repo.restore(
        [entry],
        strategies: {entry.infoPath: ConflictResolutionStrategy.replace},
      );
      expect(replaced.restored, ['/home/test/Documents/a.txt']);
      expect(fs.file('/home/test/Documents/a.txt').readAsStringSync(), 'old');
      // The replaced item, set aside meanwhile, is gone.
      expect(
        fs.directory('/home/test/Documents').listSync().map(
          (entity) => entity.basename,
        ),
        ['a.txt'],
      );
    });

    test('refuses an original path on another filesystem', () async {
      fs.file('$homeTrash/files/x.txt').createSync(recursive: true);
      fs.file('$homeTrash/info/x.txt.trashinfo')
        ..createSync(recursive: true)
        ..writeAsStringSync(const TrashInfo(path: '$usb/x.txt').encode());
      final entry = (await repo.listTrash()).single;

      final result = await repo.restore([entry]);

      expect(result.failed, {'$usb/x.txt': TrashFailure.locationUnavailable});
      expect(fs.file('$homeTrash/files/x.txt').existsSync(), true);
    });

    test('refuses an orphan', () async {
      fs.file('$homeTrash/files/lost.txt').createSync(recursive: true);
      final entry = (await repo.listTrash()).single;

      expect(await repo.restoreConflicts([entry]), isEmpty);
      final result = await repo.restore([entry]);

      expect(result.failed, {
        entry.trashedPath: TrashFailure.locationUnavailable,
      });
      expect(fs.file(entry.trashedPath).existsSync(), true);
    });
  });

  group('trashSize', () {
    const cache = '$homeTrash/directorysizes';

    int infoMtime(String name) =>
        fs
            .file('$homeTrash/info/$name.trashinfo')
            .statSync()
            .modified
            .millisecondsSinceEpoch ~/
        1000;

    test('adds up files and folders and caches folder sizes', () async {
      fs.file('/home/test/Documents/a.txt').writeAsStringSync('abc');
      fs.file('/home/test/Documents/my dir/x.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('12345');
      fs.file('/home/test/Documents/my dir/sub/y.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('12');
      await repo.moveToTrash([
        '/home/test/Documents/a.txt',
        '/home/test/Documents/my dir',
      ]);

      expect(await repo.trashSize(await repo.listTrash()), 10);
      expect(
        fs.file(cache).readAsStringSync(),
        '7 ${infoMtime('my dir')} my%20dir\n',
      );
    });

    test('reads a cached folder size instead of measuring', () async {
      fs.file('/home/test/Documents/dir/x.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('12345');
      await repo.moveToTrash(['/home/test/Documents/dir']);
      fs.file(cache).writeAsStringSync('100 ${infoMtime('dir')} dir\n');

      expect(await repo.trashSize(await repo.listTrash()), 100);
    });

    test('measures again when the info file changed', () async {
      fs.file('/home/test/Documents/dir/x.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('12345');
      await repo.moveToTrash(['/home/test/Documents/dir']);
      fs.file(cache).writeAsStringSync('100 1 dir\n');

      expect(await repo.trashSize(await repo.listTrash()), 5);
    });

    test('drops folders no longer in the trash from the cache', () async {
      fs.directory('/home/test/Documents/dir').createSync();
      await repo.moveToTrash(['/home/test/Documents/dir']);
      await repo.trashSize(await repo.listTrash());
      expect(fs.file(cache).readAsStringSync(), isNotEmpty);

      await repo.deletePermanently(await repo.listTrash());

      expect(await repo.trashSize(await repo.listTrash()), 0);
      expect(fs.file(cache).readAsStringSync(), isEmpty);
    });

    test('measures an orphan folder without caching it', () async {
      fs.file('$homeTrash/files/lost/x.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('1234');

      expect(await repo.trashSize(await repo.listTrash()), 4);
      expect(fs.file(cache).existsSync(), false);
    });
  });

  group('TrashInfo', () {
    test('parses a file written by another app', () {
      final info = TrashInfo.parse(
        '[Trash Info]\nPath=/home/test/a%20b.txt\nDeletionDate=2026-01-02T03:04:05\n',
      );

      expect(info!.path, '/home/test/a b.txt');
      expect(info.deletedAt, DateTime(2026, 1, 2, 3, 4, 5));
    });

    test('rejects a file without Path', () {
      expect(TrashInfo.parse('[Trash Info]\nDeletionDate=x\n'), isNull);
    });
  });
}
