import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart';

/// Find controller for re_editor that stays fast on large files.
///
/// re_editor's own controller sends every line to its isolate and back with
/// the result, and finds each match's line by scanning from the first line.
/// This one sends the text once as a single string, scans it in one pass in
/// a short-lived isolate and gets the matches back as one typed list.
class CodeSearchController extends ValueNotifier<CodeFindValue?>
    implements CodeFindController {
  CodeSearchController(this._controller) : super(null) {
    _controller.addListener(_onCodeChanged);
    findInputController.addListener(_onPatternChanged);
  }

  /// Matches found and highlighted at most, as editors like VS Code do.
  static const maxMatches = 10000;

  /// Wait after an edit before searching again.
  static const _researchDelay = Duration(milliseconds: 300);

  final CodeLineEditingController _controller;

  @override
  final findInputController = TextEditingController();

  @override
  final replaceInputController = TextEditingController();

  @override
  final findInputFocusNode = FocusNode();

  @override
  final replaceInputFocusNode = FocusNode();

  /// More than [maxMatches] were found; only the first are kept.
  bool get hasMoreMatches => _hasMore;
  bool _hasMore = false;

  int _generation = 0;
  CodeLines? _searchedLines;
  Timer? _researchTimer;

  @override
  List<CodeLineSelection>? get allMatchSelections => value?.result?.matches;

  @override
  CodeLineSelection? get currentMatchSelection => value?.result?.currentMatch;

  @override
  void findMode() => value ??= const CodeFindValue.empty();

  @override
  void replaceMode() {
    final current = value ?? const CodeFindValue.empty();
    value = current.copyWith(replaceMode: true, result: current.result);
  }

  @override
  void toggleMode() {
    final current = value;
    if (current == null) return;
    value = current.copyWith(
      replaceMode: !current.replaceMode,
      result: current.result,
    );
  }

  @override
  void focusOnFindInput() => findInputFocusNode.requestFocus();

  @override
  void focusOnReplaceInput() => replaceInputFocusNode.requestFocus();

  @override
  void close() {
    _generation++;
    _researchTimer?.cancel();
    _searchedLines = null;
    _hasMore = false;
    value = null;
  }

  @override
  void toggleCaseSensitive() => _updateOption(
    (option) => option.copyWith(caseSensitive: !option.caseSensitive),
  );

  @override
  void toggleRegex() =>
      _updateOption((option) => option.copyWith(regex: !option.regex));

  @override
  void previousMatch() {
    final current = value;
    final result = current?.result;
    if (current == null || result == null || result.matches.isEmpty) return;
    value = current.copyWith(result: result.previous);
  }

  @override
  void nextMatch() {
    final current = value;
    final result = current?.result;
    if (current == null || result == null || result.matches.isEmpty) return;
    value = current.copyWith(result: result.next);
  }

  @override
  void replaceMatch() {
    final match = currentMatchSelection;
    if (match == null) return;
    _controller.selection = match;
    _controller.replaceSelection(replaceInputController.text);
  }

  @override
  void replaceAllMatches() {
    final matches = allMatchSelections;
    if (matches == null) return;
    // From the end, so earlier positions stay valid.
    for (final match in matches.reversed) {
      _controller.selection = match;
      _controller.replaceSelection(replaceInputController.text);
    }
  }

  /// Folding is off in the preview, so matches are already selections.
  @override
  CodeLineSelection? convertMatchToSelection(CodeLineSelection match) => match;

  @override
  void dispose() {
    _generation++;
    _researchTimer?.cancel();
    _controller.removeListener(_onCodeChanged);
    findInputController.dispose();
    replaceInputController.dispose();
    findInputFocusNode.dispose();
    replaceInputFocusNode.dispose();
    super.dispose();
  }

  void _onPatternChanged() {
    final pattern = findInputController.text;
    final current = value;
    if (current == null || current.option.pattern == pattern) return;
    _updateOption((option) => option.copyWith(pattern: pattern));
  }

  void _updateOption(CodeFindOption Function(CodeFindOption) update) {
    final current = value;
    if (current == null) return;
    value = current.copyWith(
      option: update(current.option),
      result: null,
      searching: true,
    );
    _search();
  }

  /// Edits move matches: search again once typing pauses.
  void _onCodeChanged() {
    final current = value;
    if (current == null || current.option.pattern.isEmpty) return;
    if (identical(_controller.codeLines, _searchedLines)) return;
    _researchTimer?.cancel();
    _researchTimer = Timer(_researchDelay, _search);
  }

  Future<void> _search() async {
    final generation = ++_generation;
    final current = value;
    if (current == null) return;
    final option = current.option;
    if (option.pattern.isEmpty) {
      _hasMore = false;
      value = current.copyWith(result: null, searching: false);
      return;
    }

    final lines = _controller.codeLines;
    _searchedLines = lines;
    final found = await _findInIsolate(
      lines.asString(TextLineBreak.lf),
      option,
    );
    // A newer search or close() replaced this one.
    if (generation != _generation || value == null) return;

    final count = found.length ~/ 3;
    _hasMore = count > maxMatches;
    final matches = <CodeLineSelection>[
      for (var i = 0; i < count && i < maxMatches; i++)
        CodeLineSelection(
          baseIndex: found[i * 3],
          baseOffset: found[i * 3 + 1],
          extentIndex: found[i * 3],
          extentOffset: found[i * 3 + 2],
        ),
    ];
    value = value!.copyWith(
      searching: false,
      result:
          matches.isEmpty
              ? null
              : CodeFindResult(
                index: _firstMatchFrom(matches, _controller.selection.start),
                matches: matches,
                option: option,
                codeLines: lines,
                dirty: false,
              ),
    );
  }

  /// First match at or after [position], or the first one.
  static int _firstMatchFrom(
    List<CodeLineSelection> matches,
    CodeLinePosition position,
  ) {
    var low = 0;
    var high = matches.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      final start = matches[mid].start;
      final before =
          start.index < position.index ||
          (start.index == position.index && start.offset < position.offset);
      if (before) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low < matches.length ? low : 0;
  }

  /// Static, so the isolate closure captures only these arguments.
  static Future<Int32List> _findInIsolate(String text, CodeFindOption option) {
    final pattern = option.pattern;
    final caseSensitive = option.caseSensitive;
    final regex = option.regex;
    return Isolate.run(
      () => findMatches(text, pattern, caseSensitive, regex, maxMatches + 1),
    );
  }
}

/// Matches of [pattern] in [text] as (line, start, end) triples, at most
/// [limit]. One pass: the line number advances with the matches.
@visibleForTesting
Int32List findMatches(
  String text,
  String pattern,
  bool caseSensitive,
  bool regex,
  int limit,
) {
  final RegExp regExp;
  try {
    regExp = RegExp(
      regex ? pattern : RegExp.escape(pattern),
      caseSensitive: caseSensitive,
    );
  } on FormatException {
    return Int32List(0);
  }

  final found = <int>[];
  var line = 0;
  var lineStart = 0;
  var nextBreak = text.indexOf('\n');
  for (final match in regExp.allMatches(text)) {
    if (match.end == match.start) continue;
    while (nextBreak != -1 && nextBreak < match.start) {
      line++;
      lineStart = nextBreak + 1;
      nextBreak = text.indexOf('\n', lineStart);
    }
    // A regex match across lines is cut at the line end.
    final end =
        nextBreak != -1 && match.end > nextBreak ? nextBreak : match.end;
    found
      ..add(line)
      ..add(match.start - lineStart)
      ..add(end - lineStart);
    if (found.length ~/ 3 >= limit) break;
  }
  return Int32List.fromList(found);
}
