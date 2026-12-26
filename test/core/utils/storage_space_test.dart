import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/core/utils/storage_space.dart';

void main() {
  group('FileErrorKind.of', () {
    io.FileSystemException withErrno(int code) => io.FileSystemException(
      'Cannot write',
      '/x',
      io.OSError('error', code),
    );

    test('a full storage is noSpace', () {
      expect(FileErrorKind.of(withErrno(28)), FileErrorKind.noSpace);
      // As the files bloc keeps it, in text.
      expect(
        FileErrorKind.of(
          'Failed to copy: FileSystemException: Cannot write, path = \'/x\' '
          '(OS Error: No space left on device, errno = 28)',
        ),
        FileErrorKind.noSpace,
      );
    });

    test('permission denied, not permitted and read-only are noPermission',
        () {
      expect(FileErrorKind.of(withErrno(13)), FileErrorKind.noPermission);
      expect(FileErrorKind.of(withErrno(1)), FileErrorKind.noPermission);
      expect(FileErrorKind.of(withErrno(30)), FileErrorKind.noPermission);
      expect(
        FileErrorKind.of(
          'Failed to move: (OS Error: Permission denied, errno = 13)',
        ),
        FileErrorKind.noPermission,
      );
    });

    test('anything else is other', () {
      expect(FileErrorKind.of(withErrno(2)), FileErrorKind.other);
      expect(FileErrorKind.of('Failed to copy: timeout'), FileErrorKind.other);
    });
  });

  group('mount table', () {
    const table = '''
/dev/mmcblk0p2 / ext4 rw,relatime 0 0
tmpfs /run tmpfs rw 0 0
gvfsd-fuse /run/user/1000/gvfs fuse.gvfsd-fuse rw 0 0
/dev/sda1 /media/user/MY\040USB vfat rw 0 0
/dev/sdb1 /media/user/BIG fuseblk rw 0 0
server:/share /mnt/nfs nfs4 rw 0 0
''';
    final mounts = parseMounts(table);

    test('reads mount points, with escaped spaces', () {
      expect(mounts.map((m) => m.mountPoint), contains('/media/user/MY USB'));
      expect(mounts, hasLength(6));
    });

    test('finds the deepest mount holding a path', () {
      expect(mountOf('/home/user/a.txt', mounts)?.mountPoint, '/');
      expect(
        mountOf('/media/user/MY USB/photos', mounts)?.mountPoint,
        '/media/user/MY USB',
      );
      expect(mountOf('/media/user/BIG', mounts)?.mountPoint, '/media/user/BIG');
      // A name that only starts like a mount point isn't on it.
      expect(mountOf('/media/user/BIGGER/x', mounts)?.mountPoint, '/');
    });

    test('network and FUSE mounts are slow, fuseblk drives are not', () {
      bool slow(String path) => isSlowMount(mountOf(path, mounts)!);
      expect(slow('/run/user/1000/gvfs/mtp:host=phone/DCIM'), isTrue);
      expect(slow('/mnt/nfs/docs'), isTrue);
      expect(slow('/media/user/BIG/movie.mkv'), isFalse);
      expect(slow('/media/user/MY USB/a'), isFalse);
      expect(slow('/home/user'), isFalse);
    });
  });

  test('storageSpaceOf reads a local filesystem', () async {
    final space = await storageSpaceOf(io.Directory.systemTemp.path);
    expect(space, isNotNull);
    expect(space!.total, greaterThan(0));
    expect(space.free, inInclusiveRange(0, space.total));
  }, skip: !io.Platform.isLinux);

  group('canWritePath', () {
    test('a temp folder is writable', () {
      final folder = io.Directory.systemTemp.createTempSync('write_test');
      addTearDown(() => folder.deleteSync(recursive: true));
      expect(canWritePath(folder.path), isTrue);
    });

    test('a missing path is not', () {
      expect(canWritePath('/no/such/folder'), isFalse);
    });
  }, skip: !io.Platform.isLinux);
}
