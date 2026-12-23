import 'package:flutter/foundation.dart';

/// Progress of a permanent delete, in top-level items, with cancel.
class DeleteProgress {
  /// Items deleted so far, and how many there are.
  final ValueNotifier<({int done, int total})> count = ValueNotifier((
    done: 0,
    total: 0,
  ));

  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  /// Stops after the current item.
  void cancel() => _cancelled = true;

  void report(int done, int total) => count.value = (done: done, total: total);

  void dispose() => count.dispose();
}
