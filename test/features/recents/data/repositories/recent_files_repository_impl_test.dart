import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/core/constants/app_limits.dart';
import 'package:mechanix_files/features/recents/data/models/recent_files.dart';
import 'package:mechanix_files/features/recents/data/repositories/recent_files_repository_impl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Key the repository stores the list under.
const _key = 'recent_files';

/// Starts the in-memory preferences with [files] already saved.
void _seed(List<RecentFile> files) {
  SharedPreferences.setMockInitialValues({
    _key: jsonEncode(files.map((file) => file.toJson()).toList()),
  });
}

/// What is saved now, in stored order.
Future<List<RecentFile>> _stored() async {
  final prefs = await SharedPreferences.getInstance();
  final json = prefs.getString(_key);
  if (json == null) return [];
  return (jsonDecode(json) as List<dynamic>)
      .map((entry) => RecentFile.fromJson(entry as Map<String, dynamic>))
      .toList();
}

void main() {
  late RecentFilesRepositoryImpl repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repo = RecentFilesRepositoryImpl();
  });

  group('RecentFilesRepositoryImpl', () {
    test('returns an empty list when nothing is saved', () async {
      expect(await repo.getRecentFiles(), isEmpty);
    });

    test('returns recent files sorted by openedAt desc', () async {
      final now = DateTime.now();
      _seed([
        RecentFile(
          path: '/a.txt',
          openedAt: now.subtract(const Duration(minutes: 1)),
        ),
        RecentFile(path: '/b.txt', openedAt: now),
      ]);

      final result = await repo.getRecentFiles();

      expect(result.map((file) => file.path), ['/b.txt', '/a.txt']);
    });

    test('adds new recent file', () async {
      await repo.addRecentFile('/new.txt');

      final stored = await _stored();

      expect(stored.map((file) => file.path), ['/new.txt']);
    });

    test('replaces existing recent file entry', () async {
      final old = DateTime(2025, 1, 1);
      _seed([RecentFile(path: '/dup.txt', openedAt: old)]);

      await repo.addRecentFile('/dup.txt');

      final items = (await _stored()).where((file) => file.path == '/dup.txt');
      expect(items.length, 1);
      expect(items.single.openedAt.isAfter(old), true);
    });

    test('enforces recent files limit', () async {
      for (var i = 0; i < AppLimits.recentFilesCount + 3; i++) {
        await repo.addRecentFile('/file$i.txt');
      }

      final stored = await _stored();

      expect(stored.length, AppLimits.recentFilesCount);
      // The oldest ones are dropped.
      expect(stored.any((file) => file.path == '/file0.txt'), false);
      expect(stored.first.path, '/file${AppLimits.recentFilesCount + 2}.txt');
    });

    test('keeps most recent at top after multiple inserts', () async {
      await repo.addRecentFile('/a.txt');
      await Future.delayed(const Duration(milliseconds: 10));
      await repo.addRecentFile('/b.txt');

      final result = await repo.getRecentFiles();

      expect(result.first.path, '/b.txt');
    });

    test('does not keep duplicates after repeated add', () async {
      await repo.addRecentFile('/same.txt');
      await repo.addRecentFile('/same.txt');

      final count =
          (await _stored()).where((file) => file.path == '/same.txt').length;

      expect(count, 1);
    });

    test('moves a re-opened file to the top', () async {
      await repo.addRecentFile('/a.txt');
      await repo.addRecentFile('/b.txt');
      await repo.addRecentFile('/a.txt');

      final stored = await _stored();

      expect(stored.map((file) => file.path), ['/a.txt', '/b.txt']);
    });

    test('skips malformed entries', () async {
      SharedPreferences.setMockInitialValues({
        _key: jsonEncode([
          {'path': '/ok.txt', 'openedAt': DateTime(2025).toIso8601String()},
          {'path': '/bad.txt'},
          'not an object',
        ]),
      });

      final result = await repo.getRecentFiles();

      expect(result.map((file) => file.path), ['/ok.txt']);
    });

    test('returns an empty list when the saved value is not valid JSON', () async {
      SharedPreferences.setMockInitialValues({_key: 'not json'});

      expect(await repo.getRecentFiles(), isEmpty);
    });

    test('removes a file from the list, keeping the rest', () async {
      final now = DateTime.now();
      _seed([
        RecentFile(path: '/a.txt', openedAt: now),
        RecentFile(path: '/b.txt', openedAt: now),
      ]);

      expect(await repo.removeRecentFile('/a.txt'), true);

      expect((await _stored()).map((file) => file.path), ['/b.txt']);
    });
  });
}
