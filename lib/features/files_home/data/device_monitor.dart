import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:mechanix_files/core/utils/app_logger.dart';

/// Reports drive and phone changes from `gio mount -o`, once per burst of
/// events ([settleDelay] after the last one).
class DeviceMonitor {
  DeviceMonitor({this.settleDelay = const Duration(milliseconds: 700)});

  final Duration settleDelay;

  final _changes = StreamController<void>.broadcast();
  io.Process? _process;
  StreamSubscription<String>? _lines;
  Timer? _settle;
  bool _running = false;

  static final _event = RegExp(r'^(Drive|Volume|Mount) (added|removed|changed):');

  /// Fires after drives or phones changed.
  Stream<void> get changes => _changes.stream;

  /// Starts following events. Returns false if `gio` could not be started.
  Future<bool> start() async {
    if (_running) return true;
    try {
      final process = await io.Process.start('gio', ['mount', '-o']);
      _process = process;
      _running = true;

      _lines = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_onLine);
      process.stderr.drain<void>();

      process.exitCode.then((code) {
        if (!_running) return;
        AppLogger.e('gio mount -o stopped (exit code $code)');
        _running = false;
      });
      return true;
    } catch (e) {
      AppLogger.e('Starting gio mount -o: $e');
      _running = false;
      return false;
    }
  }

  void _onLine(String line) {
    if (!_event.hasMatch(line.trim())) return;
    _settle?.cancel();
    _settle = Timer(settleDelay, () {
      if (!_changes.isClosed) _changes.add(null);
    });
  }

  /// Stops `gio mount -o`.
  Future<void> dispose() async {
    _running = false;
    _settle?.cancel();
    await _lines?.cancel();
    _process?.kill();
    _process = null;
    await _changes.close();
  }
}
