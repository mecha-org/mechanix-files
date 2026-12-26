import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io' as io;
import 'dart:isolate';

import 'package:mechanix_files/core/constants/errno.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:path/path.dart' as p;

/// Size and free space of the filesystem holding a path.
class StorageSpace {
  final int total;
  final int free;

  const StorageSpace({required this.total, required this.free});

  /// Share in use, 0–1.
  double get usage => total <= 0 ? 0 : (total - free) / total;
}

/// One line of the mount table.
class MountEntry {
  final String mountPoint;

  /// Filesystem type, e.g. ext4, vfat, fuseblk, fuse.gvfsd-fuse.
  final String type;

  const MountEntry(this.mountPoint, this.type);
}

/// The mounts in [text], as `/proc/self/mounts` lists them.
List<MountEntry> parseMounts(String text) {
  // Spaces and the like come as octal escapes.
  String unescape(String field) => field.replaceAllMapped(
    RegExp(r'\\([0-7]{3})'),
    (match) => String.fromCharCode(int.parse(match[1]!, radix: 8)),
  );

  return [
    for (final line in const LineSplitter().convert(text))
      if (line.split(' ') case [_, final mountPoint, final type, ...])
        MountEntry(unescape(mountPoint), type),
  ];
}

/// The mount holding [path]: the deepest mount point, the last on ties.
MountEntry? mountOf(String path, List<MountEntry> mounts) {
  MountEntry? found;
  for (final mount in mounts) {
    final matches =
        path == mount.mountPoint || p.isWithin(mount.mountPoint, path);
    if (matches &&
        (found == null || mount.mountPoint.length >= found.mountPoint.length)) {
      found = mount;
    }
  }
  return found;
}

const _networkTypes = {
  'nfs',
  'nfs4',
  'cifs',
  'smb3',
  'smbfs',
  'ncpfs',
  '9p',
  'afs',
  'ceph',
  'glusterfs',
  'davfs',
  'autofs',
};

/// Network and FUSE mounts (gvfs phones, sshfs), which can hang, as in KDE.
/// fuseblk is a local exFAT/NTFS drive.
bool isSlowMount(MountEntry mount) =>
    _networkTypes.contains(mount.type) ||
    (mount.type.startsWith('fuse') && mount.type != 'fuseblk');

/// The mount table; empty if it can't be read.
Future<List<MountEntry>> readMounts() async {
  try {
    return parseMounts(await io.File('/proc/self/mounts').readAsString());
  } catch (e) {
    AppLogger.e('Reading the mount table', error: e);
    return const [];
  }
}

/// The mount holding [path], with symlinks resolved.
Future<MountEntry?> mountEntryOf(String path, List<MountEntry> mounts) async {
  var resolved = p.normalize(p.absolute(path));
  try {
    resolved = await io.File(resolved).resolveSymbolicLinks();
  } catch (_) {
    // Missing or unreadable: the path as given.
  }
  return mountOf(resolved, mounts);
}

/// Whether [path] is on a slow mount (a phone, a network share).
Future<bool> isOnSlowMount(String path) async {
  final mount = await mountEntryOf(path, await readMounts());
  return mount != null && isSlowMount(mount);
}

/// Space of the filesystem holding [path], via `statvfs` as in KDE; null on
/// a slow mount or no answer within 3 seconds.
Future<StorageSpace?> storageSpaceOf(String path) async {
  final mount = await mountEntryOf(path, await readMounts());
  if (mount == null || isSlowMount(mount)) return null;
  final mountPoint = mount.mountPoint;
  try {
    // Own isolate: a stuck drive can't freeze the app.
    final sizes = await Isolate.run(
      () => _statvfs(mountPoint),
    ).timeout(const Duration(seconds: 3));
    if (sizes == null || sizes.total <= 0) return null;
    return StorageSpace(total: sizes.total, free: sizes.free);
  } on TimeoutException {
    AppLogger.e('Free space of $mountPoint: no answer');
    return null;
  } catch (e) {
    AppLogger.e('Reading free space of $mountPoint', error: e);
    return null;
  }
}

/// What file operations ask the system about storages; faked in tests.
class StorageProbe {
  const StorageProbe();

  Future<StorageSpace?> spaceOf(String path) => storageSpaceOf(path);

