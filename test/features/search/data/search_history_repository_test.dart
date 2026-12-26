import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/core/constants/app_limits.dart';
import 'package:mechanix_files/features/search/data/search_history_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SearchHistoryRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repo = SearchHistoryRepository();
  });

  test('adds newest first and moves repeats to the top', () async {
    await repo.add('invoice');
    await repo.add('/pdf');
    expect(await repo.add('invoice'), ['invoice', '/pdf']);
    expect(await repo.load(), ['invoice', '/pdf']);
  });

  test('ignores blank searches', () async {
    expect(await repo.add('   '), isEmpty);
  });

  test('keeps at most AppLimits.recentSearchesCount', () async {
    for (var i = 0; i < AppLimits.recentSearchesCount + 3; i++) {
      await repo.add('q$i');
    }
    final list = await repo.load();
    expect(list.length, AppLimits.recentSearchesCount);
    expect(list.first, 'q${AppLimits.recentSearchesCount + 2}');
  });

  test('removes one entry or clears all', () async {
    await repo.add('a');
    await repo.add('b');
    expect(await repo.remove('a'), ['b']);
    expect(await repo.clear(), isEmpty);
    expect(await repo.load(), isEmpty);
  });
}
