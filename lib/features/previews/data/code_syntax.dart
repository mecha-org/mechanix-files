import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:mechanix_files/features/previews/data/code_languages.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/re_highlight.dart';

/// Syntax highlighting for re_editor that keeps the UI thread free.
///
/// A worker isolate holds the text and colors it in chunks of
/// [_chunkLines] lines in the background: the chunks on screen first, then
/// outward, ahead in the scroll direction first, so chunks are usually
/// ready before they scroll in. Each chunk starts [_syncLines]
/// lines earlier so multi-line comments and strings get the right state
/// (the "sync" approach Vim and other editors use). Results come back as one
/// typed list per chunk, moved without copying.
///
/// Used as the controller's `spanBuilder`; re_editor's own highlighting
/// colors the whole file at once and copies every span back, which is too
/// slow on the device for large files.
class CodeSyntaxHighlighter {
  CodeSyntaxHighlighter({
    required String path,
    required Map<String, TextStyle> theme,
  }) : _path = path {
    theme.forEach((key, style) {
      if (key == 'root') return;
      _styleKeys.add(key);
      _styles.add(style);
    });
  }

  static const _chunkLines = 200;
  static const _syncLines = 100;

  /// Chunks colored ahead and behind the one on screen.
  static const _prefetchChunks = 8;

  /// Wait after an edit before coloring again.
  static const _updateDelay = Duration(milliseconds: 300);

  final String _path;
  final _styleKeys = <String>[];
  final _styles = <TextStyle>[];

  /// Repaints the editor when a chunk on screen gets its colors.
  VoidCallback? onChanged;

  CodeLineEditingController? _controller;
  CodeLines? _sentLines;
  ReceivePort? _port;
  Isolate? _isolate;
  SendPort? _worker;
  int _version = 0;
  final _chunks = <int, _Chunk>{};
  bool _repaintScheduled = false;

  // Chunks on screen: collected while a frame builds lines, sent when the
  // frame ends. Lines aren't built in screen order (scrolling up builds the
  // new top line first), so the range is taken over the whole frame.
  int? _frameFirst;
  int? _frameLast;
  bool _frameEndScheduled = false;
  int? _visibleFirst;
  int? _visibleLast;
  Timer? _updateTimer;
  bool _disposed = false;

  /// Starts the worker with the controller's text.
  Future<void> attach(CodeLineEditingController controller) async {
    _controller = controller..addListener(_onCodeChanged);
    final port = ReceivePort();
    _port = port;
    port.listen(_onMessage);
    final isolate = await Isolate.spawn(_workerMain, (
      port.sendPort,
      _path,
      _styleKeys,
    ), debugName: 'CodeSyntax');
    if (_disposed) {
      isolate.kill(priority: Isolate.immediate);
    } else {
      _isolate = isolate;
    }
  }

  void dispose() {
    _disposed = true;
    _updateTimer?.cancel();
    _controller?.removeListener(_onCodeChanged);
    _isolate?.kill(priority: Isolate.immediate);
    _port?.close();
  }

  /// re_editor's `spanBuilder`: colors a line from its chunk, or shows it
  /// plain until the chunk is ready.
  TextSpan build({
    required BuildContext context,
    required int index,
    required CodeLine codeLine,
    required TextSpan textSpan,
    required TextStyle style,
  }) {
    final chunkIndex = index ~/ _chunkLines;
    _noteBuilt(chunkIndex);

    final chunk = _chunks[chunkIndex];
    if (chunk == null) return textSpan;

    // After an edit the chunk may be a version behind until it's redone;
    // runs past the line's end are dropped.
    final text = codeLine.text;
    final runs = chunk.runs(index - chunkIndex * _chunkLines);
    if (runs == null || runs.isEmpty) return textSpan;
    final spans = <TextSpan>[];
    var position = 0;
    for (var i = 0; i + 2 < runs.length; i += 3) {
      final start = runs[i];
      final end = runs[i + 1] < text.length ? runs[i + 1] : text.length;
      if (start >= end || start < position) continue;
      if (start > position) {
        spans.add(TextSpan(text: text.substring(position, start)));
      }
      spans.add(
        TextSpan(text: text.substring(start, end), style: _styles[runs[i + 2]]),
      );
      position = end;
    }
    if (spans.isEmpty) return textSpan;
    if (position < text.length) {
      spans.add(TextSpan(text: text.substring(position)));
    }
    return TextSpan(style: style, children: spans);
  }

