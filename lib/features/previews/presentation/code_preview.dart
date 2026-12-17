import 'dart:async';
import 'dart:convert';
import 'dart:io' show FileSystemException;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_code_editor/flutter_code_editor.dart';
import 'package:flutter_highlight/themes/atom-one-dark.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/data/code_languages.dart';
import 'package:mechanix_files/features/previews/presentation/code_editor/code_field.dart';
import 'package:mechanix_files/features/previews/presentation/document_viewer_bars.dart';
import 'package:mechanix_files/features/previews/presentation/image.dart'
    show showDiscardChangesSheet;
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:mechanix_files/features/search/presentation/search_widgets.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Text/code viewer and editor with syntax highlighting and search.
class CodePreview extends StatefulWidget {
  final String filePath;
  final FileExplorerPageState? state;
  final BuildContext rootContext;

  const CodePreview({
    super.key,
    required this.filePath,
    required this.rootContext,
    this.state,
  });

  @override
  State<CodePreview> createState() => _CodePreviewState();
}

enum _Mode { view, edit }

class _CodePreviewState extends State<CodePreview> {
  static const _textStyle = TextStyle(
    fontFamily: 'monospace',
    fontSize: 13,
    height: 1.4,
  );

  /// CodeField's own top padding.
  static const _fieldTopPadding = 16.0;

  _HighlightingCodeController? _controller;
  final _codeFocus = FocusNode();
  final _scroll = ScrollController();

  bool _hasError = false;

  /// False for non-UTF-8 files: saving would change them.
  bool _canEdit = false;

  /// File uses "\r\n"; saved back with it.
  bool _crlf = false;

  String _savedText = '';
  final _dirty = ValueNotifier<bool>(false);
  _Mode _mode = _Mode.view;
  bool _saving = false;

  /// Bars toggled by tap in view mode.
  bool _showBars = true;

  bool _searching = false;
  final _searchText = PlainTextEditingController();
  final _searchFocus = FocusNode();
  Timer? _searchDebounce;
  List<TextRange> _matches = const [];
  int _matchIndex = 0;

  /// Text the current matches were found in.
  String _searchedText = '';

  /// Text at the last dirty check, to skip cursor-only notifications.
  String? _checkedText;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final file = AppFileSystem.instance.file(widget.filePath);
      final bytes = await file.readAsBytes();

      var text = '';
      var canEdit = true;
      try {
        text = utf8.decode(bytes);
      } on FormatException {
        text = utf8.decode(bytes, allowMalformed: true);
        canEdit = false;
      }
      final crlf = text.contains('\r\n');
      if (crlf) text = text.replaceAll('\r\n', '\n');
      if (!mounted) return;

