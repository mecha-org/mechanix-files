import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/features/files_home/data/udisks_service.dart';

void main() {
  group('MountFailure.of', () {
    test('a dirty or unknown filesystem is unsupported or damaged', () {
      const error =
          'org.freedesktop.UDisks2.Error.Failed: Error mounting /dev/sda1 at '
          '/media/user/C8B64262B64250DC: wrong fs type, bad option, bad '
          'superblock on /dev/sda1, missing codepage or helper program, or '
          'other error';
      expect(MountFailure.of(error), MountFailure.unsupportedOrDamaged);
      expect(
        MountFailure.of('ntfs3: volume is dirty and "force" flag is not set'),
        MountFailure.unsupportedOrDamaged,
      );
    });

    test('a refused authorization is not allowed', () {
      expect(
        MountFailure.of('org.freedesktop.UDisks2.Error.NotAuthorized: ...'),
        MountFailure.notAuthorized,
      );
    });

    test('nothing to mount has no filesystem', () {
      expect(
        MountFailure.of('org.freedesktop.UDisks2.Error.NotSupported: ...'),
        MountFailure.noFilesystem,
      );
    });

    test('anything else is other', () {
      expect(MountFailure.of('timeout'), MountFailure.other);
    });
  });
}
