import 'dart:async';
import 'dart:convert';
import 'dart:io' show FileSystemException;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/data/code_languages.dart';
import 'package:mechanix_files/features/previews/presentation/document_viewer_bars.dart';
import 'package:mechanix_files/features/previews/presentation/image.dart'
    show showDiscardChangesSheet;
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:mechanix_files/features/search/presentation/search_widgets.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/re_highlight.dart'
    show Highlight, Mode, TextSpanRenderer;
import 'package:re_highlight/styles/atom-one-dark.dart';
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
  static const _fontFamily = 'monospace';
  static const _fontSize = 13.0;
  static const _fontHeight = 1.4;

  /// Above this, highlight only visible lines (full highlighting is slow).
  static const _fullHighlightMaxChars = 128 * 1024;

  CodeLineEditingController? _controller;
  CodeFindController? _find;
  CodeHighlightTheme? _codeTheme;
  _LineHighlighter? _lineHighlighter;
  final _scroll = CodeScrollController();
  final _codeFocus = FocusNode();
  late final _menu = _CodeContextMenu(isEditable: () => _mode == _Mode.edit);

  bool _hasError = false;

  /// False for non-UTF-8 files: saving would change them.
  bool _canEdit = false;

  CodeLines? _savedLines;
  CodeLines? _checkedLines;
  final _dirty = ValueNotifier<bool>(false);
  _Mode _mode = _Mode.view;
  bool _saving = false;

  /// Bars toggled by tap in view mode.
  bool _showBars = true;

  bool _searching = false;
  final _searchText = PlainTextEditingController();
  final _searchFocus = FocusNode();
  Timer? _searchDebounce;

  // Tap and long-press tracking.
  Offset? _downPosition;
  int _downButtons = 0;
  bool _pointerMoved = false;
  bool _longPressed = false;
  bool _ignoreUp = false;
  Timer? _longPressTimer;
  Timer? _tapTimer;

  @override
  void initState() {
    super.initState();
    _scroll.verticalScroller.addListener(_onVerticalScroll);
    _load();
  }

  double _lastScrollPixels = 0;
  bool _resetting = false;

  /// re_editor lays out every skipped line on a big upward jump; a reset
  /// makes it start at the new position.
  void _onVerticalScroll() {
    final scroller = _scroll.verticalScroller;
    if (!scroller.hasClients || _resetting) return;
    final position = scroller.position;
    final jumpUp = _lastScrollPixels - position.pixels;
    _lastScrollPixels = position.pixels;
    if (jumpUp > position.viewportDimension) {
      _resetting = true;
      _controller?.forceRepaint();
      _resetting = false;
    }
  }

  Future<void> _load() async {
    try {
      final bytes =
          await AppFileSystem.instance.file(widget.filePath).readAsBytes();
      // Decode off the UI thread.
      final decoded = await compute(_decode, bytes);
      if (!mounted) return;

      final mode = codeLanguageFor(widget.filePath);
      final fullHighlight =
          mode != null && decoded.chars <= _fullHighlightMaxChars;
      if (mode != null && !fullHighlight) {
        _lineHighlighter = _LineHighlighter(mode, atomOneDarkTheme);
      }
      final controller = CodeLineEditingController(
        codeLines: decoded.lines,
        options: CodeLineOptions(
          lineBreak: decoded.crlf ? TextLineBreak.crlf : TextLineBreak.lf,
        ),
        spanBuilder: _lineHighlighter?.build,
      )..addListener(_onControllerChanged);
      _lineHighlighter?.onHighlighted = controller.forceRepaint;
      setState(() {
        _controller = controller;
        _find = CodeFindController(controller);
        _codeTheme =
            fullHighlight
                ? CodeHighlightTheme(
                  languages: {'code': CodeHighlightThemeMode(mode: mode)},
                  theme: atomOneDarkTheme,
                )
                : null;
        _savedLines = controller.codeLines;
        _checkedLines = controller.codeLines;
        _canEdit = decoded.canEdit;
      });
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _longPressTimer?.cancel();
    _tapTimer?.cancel();
    _menu.dismiss();
    _lineHighlighter?.dispose();
    _scroll.verticalScroller.removeListener(_onVerticalScroll);
    _find?.dispose();
    _controller?.dispose();
    _scroll.verticalScroller.dispose();
    _scroll.horizontalScroller.dispose();
    _codeFocus.dispose();
    _dirty.dispose();
    _searchText.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Skips cursor-only changes.
  void _onControllerChanged() {
    final lines = _controller?.codeLines;
    if (lines == null || identical(lines, _checkedLines)) return;
    _checkedLines = lines;
    _dirty.value = !lines.equals(_savedLines);
  }

  // Edit mode

  void _startEdit() {
    if (!_canEdit) {
      showAppSnackbar(context, AppLocalizations.of(context)!.cantEditFile);
      return;
    }
    _stopSearch();
    _menu.dismiss();
    // Refocus so the keyboard input opens.
    _codeFocus.unfocus();
    setState(() => _mode = _Mode.edit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  /// Back to view; confirms discarding unsaved changes.
  Future<void> _closeEdit() async {
    final controller = _controller;
    if (_dirty.value && controller != null) {
      final discard = await showDiscardChangesSheet(context);
      if (discard != true || !mounted) return;
      controller.value = CodeLineEditingValue(codeLines: _savedLines!);
      controller.clearHistory();
      _dirty.value = false;
    }
    _menu.dismiss();
    _codeFocus.unfocus();
    _stopSearch();
    setState(() => _mode = _Mode.view);
  }

  Future<void> _save() async {
    final controller = _controller;
    if (controller == null || _saving || !_dirty.value) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _saving = true);
    final lines = controller.codeLines;
    try {
      // Uses the file's line break (LF or CRLF).
      await _writeSafely(widget.filePath, controller.text);
      _savedLines = lines;
      // Still dirty if typed during the save.
      _dirty.value = !controller.codeLines.equals(lines);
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

  // Search (re_editor's find controller).

  void _startSearch() {
    final find = _find;
    if (find == null) return;
    _menu.dismiss();
    if (!_searching) {
      find.findInputController.clear();
      find.value = const CodeFindValue.empty();
      setState(() => _searching = true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _stopSearch() {
    _searchDebounce?.cancel();
    _searchText.clear();
    _find?.close();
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
    _find?.findInputController.clear();
    _searchFocus.requestFocus();
  }

  void _onSearchTextChanged(String text) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 150), () {
      if (mounted) _find?.findInputController.text = text;
    });
  }

  // Tap toggles the bars; touch long-press opens the menu.

  void _onPointerDown(PointerDownEvent event) {
    _downPosition = event.position;
    _downButtons = event.buttons;
    _pointerMoved = false;
    _longPressed = false;
    // Double tap selects a word: don't toggle.
    _ignoreUp = _tapTimer?.isActive ?? false;
    _tapTimer?.cancel();
    _longPressTimer?.cancel();
    if (event.kind == PointerDeviceKind.touch ||
        event.kind == PointerDeviceKind.stylus) {
      _longPressTimer = Timer(kLongPressTimeout, () {
        _longPressed = true;
        _onLongPress(event.position);
      });
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    final down = _downPosition;
    if (down != null && (event.position - down).distance > kTouchSlop) {
      _pointerMoved = true;
      _longPressTimer?.cancel();
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _longPressTimer?.cancel();
    if (_pointerMoved || _longPressed || _ignoreUp) return;
    if (_mode == _Mode.edit || _searching) return;
    if (event.kind == PointerDeviceKind.mouse &&
        _downButtons != kPrimaryMouseButton) {
      return;
    }
    _tapTimer = Timer(kDoubleTapTimeout, () {
      if (mounted) setState(() => _showBars = !_showBars);
    });
  }

  void _onLongPress(Offset position) {
    final controller = _controller;
    if (controller == null || !mounted) return;
    _selectWordAtCaret(controller);
    _menu.showAt(context, controller, position);
  }

  static final _wordChar = RegExp(r'\w');

  /// Selects the word around the caret (placed by the press).
  static void _selectWordAtCaret(CodeLineEditingController controller) {
    final selection = controller.selection;
    if (!selection.isCollapsed) return;
    final index = selection.extentIndex;
    if (index < 0 || index >= controller.codeLines.length) return;
    final text = controller.codeLines[index].text;
    var start = selection.extentOffset.clamp(0, text.length);
    var end = start;
    while (start > 0 && _wordChar.hasMatch(text[start - 1])) {
      start--;
    }
    while (end < text.length && _wordChar.hasMatch(text[end])) {
      end++;
    }
    if (start == end) return;
    controller.selection = CodeLineSelection(
      baseIndex: index,
      baseOffset: start,
      extentIndex: index,
      extentOffset: end,
    );
  }

  /// Types printable keys: the eLinux embedder doesn't send the text input
  /// deltas re_editor needs.
  KeyEventResult _onEditorKey(FocusNode node, KeyEvent event) {
    final controller = _controller;
    if (controller == null || _mode != _Mode.edit) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final character = event.character;
    if (character == null || character.isEmpty) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final code = character.codeUnitAt(0);
    if (code < 0x20 || code == 0x7f) return KeyEventResult.ignored;
    controller.replaceSelection(character);
    controller.makeCursorVisible();
    return KeyEventResult.handled;
  }

  // Drag scrolls (mouse drag selects in edit mode).

  final _editorKey = GlobalKey();

  bool _canDragScroll(PointerEvent event) {
    if (event.kind == PointerDeviceKind.mouse && _mode == _Mode.edit) {
      return false;
    }
    return _outsideScrollbars(event.position);
  }

  /// False on the scrollbars.
  bool _outsideScrollbars(Offset globalPosition) {
    final box = _editorKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return true;
    final local = box.globalToLocal(globalPosition);
    return local.dx < box.size.width - 16 && local.dy < box.size.height - 16;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _scrollBy(_scroll.verticalScroller, details.delta.dy);
    _scrollBy(_scroll.horizontalScroller, details.delta.dx);
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond;
    _fling(_scroll.verticalScroller, velocity.dy);
    _fling(_scroll.horizontalScroller, velocity.dx);
  }

  static void _scrollBy(ScrollController scroller, double delta) {
    if (!scroller.hasClients || delta == 0) return;
    final position = scroller.position;
    position.jumpTo(
      (position.pixels - delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  static void _fling(ScrollController scroller, double velocity) {
    if (!scroller.hasClients) return;
    final position = scroller.position;
    if (position is ScrollPositionWithSingleContext) {
      position.goBallistic(-velocity);
    }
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
        onSubmitted: () => _find?.nextMatch(),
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
      // Editor ends above the bottom bar so its scrollbar stays reachable.
      body = Padding(
        padding: EdgeInsets.only(
          bottom:
              barsVisible
                  ? MediaQuery.paddingOf(context).bottom + kToolbarHeight
                  : 0,
        ),
        // Drop the bottom bar inset extendBody adds (scrollbars use it).
        child: Builder(
          builder:
              (bodyContext) => MediaQuery.removePadding(
                context: bodyContext,
                removeBottom: true,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: (_) => _longPressTimer?.cancel(),
                  child: RawGestureDetector(
                    key: _editorKey,
                    behavior: HitTestBehavior.translucent,
                    gestures: {
                      _DragScrollRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            _DragScrollRecognizer
                          >(() => _DragScrollRecognizer(_canDragScroll), (
                            recognizer,
                          ) {
                            recognizer
                              ..onUpdate = _onDragUpdate
                              ..onEnd = _onDragEnd;
                          }),
                    },
                    child: Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onKeyEvent: _onEditorKey,
                      child: _buildEditor(
                        context,
                        controller,
                        barsVisible,
                        appBar.preferredSize.height,
                      ),
                    ),
                  ),
                ),
              ),
        ),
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

  Widget _buildEditor(
    BuildContext context,
    CodeLineEditingController controller,
    bool barsVisible,
    double appBarHeight,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final mediaPadding = MediaQuery.paddingOf(context);
    final numberStyle = TextStyle(
      fontFamily: _fontFamily,
      fontSize: _fontSize,
      height: _fontHeight,
      color: colorScheme.onSurfaceVariant,
    );

    return CodeEditor(
      controller: controller,
      scrollController: _scroll,
      findController: _find,
      toolbarController: _menu,
      focusNode: _codeFocus,
      readOnly: _mode != _Mode.edit,
      showCursorWhenReadOnly: false,
      autofocus: false,
      wordWrap: false,
      // No folding: arrows too small for touch.
      chunkAnalyzer: const NonCodeChunkAnalyzer(),
      // Room for the app bar while shown.
      padding: EdgeInsets.fromLTRB(
        8,
        mediaPadding.top + (barsVisible ? appBarHeight : 0) + 8,
        16,
        barsVisible ? 8 : mediaPadding.bottom + 8,
      ),
      style: CodeEditorStyle(
        fontFamily: _fontFamily,
        fontSize: _fontSize,
        fontHeight: _fontHeight,
        textColor: colorScheme.onSurface,
        backgroundColor: colorScheme.surfaceContainerLowest,
        cursorColor: colorScheme.primary,
        selectionColor: colorScheme.primary.withValues(alpha: 0.45),
        highlightColor: colorScheme.primary.withValues(alpha: 0.25),
        codeTheme: _codeTheme,
      ),
      indicatorBuilder: (
        context,
        editingController,
        chunkController,
        notifier,
      ) {
        return Padding(
          padding: const EdgeInsets.only(left: 8),
          child: DefaultCodeLineNumber(
            controller: editingController,
            notifier: notifier,
            textStyle: numberStyle,
            focusedTextStyle: numberStyle.copyWith(
              color: colorScheme.onSurface,
            ),
          ),
        );
      },
      // Else the editor swallows Ctrl+F and Ctrl+S.
      shortcutOverrideActions: {
        CodeShortcutFindIntent: CallbackAction<CodeShortcutFindIntent>(
          onInvoke: (_) {
            _startSearch();
            return null;
          },
        ),
        CodeShortcutSaveIntent: CallbackAction<CodeShortcutSaveIntent>(
          onInvoke: (_) {
            if (_mode == _Mode.edit) _save();
            return null;
          },
        ),
      },
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    CodeLineEditingController controller,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final find = _find;

    if (_searching && find != null) {
      return ValueListenableBuilder<CodeFindValue?>(
        valueListenable: find,
        builder: (context, value, _) {
          final result = value?.result;
          final count = result?.matches.length ?? 0;
          final String label;
          if (result != null && count > 0) {
            label = l10n.matchOfTotal(result.index + 1, count);
          } else if (value != null &&
              value.option.pattern.isNotEmpty &&
              !value.searching) {
            label = l10n.noMatches;
          } else {
            label = '';
          }
          return DocumentBottomBar(
            keyPrefix: 'code',
            searching: true,
            label: label,
            onSearch: _startSearch,
            onPrevious: count > 0 ? find.previousMatch : null,
            onNext: count > 0 ? find.nextMatch : null,
          );
        },
      );
    }

    if (_mode == _Mode.edit) {
      // Only the label follows the caret.
      return ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final selection = controller.selection;
          return DocumentBottomBar(
            keyPrefix: 'code',
            searching: false,
            label: l10n.lineColumn(
              selection.extentIndex + 1,
              selection.extentOffset + 1,
            ),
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
}

/// Wins the press at once, so the editor's drag-to-select never starts.
class _DragScrollRecognizer extends PanGestureRecognizer {
  _DragScrollRecognizer(this.accepts);

  final bool Function(PointerEvent event) accepts;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      super.isPointerAllowed(event) && accepts(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

typedef _Decoded = ({CodeLines lines, int chars, bool crlf, bool canEdit});

/// Runs in a background isolate.
_Decoded _decode(Uint8List bytes) {
  var canEdit = true;
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = utf8.decode(bytes, allowMalformed: true);
    canEdit = false;
  }
  return (
    lines: text.codeLines,
    chars: text.length,
    crlf: text.contains('\r\n'),
    canEdit: canEdit,
  );
}

/// Highlights visible lines one by one (multi-line constructs may be
/// colored wrongly). Lines over the frame budget are colored just after.
class _LineHighlighter {
  _LineHighlighter(Mode mode, this._theme)
    : _highlight = Highlight()..registerLanguage('code', mode);

  static const _maxLineLength = 2000;
  static const _maxCached = 3000;
  static const _maxPending = 200;
  static const _frameBudgetUs = 4000;
  static const _sliceBudgetUs = 6000;

  final Highlight _highlight;
  final Map<String, TextStyle> _theme;

  /// Repaints after deferred lines are done.
  VoidCallback? onHighlighted;

  /// By line text, oldest first.
  final _cache = <String, TextSpan?>{};

  /// Newest last.
  final _pending = <String>{};

  int _frameSpentUs = 0;
  bool _inFrame = false;
  bool _processing = false;
  bool _disposed = false;

  void dispose() => _disposed = true;

  TextSpan build({
    required BuildContext context,
    required int index,
    required CodeLine codeLine,
    required TextSpan textSpan,
    required TextStyle style,
  }) {
    final text = codeLine.text;
    if (text.trim().isEmpty || text.length > _maxLineLength) return textSpan;

    if (_cache.containsKey(text)) {
      final span = _cache.remove(text);
      _cache[text] = span;
      return _wrap(span, textSpan, style);
    }
    if (_hasFrameBudget()) {
      final watch = Stopwatch()..start();
      final span = _highlightLine(text);
      _frameSpentUs += watch.elapsedMicroseconds;
      _store(text, span);
      return _wrap(span, textSpan, style);
    }
    _pending
      ..remove(text)
      ..add(text);
    if (!_processing) {
      _processing = true;
      Timer.run(_processPending);
    }
    return textSpan;
  }

  bool _hasFrameBudget() {
    if (!_inFrame) {
      _inFrame = true;
      _frameSpentUs = 0;
      SchedulerBinding.instance.addPostFrameCallback((_) => _inFrame = false);
    }
    return _frameSpentUs < _frameBudgetUs;
  }

  /// Short slices, newest first.
  void _processPending() {
    if (_disposed) return;
    if (_pending.length > _maxPending) {
      _pending.removeAll(_pending.take(_pending.length - _maxPending).toList());
    }
    final watch = Stopwatch()..start();
    var done = 0;
    while (_pending.isNotEmpty && watch.elapsedMicroseconds < _sliceBudgetUs) {
      final text = _pending.last;
      _pending.remove(text);
      if (!_cache.containsKey(text)) _store(text, _highlightLine(text));
      done++;
    }
    if (done > 0) onHighlighted?.call();
    if (_pending.isEmpty) {
      _processing = false;
    } else {
      // Let a frame through between slices.
      Timer(const Duration(milliseconds: 16), _processPending);
    }
  }

  void _store(String text, TextSpan? span) {
    if (_cache.length >= _maxCached) _cache.remove(_cache.keys.first);
    _cache[text] = span;
  }

  static TextSpan _wrap(TextSpan? span, TextSpan plain, TextStyle style) =>
      span == null ? plain : TextSpan(style: style, children: [span]);

  TextSpan? _highlightLine(String text) {
    try {
      final renderer = TextSpanRenderer(null, _theme);
      _highlight.highlight(code: text, language: 'code').render(renderer);
      return renderer.span;
    } catch (_) {
      return null;
    }
  }
}

/// Mechanix-style cut/copy/paste/select all menu.
class _CodeContextMenu implements SelectionToolbarController {
  _CodeContextMenu({required this.isEditable});

  final bool Function() isEditable;
  OverlayEntry? _entry;

  @override
  void show({
    required BuildContext context,
    required CodeLineEditingController controller,
    required TextSelectionToolbarAnchors anchors,
    Rect? renderRect,
    required LayerLink layerLink,
    required ValueNotifier<bool> visibility,
  }) => showAt(context, controller, anchors.primaryAnchor);

  @override
  void hide(BuildContext context) => dismiss();

  void dismiss() {
    _entry?.remove();
    _entry = null;
  }

  void showAt(
    BuildContext context,
    CodeLineEditingController controller,
    Offset position,
  ) {
    dismiss();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final items = _items(context, controller, position);
    if (items.isEmpty) return;

    final entry = OverlayEntry(
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        return Stack(
          children: [
            // Press outside closes it.
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) => dismiss(),
              ),
            ),
            // Else a press unfocuses the editor and closes the menu.
            CodeEditorTapRegion(
              child: TextSelectionToolbar(
                anchorAbove: position,
                anchorBelow: position,
                toolbarBuilder:
                    (context, child) => Material(
                      borderRadius: BorderRadius.zero,
                      clipBehavior: Clip.antiAlias,
                      elevation: 1,
                      color: colorScheme.surfaceContainerHigh,
                      child: child,
                    ),
                children: [
                  for (final item in items)
                    TextSelectionToolbarTextButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      onPressed: () {
                        dismiss();
                        item.onPressed?.call();
                      },
                      child: Text(
                        AdaptiveTextSelectionToolbar.getButtonLabel(
                          context,
                          item,
                        ),
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(entry);
    _entry = entry;
  }

  List<ContextMenuButtonItem> _items(
    BuildContext context,
    CodeLineEditingController controller,
    Offset position,
  ) {
    final editable = isEditable();
    final hasSelection = !controller.selection.isCollapsed;
    return [
      if (hasSelection && editable)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.cut,
          onPressed: controller.cut,
        ),
      if (hasSelection)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.copy,
          onPressed: controller.copy,
        ),
      if (editable)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.paste,
          onPressed: controller.paste,
        ),
      if (!controller.isEmpty && !controller.isAllSelected)
        ContextMenuButtonItem(
          type: ContextMenuButtonType.selectAll,
          // Reopen with Copy.
          onPressed: () {
            controller.selectAll();
            if (context.mounted) showAt(context, controller, position);
          },
        ),
    ];
  }
}
