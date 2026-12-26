import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/features/search/data/search_filter.dart';
import 'package:mechanix_files/features/search/data/search_tags.dart';
import 'package:path/path.dart' as p;

void main() {
  late List<FileSystemEntity> entities;

  setUp(() {
    final fs = MemoryFileSystem();
    for (final name in [
      'some.pdf',
      'something.jpg',
      'handsome.mp3',
      'notes.md',
      'report.pdf',
    ]) {
      fs.file('/root/$name').createSync(recursive: true);
    }
    fs.directory('/root/Some folder').createSync(recursive: true);
    entities = fs.directory('/root').listSync();
  });

  List<String> names(List<FileSystemEntity> list) =>
      [for (final e in list) p.basename(e.path)];

  test('matches names ignoring case, prefix matches first', () {
    expect(names(filterSearchResults(entities, 'SOME', {})), [
      'Some folder',
      'some.pdf',
      'something.jpg',
      'handsome.mp3',
    ]);
  });

  test('a tag alone lists files of that type, not folders', () {
    expect(names(filterSearchResults(entities, '', {SearchTag.pdf})), [
      'report.pdf',
      'some.pdf',
    ]);
  });

  test('several tags match any of their types', () {
    expect(
      names(
        filterSearchResults(entities, 'some', {
          SearchTag.pdf,
          SearchTag.audio,
        }),
      ),
      ['some.pdf', 'handsome.mp3'],
    );
  });

  test('nothing typed and no tags gives no results', () {
    expect(filterSearchResults(entities, '  ', {}), isEmpty);
  });

  test('filterByName orders any items by a name, prefix matches first', () {
    final labels = ['Home', 'Documents', 'Downloads', 'Music'];
    expect(filterByName(labels, (l) => l, 'do'), ['Documents', 'Downloads']);
    expect(filterByName(labels, (l) => l, 'm'), ['Music', 'Documents', 'Home']);
    expect(filterByName(labels, (l) => l, ''), [
      'Documents',
      'Downloads',
      'Home',
      'Music',
    ]);
  });
}