      final controller = _HighlightingCodeController(
        text: text,
        language: codeLanguageFor(widget.filePath),
      )..addListener(_onControllerChanged);
      _useOwnSearch(controller);
      setState(() {
        _controller = controller;
        _savedText = text;
        _crlf = crlf;
        _canEdit = canEdit;
      });
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  /// Ctrl+F opens our search, not the package's pop-up.
  void _useOwnSearch(CodeController controller) {
    for (final type in controller.actions.keys.toList()) {
      if (type.toString() == 'SearchIntent') {
        controller.actions[type] = CallbackAction<Intent>(
          onInvoke: (_) {
            _startSearch();
            return null;
          },
        );
      }
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _controller?.dispose();
    _codeFocus.dispose();
    _scroll.dispose();
    _dirty.dispose();
    _searchText.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (controller == null || _mode != _Mode.edit) return;
    final text = controller.fullText;
    if (identical(text, _checkedText)) return;
    _checkedText = text;
    _dirty.value = text != _savedText;
    // Edits shift matches: search again.
    if (_searching &&
        _searchText.text.isNotEmpty &&
        controller.text != _searchedText) {
      _scheduleSearch(scroll: false);
    }
  }

  // Edit mode

  void _startEdit() {
    if (!_canEdit) {
      showAppSnackbar(context, AppLocalizations.of(context)!.cantEditFile);
      return;
    }
    _stopSearch();
    setState(() => _mode = _Mode.edit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  /// Back to view; confirms discarding unsaved changes.
  Future<void> _closeEdit() async {
    if (_dirty.value) {
      final discard = await showDiscardChangesSheet(context);
      if (discard != true || !mounted) return;
      _controller?.fullText = _savedText;
      _dirty.value = false;
    }
    _codeFocus.unfocus();
    _stopSearch();
    setState(() => _mode = _Mode.view);
  }

  Future<void> _save() async {
    final controller = _controller;
    if (controller == null || _saving || !_dirty.value) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _saving = true);
    final text = controller.fullText;
    try {
      await _writeSafely(
        widget.filePath,
        _crlf ? text.replaceAll('\n', '\r\n') : text,
      );
      _savedText = text;
      _dirty.value = false;
      if (mounted) showAppSnackbar(context, l10n.fileSaved);
    } catch (_) {
      if (mounted) showAppSnackbar(context, l10n.fileSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Atomic save: temp copy (keeps permissions), write, rename. Symlinks
  /// and unwritable folders are written in place.
  static Future<void> _writeSafely(String path, String content) async {
    final fs = AppFileSystem.instance;
    final target = fs.file(path);
    if (await fs.isLink(path)) {
      await target.writeAsString(content, flush: true);
      return;
    }
    final temp = fs.file(
      p.join(p.dirname(path), '.${p.basename(path)}.mxsave'),
    );
    try {
      await target.copy(temp.path);
    } on FileSystemException {
      await target.writeAsString(content, flush: true);
      return;
    }
    try {
      await temp.writeAsString(content, flush: true);
      await temp.rename(path);
    } catch (_) {
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
  }

  // Search

  void _startSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _stopSearch() {
    _searchDebounce?.cancel();
    _searchText.clear();
    _setMatches(const []);
    if (_searching) setState(() => _searching = false);
  }

  /// X: clears the search, or closes it if empty.
  void _clearSearch() {
    if (_searchText.text.isEmpty) {
      _stopSearch();
      return;
    }
    _searchDebounce?.cancel();
    _searchText.clear();
    _setMatches(const []);
    _searchFocus.requestFocus();
  }

  void _onSearchTextChanged(String _) => _scheduleSearch(scroll: true);

  /// Debounced search. [scroll] jumps to the first match.
  void _scheduleSearch({required bool scroll}) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      final matches = _findMatches(_searchText.text);
      final index =
          scroll || matches.isEmpty
              ? 0
              : _matchIndex.clamp(0, matches.length - 1);
      _setMatches(matches, index);
      if (scroll && matches.isNotEmpty) _scrollToMatch();
    });
  }

  /// Case-insensitive matches.
  List<TextRange> _findMatches(String query) {
    final controller = _controller;
    if (controller == null || query.isEmpty) return const [];
    _searchedText = controller.text;
    final text = _searchedText.toLowerCase();
    final q = query.toLowerCase();
    final matches = <TextRange>[];
    var at = text.indexOf(q);
    while (at >= 0) {
      matches.add(TextRange(start: at, end: at + q.length));
      at = text.indexOf(q, at + q.length);
    }
    return matches;
  }

  void _setMatches(List<TextRange> matches, [int index = 0]) {
    setState(() {
      _matches = matches;
      _matchIndex = index;
    });
    _controller?.setHighlights(matches, matches.isEmpty ? -1 : index);
  }

  void _stepMatch(int delta) {
    if (_matches.isEmpty) return;
    final index = (_matchIndex + delta) % _matches.length;
    _setMatches(_matches, index);
    _scrollToMatch();
  }

  /// Scrolls the current match to a third from the top.
  void _scrollToMatch() {
    final controller = _controller;
    if (controller == null || !_scroll.hasClients) return;
    final start = _matches[_matchIndex].start;
    final text = controller.text;
    var line = 0;
    for (var i = text.indexOf('\n'); i >= 0 && i < start;) {
      line++;
      i = text.indexOf('\n', i + 1);
    }
    final painter = TextPainter(
      text: const TextSpan(text: ' ', style: _textStyle),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final lineHeight = painter.preferredLineHeight;
    painter.dispose();

    final position = _scroll.position;
    final target = (_barsPadding(context).top +
            _fieldTopPadding +
            line * lineHeight -
            position.viewportDimension / 3)
        .clamp(0.0, position.maxScrollExtent);
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final editing = _mode == _Mode.edit;
    final controller = _controller;
    final barsVisible =
        _showBars || editing || _searching || controller == null;

    final PreferredSizeWidget appBar;
    if (_searching) {
      appBar = buildDocumentSearchAppBar(
        context: context,
        keyPrefix: 'code',
        controller: _searchText,
        focusNode: _searchFocus,
        onBack: _stopSearch,
        onClear: _clearSearch,
        onChanged: _onSearchTextChanged,
        onSubmitted: () => _stepMatch(1),
      );
    } else if (editing) {
      appBar = _buildEditAppBar(context);
    } else {
      appBar = buildPreviewAppBar(
        context: context,
        path: widget.filePath,
        state: widget.state,
        rootContext: widget.rootContext,
        backgroundColor: colorScheme.surfaceContainer,
      );
    }

    final Widget body;
    if (_hasError) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l10n.fileLoadError,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    } else if (controller == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap:
            editing || _searching
                ? null
                : () => setState(() => _showBars = !_showBars),
        child: _buildEditor(context, controller),
      );
    }

    return PopScope(
      canPop: !_searching && !editing,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_searching) {
          _stopSearch();
        } else if (editing) {
          _closeEdit();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
            if (editing) _save();
          },
          const SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _startSearch,
        },
        child: Scaffold(
          backgroundColor: colorScheme.surfaceContainerLowest,
          // Bars overlay the text.
          extendBodyBehindAppBar: true,
          extendBody: true,
          appBar: barsVisible ? appBar : null,
          bottomNavigationBar:
              barsVisible && controller != null
                  ? _buildBottomBar(context, controller)
                  : null,
          body: body,
        ),
      ),
    );
  }

  PreferredSizeWidget _buildEditAppBar(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return MechanixAppBar.small(
      automaticallyImplyLeading: false,
      backgroundColor: colorScheme.surfaceContainer,
      leading: MechanixIconButton.standard(
        key: const ValueKey('code_edit_close'),
        icon: ImageIcon(
          const AssetImage(FileIcons.close),
          color: colorScheme.onSurface,
        ),
        onPressed: _closeEdit,
      ),
      title: Text(
        p.basename(widget.filePath),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
        ),
      ),
      actions: [
        ValueListenableBuilder<bool>(
          valueListenable: _dirty,
          builder: (context, dirty, _) {
            final enabled = dirty && !_saving;
            return MechanixIconButton.standard(
              key: const ValueKey('code_save'),
              type: IconButtonType.rounded,
              icon: ImageIcon(
                const AssetImage(FileIcons.check),
                color:
                    enabled
                        ? colorScheme.onSurface
                        : colorScheme.onSurface.withValues(alpha: 0.38),
              ),
              onPressed: enabled ? _save : null,
            );
          },
        ),
      ],
    );
  }

  Widget _buildEditor(BuildContext context, CodeController controller) {
    final colorScheme = Theme.of(context).colorScheme;
    final editing = _mode == _Mode.edit;

    return CodeTheme(
      data: CodeThemeData(styles: _syntaxStyles(colorScheme)),
      // Mouse drag scrolling and scrollbars.
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          scrollbars: true,
          dragDevices: const {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.stylus,
          },
        ),
        // One scroll view for gutter and text.
        child: SingleChildScrollView(
          controller: _scroll,
          // Room for the bars.
          padding: _barsPadding(context),
          // View: no focus, so editor key actions can't change the text.
          child: ExcludeFocus(
            excluding: !editing,
            child: AppCodeField(
              controller: controller,
              contextMenuBuilder: MechanixTextFieldContextMenu.builder,
              focusNode: _codeFocus,
              // View: disabled so taps toggle the bars.
              enabled: editing,
              readOnly: !editing,
              textStyle: _textStyle,
              background: colorScheme.surfaceContainerLowest,
              cursorColor: colorScheme.primary,
              textSelectionTheme: TextSelectionThemeData(
                cursorColor: colorScheme.primary,
                selectionColor: colorScheme.primary.withValues(alpha: 0.3),
                selectionHandleColor: colorScheme.primary,
              ),
              gutterStyle: GutterStyle(
                width: _gutterWidth(context, controller),
                margin: 8,
                showErrors: false,
                textStyle: _textStyle.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context, CodeController controller) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final editing = _mode == _Mode.edit;

    if (_searching) {
      final count = _matches.length;
      final String label;
      if (count > 0) {
        label = l10n.matchOfTotal(_matchIndex + 1, count);
      } else if (_searchText.text.isNotEmpty) {
        label = l10n.noMatches;
      } else {
        label = '';
      }
      return DocumentBottomBar(
        keyPrefix: 'code',
        searching: true,
        label: label,
        onSearch: _startSearch,
        onPrevious: count > 0 ? () => _stepMatch(-1) : null,
        onNext: count > 0 ? () => _stepMatch(1) : null,
      );
    }

    if (editing) {
      return ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final (line, column) = _caretLineColumn(controller);
          return DocumentBottomBar(
            keyPrefix: 'code',
            searching: false,
            label: l10n.lineColumn(line, column),
            onSearch: _startSearch,
            onPrevious: null,
            onNext: null,
            showArrows: false,
          );
        },
      );
    }

    return DocumentBottomBar(
      keyPrefix: 'code',
      searching: false,
      label: '',
      onSearch: _startSearch,
      onPrevious: null,
      onNext: null,
      showArrows: false,
      actions: [
        MechanixIconButton.standard(
          key: const ValueKey('code_edit'),
          type: IconButtonType.rounded,
          icon: ImageIcon(
            const AssetImage(FileIcons.edit),
            color:
                _canEdit
                    ? colorScheme.onSurface
                    : colorScheme.onSurface.withValues(alpha: 0.38),
          ),
          onPressed: _startEdit,
        ),
      ],
    );
  }

  /// 1-based caret line and column.
  static (int, int) _caretLineColumn(CodeController controller) {
    final offset = controller.selection.baseOffset;
    if (offset < 0) return (1, 1); // no caret yet
    final code = controller.code;
    // Map from visible (folded) text to full text.
    final full = code.hiddenRanges.recoverPosition(
      offset,
      placeHiddenRanges: TextAffinity.downstream,
    );
    final line = code.lines.characterIndexToLineIndex(full);
    return (line + 1, full - code.lines[line].textRange.start + 1);
  }

  /// Atom One Dark tokens, app text color, no background.
  static Map<String, TextStyle> _syntaxStyles(ColorScheme colorScheme) => {
    ...atomOneDarkTheme,
    'root': TextStyle(color: colorScheme.onSurface),
  };

  static EdgeInsets _barsPadding(BuildContext context) => EdgeInsets.only(
    top: MediaQuery.paddingOf(context).top + kToolbarHeight,
    bottom: MediaQuery.paddingOf(context).bottom + kToolbarHeight,
  );

  /// Fits the largest line number plus the package's error, folding
  /// and margin columns.
  static double _gutterWidth(BuildContext context, CodeController controller) {
    final digits = controller.code.lines.length.toString().length;
    final painter = TextPainter(
      text: TextSpan(text: '0' * (digits < 2 ? 2 : digits), style: _textStyle),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final numbers = painter.width;
    painter.dispose();
    return numbers + 16 + 16 + 8 + 4;
  }
}

/// [CodeController] that paints search matches.
class _HighlightingCodeController extends CodeController {
  _HighlightingCodeController({super.text, super.language});

  List<TextRange> _matches = const [];
  int _current = -1;

  void setHighlights(List<TextRange> matches, int current) {
    _matches = matches;
    _current = current;
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    bool? withComposing,
  }) {
    final span = super.buildTextSpan(
      context: context,
      style: style,
      withComposing: withComposing,
    );
    if (_matches.isEmpty) return span;

    final primary = Theme.of(context).colorScheme.primary;
    final matchColor = primary.withValues(alpha: 0.25);
    final currentColor = primary.withValues(alpha: 0.55);

    // Flatten spans, then split at match edges.
    final pieces = <(String, TextStyle?)>[];
    void flatten(InlineSpan s, TextStyle? inherited) {
      if (s is! TextSpan) return;
      final merged = inherited?.merge(s.style) ?? s.style;
      if (s.text != null) pieces.add((s.text!, merged));
      for (final child in s.children ?? const <InlineSpan>[]) {
        flatten(child, merged);
      }
    }

    flatten(span, null);

    final children = <TextSpan>[];
    var pos = 0;
    var m = 0;
    for (final (text, pieceStyle) in pieces) {
      final end = pos + text.length;
      var cut = pos;
      while (cut < end) {
        while (m < _matches.length && _matches[m].end <= cut) {
          m++;
        }
        final match = m < _matches.length ? _matches[m] : null;
        int next;
        Color? background;
        if (match == null || match.start >= end) {
          next = end;
        } else if (match.start > cut) {
          next = match.start;
        } else {
          next = match.end < end ? match.end : end;
          background = m == _current ? currentColor : matchColor;
        }
        children.add(
          TextSpan(
            text: text.substring(cut - pos, next - pos),
            style:
                background == null
                    ? pieceStyle
                    : (pieceStyle ?? const TextStyle()).copyWith(
                      backgroundColor: background,
                    ),
          ),
        );
        cut = next;
      }
      pos = end;
    }
    return TextSpan(style: span.style, children: children);
  }
}
