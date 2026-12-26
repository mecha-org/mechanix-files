import 'dart:async';
import 'dart:ui';

import 'package:docx_file_viewer/docx_file_viewer.dart';
import 'package:flutter/material.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/presentation/document_viewer_bars.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:mechanix_files/features/search/presentation/search_widgets.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:mechanix_files/features/previews/presentation/preview_failure.dart';

/// DOCX viewer (docx_file_viewer). A tap shows the top bar and a bottom
/// bar with search.
class DocxPreview extends StatefulWidget {
  final String filePath;
  final FileExplorerPageState? state;
  final BuildContext rootContext;

  const DocxPreview({
    super.key,
    required this.filePath,
    required this.rootContext,
    this.state,
  });

  @override
  State<DocxPreview> createState() => _DocxPreviewState();
}

class _DocxPreviewState extends State<DocxPreview> {
  final _search = DocxSearchController();
  final _searchText = PlainTextEditingController();
  final _searchFocus = FocusNode();

  /// Search after typing pauses: each search rebuilds the document.
  Timer? _searchDebounce;

  bool _loaded = false;
  bool _hasError = false;
  bool _showBars = false;
  bool _searching = false;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    _searchText.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _toggleBars() {
    // Also closes the keyboard.
    if (_showBars) _searchFocus.unfocus();
    setState(() => _showBars = !_showBars);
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
    _searchDebounce?.cancel();
    _searchText.clear();
    _search.clear();
    setState(() => _searching = false);
  }

  /// X: clears the search, or closes it if empty.
  void _clearSearch() {
    if (_searchText.text.isEmpty) {
      _stopSearch();
      return;
    }
    _searchDebounce?.cancel();
    _searchText.clear();
    _search.clear();
    _searchFocus.requestFocus();
  }

  void _onSearchTextChanged(String text) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 150), () {
      if (mounted) _search.search(text.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // Keep the bars while loading or on error, for Back.
    final barsVisible = _showBars || !_loaded || _hasError;

    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _stopSearch();
      },
      child: Scaffold(
        backgroundColor: colorScheme.onPrimary,
        extendBodyBehindAppBar: true,
        extendBody: true,
        appBar:
            !barsVisible
                ? null
                : _searching
                ? buildDocumentSearchAppBar(
                  context: context,
                  keyPrefix: 'docx',
                  controller: _searchText,
                  focusNode: _searchFocus,
                  onBack: _stopSearch,
                  onClear: _clearSearch,
                  onChanged: _onSearchTextChanged,
                  onSubmitted: _search.nextMatch,
                )
                : buildPreviewAppBar(
                  context: context,
                  path: widget.filePath,
                  state: widget.state,
                  rootContext: widget.rootContext,
                  backgroundColor: colorScheme.surfaceContainer,
                ),
        bottomNavigationBar:
            barsVisible && _loaded && !_hasError
                ? ListenableBuilder(
                  listenable: _search,
                  builder: (context, _) => _buildBottomBar(context),
                )
                : null,
        body:
            _hasError
                ? ColoredBox(
                  color: colorScheme.surfaceContainerLowest,
                  child: Center(
                    child: Text(
                      AppLocalizations.of(context)!.cantOpenDocument,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
                : GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _loaded ? _toggleBars : null,
                  // Scrollbars, and mouse drag for the page and wide tables.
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
                    child: DocxView(
                      key: const ValueKey('docx_document'),
                      path: widget.filePath,
                      searchController: _search,
                      config: DocxViewConfig(
                        pageMode: DocxPageMode.continuous,
                        // Taps toggle the bars.
                        enableSelection: false,
                        // Zoom fights drag-scrolling.
                        enableZoom: false,
                        backgroundColor: colorScheme.onPrimary,
                        // Room for the bars.
                        padding: EdgeInsets.fromLTRB(
                          16,
                          MediaQuery.paddingOf(context).top + kToolbarHeight,
                          16,
                          kToolbarHeight + 16,
                        ),
                        searchHighlightColor: colorScheme.primary.withValues(
                          alpha: 0.25,
                        ),
                        currentSearchHighlightColor: colorScheme.primary
                            .withValues(alpha: 0.5),
                      ),
                      onLoaded: () {
                        if (mounted) setState(() => _loaded = true);
                      },
                      onError: (_) {
                        if (!mounted) return;
                        setState(() => _hasError = true);
                        reportDamaged(context);
                      },
                    ),
                  ),
                ),
      ),
    );
  }

  /// Search; while searching, "N of M" and previous/next match.
  Widget _buildBottomBar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final count = _search.matchCount;

    final String label;
    if (!_searching) {
      label = '';
    } else if (count > 0) {
      label = l10n.matchOfTotal(_search.currentMatchIndex + 1, count);
    } else if (_search.query.isNotEmpty) {
      label = l10n.noMatches;
    } else {
      label = '';
    }
    final canStep = _searching && count > 0;

    return DocumentBottomBar(
      keyPrefix: 'docx',
      searching: _searching,
      label: label,
      onSearch: _startSearch,
      onPrevious: canStep ? _search.previousMatch : null,
      onNext: canStep ? _search.nextMatch : null,
      showArrows: _searching,
    );
  }
}
