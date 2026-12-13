import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_explorer/presentation/name_sheet.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:mechanix_files/features/search/presentation/search_widgets.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:widgets/widgets.dart';

/// PDF viewer. Tapping the page shows or hides the bars: the top bar (back,
/// name, Copy, Info) and a bottom bar with search, "Page N of M" and
/// previous/next page. Search highlights matches and steps through them.
class PdfPreview extends StatefulWidget {
  final String filePath;
  final FileExplorerPageState? state;
  final BuildContext rootContext;

  const PdfPreview({
    super.key,
    required this.filePath,
    required this.rootContext,
    this.state,
  });

  @override
  State<PdfPreview> createState() => _PdfPreviewState();
}

class _PdfPreviewState extends State<PdfPreview> {
  final PdfViewerController _controller = PdfViewerController();

  /// Created once the document is open: [PdfTextSearcher] needs a ready
  /// controller.
  PdfTextSearcher? _textSearcher;
  PdfTextSearcher get _searcher => _textSearcher!;

  /// Fixed list, so the viewer's params stay equal between builds.
  late final List<PdfViewerPagePaintCallback> _paintCallbacks = [_paintMatches];

  final _searchText = PlainTextEditingController();
  final _searchFocus = FocusNode();

  /// The document is open; until then the bars stay visible (also when it
  /// fails to open, so Back is reachable).
  bool _ready = false;
  bool _showBars = false;
  bool _searching = false;
  int _pageNumber = 1;
  int _pageCount = 0;

  @override
  void initState() {
    super.initState();

    Pdfrx.pdfiumModulePath = AppPaths.pdfiumModulePath;
  }

  @override
  void dispose() {
    _textSearcher?.removeListener(_onSearchChanged);
    _textSearcher?.dispose();
    _searchText.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    _textSearcher ??= PdfTextSearcher(_controller)
      ..addListener(_onSearchChanged);
    setState(() {
      _ready = true;
      _pageCount = document.pages.length;
      _pageNumber = controller.pageNumber ?? 1;
    });
  }

  void _paintMatches(Canvas canvas, Rect pageRect, PdfPage page) =>
      _textSearcher?.pageTextMatchPaintCallback(canvas, pageRect, page);

  void _onPageChanged(int? pageNumber) {
    if (pageNumber != null && pageNumber != _pageNumber) {
      setState(() => _pageNumber = pageNumber);
    }
  }

  /// A tap on the page shows or hides the bars; links still work.
  bool _onGeneralTap(
    BuildContext context,
    PdfViewerController controller,
    PdfViewerGeneralTapHandlerDetails details,
  ) {
    if (details.type == PdfViewerGeneralTapType.tap) {
      // Also while searching; hiding the bars closes the keyboard.
      if (_showBars) _searchFocus.unfocus();
      setState(() => _showBars = !_showBars);
    }
    return false;
  }

  void _goToPage(int pageNumber) {
    if (pageNumber < 1 || pageNumber > _pageCount) return;
    _controller.goToPage(pageNumber: pageNumber);
  }

