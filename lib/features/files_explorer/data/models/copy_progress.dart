import 'package:flutter/foundation.dart';

/// Progress of a running copy, and a way to cancel it.
class CopyProgress {
  /// Share of bytes copied so far, from 0 to 1.
  final ValueNotifier<double> fraction = ValueNotifier(0);

  /// Bytes the whole job copies, once measured; measured once only.
  int? totalBytes;

  int _doneBytes = 0;

  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  /// Stops the copy after the current chunk; the partly written file is
  /// removed, files already copied stay.
  void cancel() => _cancelled = true;

  /// Updates [fraction] from [done] of [total] bytes, in 1% steps so the UI
  /// doesn't rebuild for every chunk.
  void report(int done, int total) {
    final value = total <= 0 ? 1.0 : (done / total).clamp(0.0, 1.0);
    if (value >= 1 || value - fraction.value >= 0.01) {
      fraction.value = value;
    }
  }

  /// Adds [bytes] copied, against [totalBytes].
  void addBytes(int bytes) {
    _doneBytes += bytes;
    report(_doneBytes, totalBytes ?? 0);
  }

  void dispose() => fraction.dispose();
}
