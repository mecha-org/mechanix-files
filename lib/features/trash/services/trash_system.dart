import 'dart:io' as io;

/// System facts the trash needs; faked in tests.
abstract class TrashSystem {
  /// `$HOME`.
  String get homeDir;

  /// `$XDG_DATA_HOME` or `~/.local/share`; holds the home trash.
  String get dataHome;

  /// Numeric user id, used in a drive's trash name (`.Trash-1000`).
  Future<int> userId();

  /// Mount points of all mounted filesystems.
  Future<List<String>> mountPoints();

  /// Makes a new trash folder readable only by its owner (mode 0700).
  Future<void> makePrivate(String directory);
}

/// [TrashSystem] of the running Linux system.
class LocalTrashSystem implements TrashSystem {
  LocalTrashSystem();

  int? _uid;

  @override
  String get homeDir => io.Platform.environment['HOME'] ?? '/home/mecha';

  @override
  String get dataHome {
    final xdg = io.Platform.environment['XDG_DATA_HOME'];
    // The spec ignores a relative XDG_DATA_HOME.
    if (xdg != null && xdg.startsWith('/')) return xdg;
    return '$homeDir/.local/share';
  }

  /// From the `Uid:` line of `/proc/self/status` (real uid).
  @override
  Future<int> userId() async {
    final cached = _uid;
    if (cached != null) return cached;
    final status = await io.File('/proc/self/status').readAsLines();
    for (final line in status) {
      if (!line.startsWith('Uid:')) continue;
      final uid = int.parse(line.substring(4).trim().split(RegExp(r'\s+'))[0]);
      return _uid = uid;
    }
    throw const io.FileSystemException('No Uid in /proc/self/status');
  }

  /// Field 5 of each `/proc/self/mountinfo` line.
  @override
  Future<List<String>> mountPoints() async {
    final lines = await io.File('/proc/self/mountinfo').readAsLines();
    return [
      for (final line in lines)
        if (line.split(' ') case [_, _, _, _, final mountPoint, ...])
          _unescape(mountPoint),
    ];
  }

  @override
  Future<void> makePrivate(String directory) async {
    // No chmod in Dart; FAT and exFAT ignore it.
    await io.Process.run('chmod', ['700', directory]);
  }

  /// mountinfo writes space, tab, newline and backslash as octal escapes.
  static String _unescape(String value) => value.replaceAllMapped(
    RegExp(r'\\([0-7]{3})'),
    (match) => String.fromCharCode(int.parse(match[1]!, radix: 8)),
  );
}
