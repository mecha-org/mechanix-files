import 'dart:async';

import 'package:file/file.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/features/trash/data/models/trash_location.dart';

/// Reports trash changes by any program (inotify), [debounce] after the
/// last one.
class TrashWatcher {
  TrashWatcher({
    required FileSystem fs,
    this.debounce = const Duration(milliseconds: 300),
  }) : _fs = fs;

  final FileSystem _fs;
  final Duration debounce;

  final _changes = StreamController<void>.broadcast();
  final _watches = <String, StreamSubscription<FileSystemEvent>>{};
  Timer? _timer;

  Stream<void> get changes => _changes.stream;

  /// Watches `files/` and `info/` of [locations]; drops trashes gone.
  void watch(List<TrashLocation> locations) {
    final wanted = {
      for (final location in locations) ...[
        location.filesDir,
        location.infoDir,
      ],
    };
    for (final path in _watches.keys.toList()) {
      if (!wanted.contains(path)) _watches.remove(path)?.cancel();
    }
    for (final path in wanted) {
      if (!_watches.containsKey(path)) _watchFolder(path);
    }
  }

  void _watchFolder(String path) {
    final folder = _fs.directory(path);
    if (!folder.existsSync()) return;
    try {
      _watches[path] = folder.watch().listen(
        (_) => _changed(),
        onError: (Object e) {
          AppLogger.e('Watching $path', error: e);
          _watches.remove(path)?.cancel();
        },
        // The folder was deleted or its drive unmounted.
        onDone: () => _watches.remove(path),
      );
    } on UnsupportedError {
      // In-memory file systems (tests) can't be watched.
    } on FileSystemException catch (e) {
      AppLogger.e('Watching $path', error: e);
    }
  }

  void _changed() {
    _timer?.cancel();
    _timer = Timer(debounce, () {
      if (!_changes.isClosed) _changes.add(null);
    });
  }

  Future<void> dispose() async {
    _timer?.cancel();
    for (final watch in _watches.values) {
      await watch.cancel();
    }
    _watches.clear();
    await _changes.close();
  }
}
