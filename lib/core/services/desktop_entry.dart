import 'package:file/file.dart';
import 'package:path/path.dart' as p;

/// The parts of a `.desktop` file used to open files with it over D-Bus
/// (Desktop Entry spec).
class DesktopEntry {
  /// Desktop file ID, e.g. "org.gnome.Papers.desktop".
  final String id;

  /// Where the file was found.
  final String path;
  final String? name;
  final String? icon;
  final bool hidden;
  final bool dbusActivatable;

  const DesktopEntry({
    required this.id,
    required this.path,
    this.name,
    this.icon,
    this.hidden = false,
    this.dbusActivatable = false,
  });

  /// D-Bus name for a DBusActivatable app: the ID without ".desktop".
  String get busName =>
      id.endsWith('.desktop') ? id.substring(0, id.length - 8) : id;

  /// Object path for [busName]: "/" + name with "." → "/" and "-" → "_".
  String get objectPath =>
      '/${busName.replaceAll('.', '/').replaceAll('-', '_')}';

  /// Reads the `[Desktop Entry]` group of [content]; null if it has none.
  static DesktopEntry? parse(String id, String path, String content) {
    final values = <String, String>{};
    var inEntry = false;
    for (final raw in content.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[')) {
        if (inEntry) break; // only the main group
        inEntry = line == '[Desktop Entry]';
        continue;
      }
      if (!inEntry) continue;
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      // Unlocalized keys only ("Name", not "Name[fr]").
      final key = line.substring(0, eq).trim();
      if (key.contains('[')) continue;
      values[key] = line.substring(eq + 1).trim();
    }
    if (!inEntry && values.isEmpty) return null;

    bool flag(String key) => values[key]?.toLowerCase() == 'true';
    return DesktopEntry(
      id: id,
      path: path,
      name: values['Name'],
      icon: values['Icon'],
      hidden: flag('Hidden'),
      dbusActivatable: flag('DBusActivatable'),
    );
  }
}

/// The `applications` folders to search, highest priority first:
/// `$XDG_DATA_HOME` (default `~/.local/share`), then each `$XDG_DATA_DIRS`
/// (default `/usr/local/share:/usr/share`).
List<String> applicationDirs(Map<String, String> env) {
  final home = env['HOME'] ?? '';
  final dataHome =
      (env['XDG_DATA_HOME']?.isNotEmpty ?? false)
          ? env['XDG_DATA_HOME']!
          : p.join(home, '.local', 'share');
  final dataDirs =
      (env['XDG_DATA_DIRS']?.isNotEmpty ?? false)
          ? env['XDG_DATA_DIRS']!.split(':')
          : const ['/usr/local/share', '/usr/share'];
  return [
    p.join(dataHome, 'applications'),
    for (final dir in dataDirs)
      if (dir.isNotEmpty) p.join(dir, 'applications'),
  ];
}

/// Finds and reads the entry for desktop file [id] in [dirs]. An ID's "-"
/// may stand for a subfolder ("kde-foo.desktop" → "kde/foo.desktop").
Future<DesktopEntry?> findDesktopEntry(
  FileSystem fs,
  String id,
  List<String> dirs,
) async {
  for (final dir in dirs) {
    for (final relative in _idPaths(id)) {
      final file = fs.file(p.join(dir, relative));
      try {
        if (!await file.exists()) continue;
        return DesktopEntry.parse(id, file.path, await file.readAsString());
      } catch (_) {
        // Unreadable: try the next place.
      }
    }
  }
  return null;
}

/// "a-b-c.desktop" → a-b-c.desktop, a/b-c.desktop, a/b/c.desktop.
List<String> _idPaths(String id) {
  final parts = id.split('-');
  final paths = <String>[id];
  for (var i = 1; i < parts.length; i++) {
    paths.add(
      [...parts.sublist(0, i), parts.sublist(i).join('-')].join('/'),
    );
  }
  return paths;
}