  void _startSearch() {
    setState(() {
      _searching = true;
      _showBars = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _stopSearch() {
    _searchText.clear();
    _textSearcher?.resetTextSearch();
    setState(() => _searching = false);
  }

  void _onSearchTextChanged(String text) {
    if (text.trim().isEmpty) {
      _searcher.resetTextSearch();
    } else {
      _searcher.startTextSearch(text.trim());
    }
    setState(() {});
  }

  /// Moves to another match, then updates "N of M" (moving doesn't notify).
  Future<void> _step(Future<int> Function() move) async {
    await move();
    if (mounted) setState(() {});
  }

  /// X: clears the search, or closes it when there is nothing to clear.
  void _clearSearch() {
    if (_searchText.text.isEmpty) {
      _stopSearch();
      return;
    }
    _searchText.clear();
    _searcher.resetTextSearch();
    _searchFocus.requestFocus();
    setState(() {});
  }

  /// Asks for the password in the name sheet style (file name, back, ✓).
  /// A wrong password keeps the sheet open with "Incorrect password. Try
  /// again."; null when closed with back.
  Future<String?> showPasswordSheet() {
    final l10n = AppLocalizations.of(context)!;
    return showNameSheet(
      context,
      title: p.basename(widget.filePath),
      initialName: '',
      showBack: true,
      obscureText: true,
      trimInput: false,
      hintText: l10n.enterPassword,
      fieldKey: const ValueKey('pdf_password_field'),
      onSave:
          (password) async =>
              await _isPasswordCorrect(password)
                  ? null
                  : l10n.incorrectPassword,
    );
  }

  /// Opens the file once with [password] to check it.
  Future<bool> _isPasswordCorrect(String password) async {
    var tried = false;
    try {
      final document = await PdfDocument.openFile(
        widget.filePath,
        firstAttemptByEmptyPassword: false,
        passwordProvider: () {
          if (tried) return null;
          tried = true;
          return password;
        },
      );
      await document.dispose();
      return true;
    } on PdfPasswordException {
      return false;
    } catch (_) {
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final barsVisible = _showBars || !_ready;

    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _stopSearch();
      },
      child: Scaffold(
        backgroundColor: colorScheme.surfaceContainerLowest,
        extendBodyBehindAppBar: true,
        extendBody: true,
        appBar:
            !barsVisible
                ? null
                : _searching
                ? _buildSearchAppBar(context)
                : buildPreviewAppBar(
                  context: context,
                  path: widget.filePath,
                  state: widget.state,
                  rootContext: widget.rootContext,
                  backgroundColor: colorScheme.surfaceContainer,
                ),
        bottomNavigationBar:
            barsVisible && _ready ? _buildBottomBar(context) : null,
        body: PdfViewer.file(
          widget.filePath,
          controller: _controller,

          passwordProvider: () async {
            final result = await showPasswordSheet();

            if (result == null) {
              if (mounted) Navigator.pop(context);
              return null;
            }

            return result;
          },

          firstAttemptByEmptyPassword: true,
          params: PdfViewerParams(
            backgroundColor: colorScheme.surfaceContainerLowest,
            matchTextColor: colorScheme.primary.withValues(alpha: 0.25),
            activeMatchTextColor: colorScheme.primary.withValues(alpha: 0.5),
            pagePaintCallbacks: _paintCallbacks,
            onViewerReady: _onViewerReady,
            onPageChanged: _onPageChanged,
            onGeneralTap: _onGeneralTap,
            errorBannerBuilder: (context, error, stack, document) {
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
  }

  /// Back (closes search), the search field and X.
  PreferredSizeWidget _buildSearchAppBar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return MechanixAppBar.small(
      automaticallyImplyLeading: false,
      backgroundColor: colorScheme.surfaceContainer,
      leading: MechanixIconButton.standard(
        key: const ValueKey('pdf_search_back'),
        icon: ImageIcon(
          const AssetImage(FileIcons.back),
          color: colorScheme.onSurface,
        ),
        onPressed: _stopSearch,
      ),
      title: TextField(
        key: const ValueKey('pdf_search_field'),
        controller: _searchText,
        focusNode: _searchFocus,
        textInputAction: TextInputAction.search,
        cursorColor: colorScheme.primary,
        style: theme.textTheme.titleMedium?.copyWith(
          color: colorScheme.onSurface,
        ),
        contextMenuBuilder: MechanixTextFieldContextMenu.builder,
        decoration: searchFieldDecoration(
          context,
          hintText: l10n.searchInDocument,
        ),
        onChanged: _onSearchTextChanged,
        // Enter steps to the next match.
        onSubmitted: (_) {
          _step(_searcher.goToNextMatch);
          _searchFocus.requestFocus();
        },
      ),
      actions: [
        MechanixIconButton.standard(
          key: const ValueKey('pdf_search_clear'),
          type: IconButtonType.rounded,
          icon: ImageIcon(
            const AssetImage(FileIcons.close),
            color: colorScheme.onSurface,
          ),
          onPressed: _clearSearch,
        ),
      ],
    );
  }

  /// Viewing: search, "Page N of M", previous/next page.
  /// Searching: "N of M" (or "No matches"), previous/next match.
  Widget _buildBottomBar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final labelStyle = theme.textTheme.bodyLarge?.copyWith(
      color: colorScheme.onSecondaryContainer,
    );

    final String label;
    final VoidCallback? onPrevious;
    final VoidCallback? onNext;

    if (_searching) {
      final count = _searcher.matches.length;
      final index = _searcher.currentIndex;
      final query = _searchText.text.trim();
      if (count > 0) {
        label = l10n.matchOfTotal((index ?? 0) + 1, count);
      } else if (query.isNotEmpty && !_searcher.isSearching) {
        label = l10n.noMatches;
      } else {
        label = '';
      }
      onPrevious =
          count > 0 && (index ?? 0) > 0
              ? () => _step(_searcher.goToPrevMatch)
              : null;
      onNext =
          count > 0 && (index ?? 0) < count - 1
              ? () => _step(_searcher.goToNextMatch)
              : null;
    } else {
      label = l10n.pageOfTotal(_pageNumber, _pageCount);
      onPrevious = _pageNumber > 1 ? () => _goToPage(_pageNumber - 1) : null;
      onNext =
          _pageNumber < _pageCount ? () => _goToPage(_pageNumber + 1) : null;
    }

    Widget arrow({required bool up, required VoidCallback? onPressed}) {
      final color =
          onPressed == null
              ? colorScheme.onSurface.withValues(alpha: 0.38)
              : colorScheme.onSurface;
      return MechanixIconButton.standard(
        key: ValueKey(up ? 'pdf_previous' : 'pdf_next'),
        type: IconButtonType.rounded,
        icon: RotatedBox(
          quarterTurns: up ? 2 : 0,
          child: ImageIcon(const AssetImage(FileIcons.arrowDown), color: color),
        ),
        onPressed: onPressed,
      );
    }

    return Container(
      color: colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: kToolbarHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                if (!_searching)
                  MechanixIconButton.standard(
                    key: const ValueKey('pdf_search'),
                    type: IconButtonType.rounded,
                    icon: ImageIcon(
                      const AssetImage(FileIcons.search),
                      color: colorScheme.onSurface,
                    ),
                    onPressed: _startSearch,
                  )
                else
                  const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    key: const ValueKey('pdf_bottom_label'),
                    textAlign: _searching ? TextAlign.start : TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  ),
                ),
                arrow(up: true, onPressed: onPrevious),
                arrow(up: false, onPressed: onNext),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
