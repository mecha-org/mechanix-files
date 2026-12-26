import 'dart:convert';

/// Contents of a `.trashinfo` file (freedesktop Trash spec):
///
/// ```ini
/// [Trash Info]
/// Path=/home/mecha/Documents/Report%20final.pdf
/// DeletionDate=2026-12-11T14:29:03
/// ```
class TrashInfo {
  /// Absolute in the home trash, relative to the drive in a drive's trash.
  final String path;

  /// Local time; null if missing or unreadable.
  final DateTime? deletedAt;

  const TrashInfo({required this.path, this.deletedAt});

  String encode() {
    final buffer =
        StringBuffer()
          ..writeln('[Trash Info]')
          ..writeln('Path=${encodePath(path)}');
    if (deletedAt case final date?) {
      buffer.writeln('DeletionDate=${formatDate(date)}');
    }
    return buffer.toString();
  }

  /// Reads a `.trashinfo`; null if it has no `[Trash Info]` group or `Path`.
  static TrashInfo? parse(String content) {
    var inGroup = false;
    String? path;
    DateTime? deletedAt;
    for (final raw in const LineSplitter().convert(content)) {
      final line = raw.trim();
      if (line.startsWith('[')) {
        inGroup = line == '[Trash Info]';
        continue;
      }
      if (!inGroup) continue;
      final equals = line.indexOf('=');
      if (equals <= 0) continue;
      final key = line.substring(0, equals).trim();
      final value = line.substring(equals + 1).trim();
      if (key == 'Path') {
        path = decodePath(value);
      } else if (key == 'DeletionDate') {
        deletedAt = DateTime.tryParse(value);
      }
    }
    if (path == null || path.isEmpty) return null;
    return TrashInfo(path: path, deletedAt: deletedAt);
  }

  /// Percent-encodes [path], keeping `/` and unreserved characters.
  static String encodePath(String path) {
    final out = StringBuffer();
    for (final byte in utf8.encode(path)) {
      if (_isUnreserved(byte) || byte == 0x2F) {
        out.writeCharCode(byte);
      } else {
        out
          ..write('%')
          ..write(byte.toRadixString(16).toUpperCase().padLeft(2, '0'));
      }
    }
    return out.toString();
  }

  /// Undoes [encodePath]; null if [value] isn't valid percent-encoding.
  static String? decodePath(String value) {
    try {
      return Uri.decodeComponent(value);
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// `YYYY-MM-DDThh:mm:ss`, local time, no time zone.
  static String formatDate(DateTime date) {
    String two(int n) => n.toString().padLeft(2, '0');
    final local = date.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-${two(local.month)}-'
        '${two(local.day)}T${two(local.hour)}:${two(local.minute)}:'
        '${two(local.second)}';
  }

  static bool _isUnreserved(int byte) =>
      (byte >= 0x30 && byte <= 0x39) || // 0-9
      (byte >= 0x41 && byte <= 0x5A) || // A-Z
      (byte >= 0x61 && byte <= 0x7A) || // a-z
      byte == 0x2D || // -
      byte == 0x5F || // _
      byte == 0x2E || // .
      byte == 0x7E; // ~
}
