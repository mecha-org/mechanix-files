import 'package:file/file.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/trash/data/models/trash_location.dart';
import 'package:mechanix_files/features/trash/services/trash_system.dart';
import 'package:path/path.dart' as p;

/// No trash can be used for a path.
class TrashUnavailable implements Exception {
  final String reason;

  /// The filesystem has no trash at all (a phone, `/boot`), so the item may
  /// be offered for permanent delete, as in GNOME. False for protected
  /// items, such as a drive's own folder.
  final bool noTrashOnFilesystem;

  const TrashUnavailable(this.reason, {this.noTrashOnFilesystem = false});

  @override
  String toString() => 'TrashUnavailable: $reason';
}

/// Finds an item's trash: home, or its drive's, so trashing is a rename.
class TrashLocations {
  TrashLocations({required FileSystem fs, required TrashSystem system})
    : _fs = fs,
      _system = system;

  final FileSystem _fs;
  final TrashSystem _system;

  /// Removable drives' mount roots; other filesystems have no trash (GLib).
  static const removableMountRoots = ['/media/', '/run/media/', '/mnt/'];

  /// Sticky bit (octal 01000) of a file mode.
  static const _stickyBit = 0x200;

  /// `.Trash`, `.Trash-1000`: a drive's trash folder.
  static final _driveTrashName = RegExp(r'^\.Trash(-\d+)?$');

  /// Whether [path] is the home trash, a drive's trash, or inside one.
  static bool isTrashPath(String path, {required String dataHome}) {
    final homeTrash = p.join(dataHome, 'Trash');
    return path == homeTrash ||
        p.isWithin(homeTrash, path) ||
        p.split(path).any(_driveTrashName.hasMatch);
  }

  TrashLocation get home => homeOf(_system);

  /// The home trash: `Trash` in `$XDG_DATA_HOME`.
  static TrashLocation homeOf(TrashSystem system) =>
      TrashLocation(root: p.join(system.dataHome, 'Trash'));

  /// The trash [path] goes to. [path] must exist. Throws [TrashUnavailable].
  Future<TrashLocation> forPath(String path) async {
    final mounts = await _system.mountPoints();
    final realPath = await realPathOf(path);
    final mount = _mountOf(realPath, mounts);
    final homeMount = _mountOf(
      await _resolveExisting(_system.dataHome),
      mounts,
    );
    if (mount == homeMount) return home;

    if (!removableMountRoots.any(mount.startsWith)) {
      throw TrashUnavailable(
        '$mount is not a removable drive',
        noTrashOnFilesystem: true,
      );
    }
    if (realPath == mount) {
      throw const TrashUnavailable('A drive itself can\'t be trashed');
    }
    return _driveTrash(mount);
  }

  /// Whether items in [folder] can be trashed; not on phones. Creates nothing.
  Future<bool> canTrashIn(String folder) async {
    try {
      final mounts = await _system.mountPoints();
      final real = await _resolveExisting(folder);
      if (isTrashPath(real, dataHome: _system.dataHome)) return false;
      final mount = _mountOf(real, mounts);
      final homeMount = _mountOf(
        await _resolveExisting(_system.dataHome),
        mounts,
      );
      return mount == homeMount || removableMountRoots.any(mount.startsWith);
    } on FileSystemException catch (e) {
      AppLogger.e('Checking trash for $folder', error: e);
      return false;
    }
  }

  /// [path] with its folder's symlinks resolved.
  Future<String> realPathOf(String path) async {
    final parent = await _fs.directory(p.dirname(path)).resolveSymbolicLinks();
    return p.join(parent, p.basename(path));
  }

  /// Existing trashes: home and this user's on mounted drives.
  Future<List<TrashLocation>> existing() async {
    final found = <TrashLocation>[];
    if (await _fs.isDirectory(home.root)) found.add(home);

    final uid = await _system.userId();
    final mounts = (await _system.mountPoints()).toSet();
    for (final mount in mounts) {
      if (!removableMountRoots.any(mount.startsWith)) continue;
      for (final root in [
        p.join(mount, '.Trash', '$uid'),
        p.join(mount, '.Trash-$uid'),
      ]) {
        if (await _fs.isDirectory(root) && !await _fs.isLink(root)) {
          found.add(TrashLocation(root: root, topdir: mount));
        }
      }
    }
    return found;
  }

  /// Whether both paths are on the same filesystem; either may not exist.
  Future<bool> sameMount(String path, String otherPath) async {
    final mounts = await _system.mountPoints();
    return _mountOf(await _resolveExisting(path), mounts) ==
        _mountOf(await _resolveExisting(otherPath), mounts);
  }

  /// Creates `files/` and `info/`; a new trash folder is made private.
  Future<void> ensureExists(TrashLocation location) async {
    final root = _fs.directory(location.root);
    final isNew = !await root.exists();
    await root.create(recursive: true);
    if (isNew) await _system.makePrivate(root.path);
    await _fs.directory(location.filesDir).create();
    await _fs.directory(location.infoDir).create();
  }

  /// `.Trash/$uid` if `.Trash` is a sticky real folder, else `.Trash-$uid`.
  Future<TrashLocation> _driveTrash(String topdir) async {
    final uid = await _system.userId();

    final shared = p.join(topdir, '.Trash');
    if (await _fs.isDirectory(shared)) {
      if (await _fs.isLink(shared)) {
        AppLogger.i('Ignoring $shared: it is a symlink');
      } else if ((await _fs.stat(shared)).mode & _stickyBit == 0) {
        AppLogger.i('Ignoring $shared: sticky bit not set');
      } else {
        final location = TrashLocation(
          root: p.join(shared, '$uid'),
          topdir: topdir,
        );
        try {
          await ensureExists(location);
          return location;
        } on FileSystemException catch (e) {
          AppLogger.i('Can\'t use ${location.root}: $e');
        }
      }
    }

    final own = TrashLocation(
      root: p.join(topdir, '.Trash-$uid'),
      topdir: topdir,
    );
    if (await _fs.isLink(own.root)) {
      throw TrashUnavailable('${own.root} is a symlink');
    }
    try {
      await ensureExists(own);
    } on FileSystemException catch (e) {
      throw TrashUnavailable('Can\'t create ${own.root}: ${e.message}');
    }
    return own;
  }

  /// Longest mount point containing [path]; `/` if none is known.
  static String _mountOf(String path, List<String> mounts) {
    var best = '/';
    for (final mount in mounts) {
      final within = mount == '/' || path == mount || p.isWithin(mount, path);
      if (within && mount.length > best.length) best = mount;
    }
    return best;
  }

  /// [path] resolved through its nearest existing ancestor.
  Future<String> _resolveExisting(String path) async {
    var existing = path;
    final rest = <String>[];
    while (!await _fs.directory(existing).exists()) {
      final parent = p.dirname(existing);
      if (parent == existing) return path;
      rest.insert(0, p.basename(existing));
      existing = parent;
    }
    final real = await _fs.directory(existing).resolveSymbolicLinks();
    return p.joinAll([real, ...rest]);
  }
}