  void _noteBuilt(int chunkIndex) {
    final first = _frameFirst;
    final last = _frameLast;
    _frameFirst = first == null || chunkIndex < first ? chunkIndex : first;
    _frameLast = last == null || chunkIndex > last ? chunkIndex : last;
    if (_frameEndScheduled) return;
    _frameEndScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _frameEndScheduled = false;
      _publishVisible();
    });
  }

  /// Tells the worker which chunks are on screen, if that changed.
  void _publishVisible() {
    final first = _frameFirst;
    final last = _frameLast;
    _frameFirst = null;
    _frameLast = null;
    if (first == null || last == null || _disposed) return;
    if (first == _visibleFirst && last == _visibleLast) return;
    _visibleFirst = first;
    _visibleLast = last;
    _worker?.send((first: first, last: last));
  }

  bool _isVisible(int chunkIndex) {
    final first = _visibleFirst;
    final last = _visibleLast;
    return first != null &&
        last != null &&
        chunkIndex >= first &&
        chunkIndex <= last;
  }

  void _onMessage(dynamic message) {
    if (_disposed) return;
    switch (message) {
      case SendPort worker:
        _worker = worker;
        _sendText();
      case (int version, int chunkIndex, TransferableTypedData data):
        if (version != _version) return;
        _chunks[chunkIndex] = _Chunk(data.materialize().asInt32List());
        if (_isVisible(chunkIndex)) _scheduleRepaint();
    }
  }

  /// One repaint per frame, however many chunks arrive.
  void _scheduleRepaint() {
    if (_repaintScheduled) return;
    _repaintScheduled = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _repaintScheduled = false;
      if (!_disposed) onChanged?.call();
    });
  }

  void _sendText() {
    final lines = _controller?.codeLines;
    final worker = _worker;
    if (lines == null || worker == null) return;
    _sentLines = lines;
    _version++;
    worker.send((_version, lines.asString(TextLineBreak.lf)));
    final first = _visibleFirst;
    final last = _visibleLast;
    if (first != null && last != null) {
      worker.send((first: first, last: last));
    }
  }

  void _onCodeChanged() {
    if (identical(_controller?.codeLines, _sentLines)) return;
    _updateTimer?.cancel();
    _updateTimer = Timer(_updateDelay, _sendText);
  }
}

/// Runs of one chunk: per line a count, then (start, end, style) triples.
class _Chunk {
  _Chunk(this._data) {
    var offset = 0;
    while (offset < _data.length) {
      _lineOffsets.add(offset);
      offset += 1 + _data[offset] * 3;
    }
  }

  final Int32List _data;
  final _lineOffsets = <int>[];

  Int32List? runs(int line) {
    if (line < 0 || line >= _lineOffsets.length) return null;
    final offset = _lineOffsets[line];
    return Int32List.sublistView(
      _data,
      offset + 1,
      offset + 1 + _data[offset] * 3,
    );
  }
}

// Worker isolate

/// Lines longer than this aren't tokenized (minified files, data blobs).
const _maxLineLength = 10000;

