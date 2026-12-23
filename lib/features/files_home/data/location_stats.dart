import 'dart:io' as io;

import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/files_home/data/udisks_service.dart';
import 'package:path/path.dart' as p;

/// How many items a location holds and how much space they take.
class LocationStats {
  final int itemCount;
  final int bytes;

  const LocationStats({required this.itemCount, required this.bytes});
}

/// What kind of device a [RemovableDrive] is.
enum DriveKind {
  /// A USB stick or disk mounted as a block device.
  usb,

  /// A phone or camera connected over MTP or PTP, opened through gvfs.
  phone,
}

/// A removable drive, such as a USB stick or a phone.
class RemovableDrive {
  /// Where it is mounted; empty for a USB drive that is not mounted yet.
  final String path;
  final String name;
  final DriveKind kind;

  /// gvfs location (mtp://...) of a phone; null for USB drives.
  final String? gvfsUri;

  /// udisks filesystem of a USB drive; null when read from /proc/mounts.
  final UsbVolume? volume;

  const RemovableDrive({
    required this.path,
    required this.name,
    this.kind = DriveKind.usb,
    this.gvfsUri,
    this.volume,
  });

  /// A USB drive from udisks.
  RemovableDrive.fromVolume(UsbVolume this.volume)
    : path = volume.mountPoint ?? '',
      name = volume.name,
      kind = DriveKind.usb,
      gvfsUri = null;

  /// Stable id: the udisks object for USB drives, else the path.
  String get id => volume?.block.value ?? path;

  bool get isMounted => path.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is RemovableDrive && other.id == id && other.path == path;

  @override
  int get hashCode => Object.hash(id, path);
}

/// USB drives: block devices mounted under /media or /run/media.
Future<List<RemovableDrive>> findRemovableDrives() async {
  try {
    final lines = await io.File('/proc/mounts').readAsLines();
    final drives = <RemovableDrive>[];

    for (final line in lines) {
      final fields = line.split(' ');
      if (fields.length < 2 || !fields[0].startsWith('/dev/')) continue;

      final mountPoint = _unescapeMountPath(fields[1]);
      if (!mountPoint.startsWith('/media/') &&
          !mountPoint.startsWith('/run/media/')) {
        continue;
      }

      final drive = RemovableDrive(
        path: mountPoint,
        name: p.basename(mountPoint),
      );
      if (!drives.contains(drive)) drives.add(drive);
    }

    return drives;
  } catch (e) {
    AppLogger.e('Reading removable drives: $e');
    return const [];
  }
}

/// Phones and cameras (MTP/PTP) mounted by gvfs under $XDG_RUNTIME_DIR/gvfs.
Future<List<RemovableDrive>> findPhones() async {
  final runtimeDir = io.Platform.environment['XDG_RUNTIME_DIR'];
  if (runtimeDir == null) return const [];

  final gvfsDir = io.Directory('$runtimeDir/gvfs');
  try {
    if (!await gvfsDir.exists()) return const [];

    final phones = <RemovableDrive>[];
    // Skip entries gvfs fails on (EIO while a phone switches mode).
    final entries = gvfsDir
        .list(followLinks: false)
        .handleError(
          (Object e) => AppLogger.e('Reading connected phones: $e'),
          test: (e) => e is io.FileSystemException,
        );
    await for (final entity in entries) {
      final folder = p.basename(entity.path);
      final match = RegExp(r'^(mtp|gphoto2):host=(.+)$').firstMatch(folder);
      if (match == null) continue;

      final scheme = match.group(1)!;
      final host = match.group(2)!;
      final uri = '$scheme://$host/';
      phones.add(
        RemovableDrive(
          path: entity.path,
          name: await _phoneDisplayName(uri, host),
          kind: DriveKind.phone,
          gvfsUri: uri,
        ),
      );
    }
    return phones;
  } catch (e) {
    AppLogger.e('Reading connected phones: $e');
    return const [];
  }
}