  /// The mount point holding each of [paths]; equal means one storage.
  Future<List<String?>> storagesOf(List<String> paths) async {
    final mounts = await readMounts();
    return [
      for (final path in paths) (await mountEntryOf(path, mounts))?.mountPoint,
    ];
  }

  bool canWrite(String path) => canWritePath(path);
}

typedef _AccessNative = Int32 Function(Pointer<Uint8>, Int32);
typedef _AccessDart = int Function(Pointer<Uint8>, int);

const _writeAccess = 2; // W_OK

final _libc = DynamicLibrary.process();
final _access = _libc.lookupFunction<_AccessNative, _AccessDart>('access');
final _malloc = _libc.lookupFunction<_MallocNative, _MallocDart>('malloc');
final _free = _libc.lookupFunction<_FreeNative, _FreeDart>('free');

/// Whether this user may write in [path], as the kernel decides (`access`,
/// as KDE checks); false if it's missing or read-only.
bool canWritePath(String path) {
  final name = utf8.encode(path);
  final buffer = _malloc(name.length + 1);
  if (buffer.address == 0) return true;
  try {
    buffer.asTypedList(name.length + 1)
      ..setAll(0, name)
      ..[name.length] = 0;
    return _access(buffer, _writeAccess) == 0;
  } finally {
    _free(buffer);
  }
}

typedef _StatvfsNative = Int32 Function(Pointer<Uint8>, Pointer<Uint8>);
typedef _StatvfsDart = int Function(Pointer<Uint8>, Pointer<Uint8>);
typedef _MallocNative = Pointer<Uint8> Function(IntPtr);
typedef _MallocDart = Pointer<Uint8> Function(int);
typedef _FreeNative = Void Function(Pointer<Uint8>);
typedef _FreeDart = void Function(Pointer<Uint8>);

/// `struct statvfs` on 64-bit Linux: 8-byte f_bsize, f_frsize, f_blocks,
/// f_bfree, f_bavail…; 112 bytes.
const _statvfsBytes = 256;
const _fragmentSizeField = 1;
const _blocksField = 2;
const _availableField = 4;

/// Total and available bytes, as `df` shows them.
({int total, int free})? _statvfs(String path) {
  if (sizeOf<IntPtr>() != 8) return null;
  final libc = DynamicLibrary.process();
  final statvfs = libc.lookupFunction<_StatvfsNative, _StatvfsDart>('statvfs');
  final malloc = libc.lookupFunction<_MallocNative, _MallocDart>('malloc');
  final free = libc.lookupFunction<_FreeNative, _FreeDart>('free');

  final name = utf8.encode(path);
  final pathBuffer = malloc(name.length + 1);
  final result = malloc(_statvfsBytes);
  try {
    if (pathBuffer.address == 0 || result.address == 0) return null;
    pathBuffer.asTypedList(name.length + 1)
      ..setAll(0, name)
      ..[name.length] = 0;
    if (statvfs(pathBuffer, result) != 0) return null;
    final fields = result.cast<Uint64>();
    final fragmentSize = fields[_fragmentSizeField];
    return (
      total: fields[_blocksField] * fragmentSize,
      free: fields[_availableField] * fragmentSize,
    );
  } finally {
    free(pathBuffer);
    free(result);
  }
}

/// Why a file operation failed, from its error.
enum FileErrorKind {
  /// ENOSPC: the storage is full.
  noSpace,

  /// EACCES / EPERM / EROFS: not allowed, or read-only.
  noPermission,

  other;

  /// From an exception or its text.
  static FileErrorKind of(Object error) {
    if (error is io.FileSystemException) {
      return switch (error.osError?.errorCode) {
        Errno.noSpace => noSpace,
        Errno.notPermitted || Errno.accessDenied || Errno.readOnly =>
          noPermission,
        _ => other,
      };
    }
    final text = error.toString();
    if (text.contains('errno = ${Errno.noSpace}') ||
        text.contains('No space left')) {
      return noSpace;
    }
    if (text.contains('errno = ${Errno.accessDenied}') ||
        text.contains('errno = ${Errno.notPermitted})') ||
        text.contains('errno = ${Errno.readOnly}') ||
        text.contains('Permission denied') ||
        text.contains('Read-only file system')) {
      return noPermission;
    }
    return other;
  }
}