void _workerMain((SendPort, String, List<String>) args) {
  final (toUi, path, styleKeys) = args;
  final port = ReceivePort();
  toUi.send(port.sendPort);

  final mode = codeLanguageFor(path);
  if (mode == null) {
    port.close();
    return;
  }
  final highlight = Highlight()..registerLanguage('code', mode);
  final styleIds = {for (var i = 0; i < styleKeys.length; i++) styleKeys[i]: i};
  var version = 0;
  var lines = const <String>[];
  var visibleFirst = 0;
  var visibleLast = 0;
  var direction = 1;
  final done = <int>{};
  var scheduled = false;

  /// Next chunk to color: those on screen, then outward, ahead first.
  int? nextChunk() {
    final count =
        (lines.length + CodeSyntaxHighlighter._chunkLines - 1) ~/
        CodeSyntaxHighlighter._chunkLines;
    bool open(int chunk) => chunk >= 0 && chunk < count && !done.contains(chunk);
    for (var chunk = visibleFirst; chunk <= visibleLast; chunk++) {
      if (open(chunk)) return chunk;
    }
    for (var d = 1; d <= CodeSyntaxHighlighter._prefetchChunks; d++) {
      final ahead = direction > 0 ? visibleLast + d : visibleFirst - d;
      final behind = direction > 0 ? visibleFirst - d : visibleLast + d;
      if (open(ahead)) return ahead;
      if (open(behind)) return behind;
    }
    return null;
  }

  // One chunk per event-loop turn, so screen and text messages in between
  // change what comes next.
  void step() {
    scheduled = false;
    final chunk = nextChunk();
    if (chunk == null) return;
    done.add(chunk);
    final data = tokenizeChunk(highlight, lines, chunk, styleIds);
    toUi.send((version, chunk, TransferableTypedData.fromList([data])));
    scheduled = true;
    Timer.run(step);
  }

  void schedule() {
    if (scheduled) return;
    scheduled = true;
    Timer.run(step);
  }

  port.listen((message) {
    switch (message) {
      case (int newVersion, String text):
        version = newVersion;
        lines = text.split('\n');
        done.clear();
        schedule();
      case (first: int first, last: int last):
        if (first != visibleFirst) direction = first > visibleFirst ? 1 : -1;
        visibleFirst = first;
        visibleLast = last;
        schedule();
    }
  });
}

/// Tokenizes chunk [chunkIndex] of [lines], starting [_syncLines] earlier.
@visibleForTesting
Int32List tokenizeChunk(
  Highlight highlight,
  List<String> lines,
  int chunkIndex,
  Map<String, int> styleIds,
) {
  final first = chunkIndex * CodeSyntaxHighlighter._chunkLines;
  final last = (first + CodeSyntaxHighlighter._chunkLines).clamp(
    0,
    lines.length,
  );
  if (first >= last) return Int32List(0);
  final from = (first - CodeSyntaxHighlighter._syncLines).clamp(0, first);

  final code = [
    for (var i = from; i < last; i++)
      lines[i].length > _maxLineLength ? '' : lines[i],
  ].join('\n');
  final collector = _RunCollector(styleIds, last - from);
  try {
    highlight.highlight(code: code, language: 'code').render(collector);
  } catch (_) {
    // Plain text for this chunk.
  }

  final out = <int>[];
  for (var line = first - from; line < last - from; line++) {
    final runs = collector.lines[line];
    out
      ..add(runs.length ~/ 3)
      ..addAll(runs);
  }
  return Int32List.fromList(out);
}

/// Turns the token tree into (start, end, style) runs per line. A token gets
/// the style of its innermost scope that the theme has, as nested text spans
/// inherit their parent's style.
class _RunCollector implements HighlightRenderer {
  _RunCollector(this._styleIds, int lineCount)
    : lines = List.generate(lineCount, (_) => <int>[]);

  final Map<String, int> _styleIds;
  final List<List<int>> lines;
  final _stack = <int>[];
  var _line = 0;
  var _column = 0;

  @override
  void openNode(DataNode node) {
    final style = _styleOf(node.scope);
    _stack.add(style ?? (_stack.isEmpty ? -1 : _stack.last));
  }

  @override
  void closeNode(DataNode node) {
    if (_stack.isNotEmpty) _stack.removeLast();
  }

  @override
  void addText(String text) {
    final style = _stack.isEmpty ? -1 : _stack.last;
    var start = 0;
    while (start <= text.length) {
      final lineBreak = text.indexOf('\n', start);
      final end = lineBreak == -1 ? text.length : lineBreak;
      final length = end - start;
      if (style >= 0 && length > 0 && _line < lines.length) {
        lines[_line]
          ..add(_column)
          ..add(_column + length)
          ..add(style);
      }
      if (lineBreak == -1) {
        _column += length;
        return;
      }
      _line++;
      _column = 0;
      start = lineBreak + 1;
    }
  }

  /// Exact scope, then its dashed form, then shorter prefixes:
  /// "title.function_" falls back to "title".
  int? _styleOf(String? scope) {
    if (scope == null) return null;
    final exact = _styleIds[scope] ?? _styleIds[scope.replaceAll('.', '-')];
    if (exact != null) return exact;
    var name = scope;
    while (true) {
      final dot = name.lastIndexOf('.');
      if (dot <= 0) return null;
      name = name.substring(0, dot);
      final style = _styleIds[name];
      if (style != null) return style;
    }
  }
}