/// Phone names already read, by gvfs location.
final Map<String, String> _phoneNames = {};

/// The phone's name from `gio mount -l` ("SM6150 IDP  SN:AB26C483"), or one
/// made from [host] if not listed yet.
Future<String> _phoneDisplayName(String uri, String host) async {
  final cached = _phoneNames[uri];
  if (cached != null) return cached;

  try {
    final result = await io.Process.run('gio', ['mount', '-l']);
    if (result.exitCode == 0) {
      final scheme = Uri.parse(uri).scheme;
      final mounts = RegExp(
        r'^\s*Mount\(\d+\): (.+?) -> (\S+)\s*$',
        multiLine: true,
      ).allMatches(result.stdout as String);

      for (final mount in mounts) {
        final name = mount.group(1)!.trim();
        // gvfs also lists the bare backend mount ("mtp -> mtp://...").
        if (mount.group(2) != uri || name.isEmpty || name == scheme) continue;
        _phoneNames[uri] = name;
        return name;
      }
    }
  } catch (e) {
    AppLogger.e('Reading the name of $uri: $e');
  }

  return _phoneName(host);
}

String _phoneName(String host) {
  var name = Uri.decodeComponent(host);
  final serial = name.indexOf('__SN');
  if (serial > 0) name = name.substring(0, serial);
  return name.replaceAll('_', ' ').trim();
}

/// Top-level item count and used space of [drive].
Future<LocationStats> driveStats(RemovableDrive drive) async {
  var itemCount = 0;
  final storages = <String>[];
  try {
    await for (final entity in io.Directory(drive.path).list()) {
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;
      itemCount++;
      storages.add(name);
    }
  } catch (e) {
    AppLogger.e('Listing ${drive.path}: $e');
  }

  final uri = drive.gvfsUri;
  return LocationStats(
    itemCount: itemCount,
    bytes:
        uri == null
            ? await _usedBytes(drive.path)
            : await _phoneUsedBytes(uri, storages),
  );
}

/// Used space on a phone, summed over its storages via `gio info`.
Future<int> _phoneUsedBytes(String uri, List<String> storages) async {
  var used = 0;
  for (final storage in storages) {
    try {
      final result = await io.Process.run('gio', [
        'info',
        '-f',
        '-a',
        'filesystem::size,filesystem::free',
        '$uri${Uri.encodeComponent(storage)}',
      ]);
      if (result.exitCode != 0) continue;

      final out = result.stdout as String;
      final size = _gioAttribute(out, 'filesystem::size');
      final free = _gioAttribute(out, 'filesystem::free');
      if (size != null && free != null && size >= free) used += size - free;
    } catch (e) {
      AppLogger.e('Reading used space of $uri$storage: $e');
    }
  }
  return used;
}

/// The number after "name: " in `gio info` output.
int? _gioAttribute(String gioOutput, String name) {
  final match = RegExp('${RegExp.escape(name)}: (\\d+)').firstMatch(gioOutput);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// Whether a phone currently shares any storage.
Future<bool> phoneHasStorages(RemovableDrive phone) async {
  try {
    final isEmpty = await io.Directory(phone.path).list().isEmpty;
    return !isEmpty;
  } catch (e) {
    AppLogger.e('Listing ${phone.path}: $e');
    return false;
  }
}

/// Space used on the filesystem holding [path], from `df`.
Future<int> _usedBytes(String path) async {
  try {
    final result = await io.Process.run('df', ['-B1', '--output=used', path]);
    if (result.exitCode != 0) return 0;

    final lines = (result.stdout as String).trim().split('\n');
    return int.tryParse(lines.last.trim()) ?? 0;
  } catch (e) {
    AppLogger.e('Reading used space of $path: $e');
    return 0;
  }
}

/// /proc/mounts writes spaces, tabs and newlines in paths as octal escapes.
String _unescapeMountPath(String path) {
  return path.replaceAllMapped(
    RegExp(r'\\([0-7]{3})'),
    (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 8)),
  );
}
