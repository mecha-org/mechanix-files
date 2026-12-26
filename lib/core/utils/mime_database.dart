import 'dart:io' as io;

import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:path/path.dart' as p;

/// File type names from the freedesktop.org shared-mime-info database
/// (`/usr/share/mime`), the same source GNOME Files and Dolphin use.
class MimeDatabase {
  MimeDatabase._();

  static final MimeDatabase instance = MimeDatabase._();

  List<_Glob>? _globs;
  final Map<String, Map<String, String>> _comments = {};

  /// Description of the file at [path] in [locale] (e.g. "hi", "pt_BR"),
  /// or null if it is not known.
  String? describe(String path, String locale) {
    final type = mimeTypeFor(path);
    if (type == null) return null;
    return commentFor(type, locale);
  }

  /// MIME type of the file at [path] from its name, e.g. "video/quicktime".
  String? mimeTypeFor(String path) {
    final name = p.basename(path);
    final lower = name.toLowerCase();
    _Glob? best;
    for (final glob in _loadGlobs()) {
      if (!glob.matches(name, lower)) continue;
      if (best == null ||
          glob.weight > best.weight ||
          (glob.weight == best.weight &&
              glob.pattern.length > best.pattern.length)) {
        best = glob;
      }
    }
    return best?.type;
  }

  /// The `<comment>` of [type] in [locale], else the untranslated one.
  String? commentFor(String type, String locale) {
    final comments = _comments.putIfAbsent(type, () => _loadComments(type));
    final full = locale.replaceAll('-', '_');
    final language = full.split('_').first;
    return comments[full] ?? comments[language] ?? comments[''];
  }

  /// Folders holding `mime/`, most important first (XDG base dir spec).
  static List<String> _dataDirs() {
    final env = io.Platform.environment;
    final home = env['HOME'] ?? '';
    final dataHome = env['XDG_DATA_HOME'];
    final dataDirs = env['XDG_DATA_DIRS'];
    return [
      if (dataHome != null && dataHome.isNotEmpty)
        dataHome
      else if (home.isNotEmpty)
        '$home/.local/share',
      ...(dataDirs != null && dataDirs.isNotEmpty
              ? dataDirs
              : '/usr/local/share:/usr/share')
          .split(':')
          .where((dir) => dir.isNotEmpty),
    ];
  }

  /// Reads every `globs2` file once.
  List<_Glob> _loadGlobs() {
    final cached = _globs;
    if (cached != null) return cached;

    final globs = <_Glob>[];
    for (final dir in _dataDirs()) {
      try {
        final file = AppFileSystem.instance.file('$dir/mime/globs2');
        if (!file.existsSync()) continue;
        for (final line in file.readAsLinesSync()) {
          if (line.isEmpty || line.startsWith('#')) continue;
          final parts = line.split(':');
          if (parts.length < 3 || parts[2] == '__NOGLOBS__') continue;
          final weight = int.tryParse(parts[0]);
          if (weight == null) continue;
          final flags = parts.length > 3 ? parts[3].split(',') : const [];
          globs.add(_Glob(weight, parts[1], parts[2], flags.contains('cs')));
        }
      } catch (_) {
        // Unreadable database: skip it.
      }
    }
    return _globs = globs;
  }

  /// Reads `mime/<type>.xml`, keyed by `xml:lang` ('' for untranslated).
  Map<String, String> _loadComments(String type) {
    final comments = <String, String>{};
    for (final dir in _dataDirs()) {
      try {
        final file = AppFileSystem.instance.file('$dir/mime/$type.xml');
        if (!file.existsSync()) continue;
        final xml = file.readAsStringSync();
        for (final match in _commentPattern.allMatches(xml)) {
          final lang = match.group(1) ?? '';
          comments.putIfAbsent(lang, () => _unescape(match.group(2)!.trim()));
        }
        if (comments.isNotEmpty) break;
      } catch (_) {
        // Unreadable file: try the next folder.
      }
    }
    return comments;
  }

  static final _commentPattern = RegExp(
    r'<comment(?:\s+xml:lang="([^"]+)")?\s*>([^<]*)</comment>',
  );

  static String _unescape(String text) => text
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}

/// One `globs2` entry.
class _Glob {
  final int weight;
  final String type;
  final String pattern;
  final bool caseSensitive;

  /// Set for the common `*.ext` form, matched with [String.endsWith].
  final String? _suffix;

  /// Set for other wildcard patterns; literal names use neither.
  final RegExp? _regex;

  _Glob._(
    this.weight,
    this.type,
    this.pattern,
    this.caseSensitive,
    this._suffix,
    this._regex,
  );

  factory _Glob(int weight, String type, String raw, bool caseSensitive) {
    final pattern = caseSensitive ? raw : raw.toLowerCase();
    final wildcard = RegExp(r'[*?\[]');
    String? suffix;
    RegExp? regex;
    if (pattern.startsWith('*') && !pattern.substring(1).contains(wildcard)) {
      suffix = pattern.substring(1);
    } else if (pattern.contains(wildcard)) {
      regex = _toRegex(pattern);
    }
    return _Glob._(weight, type, pattern, caseSensitive, suffix, regex);
  }

  bool matches(String name, String lowerName) {
    final target = caseSensitive ? name : lowerName;
    final suffix = _suffix;
    if (suffix != null) return target.endsWith(suffix);
    final regex = _regex;
    if (regex != null) return regex.hasMatch(target);
    return target == pattern;
  }

  /// Shell glob to regex: `*`, `?` and `[...]` classes.
  static RegExp _toRegex(String glob) {
    final out = StringBuffer('^');
    for (var i = 0; i < glob.length; i++) {
      final c = glob[i];
      if (c == '*') {
        out.write('.*');
      } else if (c == '?') {
        out.write('.');
      } else if (c == '[') {
        final end = glob.indexOf(']', i + 1);
        if (end == -1) {
          out.write(r'\[');
        } else {
          var cls = glob.substring(i + 1, end);
          if (cls.startsWith('!')) cls = '^${cls.substring(1)}';
          out.write('[${cls.replaceAll(r'\', r'\\')}]');
          i = end;
        }
      } else {
        out.write(RegExp.escape(c));
      }
    }
    out.write(r'$');
    return RegExp(out.toString());
  }
}
