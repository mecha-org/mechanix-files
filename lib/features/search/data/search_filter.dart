import 'package:file/file.dart';
import 'package:mechanix_files/features/search/data/search_tags.dart';
import 'package:path/path.dart' as p;

/// The [items] whose name (from [nameOf]) contains [text], ignoring case.
/// Names starting with [text] come first, then the rest, each A to Z. With
/// nothing typed, all [items] A to Z.
List<T> filterByName<T>(
  Iterable<T> items,
  String Function(T item) nameOf,
  String text,
) {
  final q = text.trim().toLowerCase();
  final starts = <(String, T)>[];
  final others = <(String, T)>[];

  for (final item in items) {
    final lower = nameOf(item).toLowerCase();
    if (q.isEmpty) {
      others.add((lower, item));
      continue;
    }
    final at = lower.indexOf(q);
    if (at < 0) continue;
    (at == 0 ? starts : others).add((lower, item));
  }

  int byName((String, T) a, (String, T) b) => a.$1.compareTo(b.$1);
  starts.sort(byName);
  others.sort(byName);

  return [for (final e in starts) e.$2, for (final e in others) e.$2];
}

/// [filterByName] on [entities], keeping only files of any of [tags] when
/// there are tags. Nothing typed and no tags gives nothing.
List<FileSystemEntity> filterSearchResults(
  Iterable<FileSystemEntity> entities,
  String text,
  Set<SearchTag> tags,
) {
  if (text.trim().isEmpty && tags.isEmpty) return const [];

  final typed =
      tags.isEmpty
          ? entities
          : entities.where(
            (e) =>
                e is! Directory &&
                tags.any((t) => t.matches(p.basename(e.path))),
          );

  return filterByName(typed, (e) => p.basename(e.path), text);
}
