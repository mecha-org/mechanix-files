import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/core/services/desktop_entry.dart';

void main() {
  DesktopEntry entry({String id = 'org.example.Viewer.desktop'}) =>
      DesktopEntry(id: id, path: '/apps/$id', name: 'Viewer');

  group('parse', () {
    test('reads the main group only, unlocalized keys', () {
      final e = DesktopEntry.parse('a.desktop', '/a.desktop', '''
[Desktop Entry]
Name=Viewer
Name[fr]=Visionneuse
Exec=viewer %U
DBusActivatable=true

[Desktop Action new]
Exec=viewer --new
''')!;
      expect(e.name, 'Viewer');
      expect(e.dbusActivatable, isTrue);
      expect(e.hidden, isFalse);
    });
  });

  test('bus name and object path', () {
    final e = entry(id: 'org.gnome.Image-Viewer.desktop');
    expect(e.busName, 'org.gnome.Image-Viewer');
    expect(e.objectPath, '/org/gnome/Image_Viewer');
  });

  test('applicationDirs follows XDG order and defaults', () {
    expect(applicationDirs({'HOME': '/home/u'}), [
      '/home/u/.local/share/applications',
      '/usr/local/share/applications',
      '/usr/share/applications',
    ]);
    expect(
      applicationDirs({'XDG_DATA_HOME': '/d', 'XDG_DATA_DIRS': '/s1:/s2'}),
      ['/d/applications', '/s1/applications', '/s2/applications'],
    );
  });

  test('findDesktopEntry checks dirs in order and subfolder IDs', () async {
    final fs = MemoryFileSystem();
    fs.file('/high/applications/a.desktop')
      ..createSync(recursive: true)
      ..writeAsStringSync('[Desktop Entry]\nName=High\n');
    fs.file('/low/applications/a.desktop')
      ..createSync(recursive: true)
      ..writeAsStringSync('[Desktop Entry]\nName=Low\n');
    fs.file('/low/applications/kde/b.desktop')
      ..createSync(recursive: true)
      ..writeAsStringSync('[Desktop Entry]\nName=Kde\n');

    final dirs = ['/high/applications', '/low/applications'];
    expect((await findDesktopEntry(fs, 'a.desktop', dirs))?.name, 'High');
    expect((await findDesktopEntry(fs, 'kde-b.desktop', dirs))?.name, 'Kde');
    expect(await findDesktopEntry(fs, 'none.desktop', dirs), isNull);
  });
}
