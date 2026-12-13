import 'dart:async';
import 'dart:ui';

import 'package:file/file.dart';
import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/features/files_explorer/controllers/file_manager_controller.dart';
import 'package:mechanix_files/features/files_explorer/presentation/commons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/files_explorer/presentation/list_view.dart';
import 'package:mechanix_files/features/files_explorer/presentation/single_select_action_menu.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/search/data/search_filter.dart';
import 'package:mechanix_files/features/search/data/search_history_repository.dart';
import 'package:mechanix_files/features/search/data/search_tags.dart';
import 'package:mechanix_files/features/search/presentation/search_widgets.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// The name shown for the folder at [path]: translated for Home, Downloads,
/// Documents, Trash and the root, else its own name.
String folderDisplayName(AppLocalizations l10n, String path) {
  if (path == '/' || path.isEmpty) return l10n.root;
  if (path == AppPaths.homeDir) return l10n.home;
  if (path == AppPaths.downloadsDir) return l10n.downloads;
  if (path == AppPaths.documentsDir) return l10n.documents;
  if (path == AppPaths.trashDir) return l10n.trash;
  return p.basename(path);
}

/// Searches the open folder [rootPath] (not its subfolders), using the
/// items [controller] has already listed, so hidden files follow its setting.
///
/// Type `/` for type tags (`/pdf`, `/images`…); several tags match any of
/// those types. Pops with the [Directory] to open when a folder is tapped;
/// files open from here.
class SearchPage extends StatefulWidget {
  final String rootPath;
  final FileManagerController controller;
  final FileExplorerPageState? explorerState;
  final SearchHistoryRepository? history;

  const SearchPage({
    super.key,
    required this.rootPath,
    required this.controller,
    this.explorerState,
    this.history,
  });

  @override
  State<SearchPage> createState() => _SearchPageState();
}

/// Invisible first character kept in the field while tags are shown, so
/// Backspace at the start deletes it and that removes the last tag. On-screen
/// keyboards don't report Backspace in an empty field.
const _tagSentinel = '\u200B';

class _SearchPageState extends State<SearchPage> {
  final _text = PlainTextEditingController();
  final _focus = FocusNode();
  final List<SearchTag> _tags = [];

  late final SearchHistoryRepository _history =
      widget.history ?? SearchHistoryRepository();

  List<FileSystemEntity> _results = const [];
  List<String> _recent = const [];
  Timer? _debounce;

  /// When Backspace last removed a tag.
  DateTime? _lastTagRemoval;

  /// One Backspace can reach the field twice (the key and the keyboard's
  /// text update); deletes this close to a tag removal don't remove another.
  static const _tagRemovalGap = Duration(milliseconds: 150);

  /// What's typed, without the tag sentinel.
  String get _typed =>
      _text.text.startsWith(_tagSentinel)
          ? _text.text.substring(_tagSentinel.length)
          : _text.text;

  /// Text after a leading `/`: picking a tag instead of searching.
  bool get _tagMode => _typed.startsWith('/');
  String get _tagFilter => _typed.substring(1).trim().toLowerCase();
  String get _keyword => _tagMode ? '' : _typed.trim();

  List<SearchTag> get _availableTags =>
      SearchTag.values.where((t) => !_tags.contains(t)).toList();

  /// Tags left to add whose slug starts with what's typed after `/`.
  List<SearchTag> get _matchingTags =>
      _availableTags.where((t) => t.slug.startsWith(_tagFilter)).toList();

  @override
  void initState() {
    super.initState();
    _text.addListener(_onTextChanged);
    // The folder changed (rename, move, trash…): search its new contents.
    widget.controller.paginatedEntities.addListener(_runQuery);
    _history.load().then((list) {
      if (mounted) setState(() => _recent = list);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.removeListener(_onTextChanged);
    widget.controller.paginatedEntities.removeListener(_runQuery);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_tags.isNotEmpty) {
      // Sentinel deleted: Backspace at the start removes the last tag.
      if (!_text.text.startsWith(_tagSentinel)) {
        final now = DateTime.now();
        final last = _lastTagRemoval;
        if (last == null || now.difference(last) >= _tagRemovalGap) {
          _tags.removeLast();
          _lastTagRemoval = now;
        }
        // Puts the sentinel back if tags are left.
        _setText(_text.text);
        _runQuery();
        return;
      }
      // Keep the cursor after the sentinel.
      final selection = _text.selection;
      if (selection.isValid && selection.start < _tagSentinel.length) {
        _text.selection = TextSelection(
          baseOffset: selection.baseOffset.clamp(1, _text.text.length),
          extentOffset: selection.extentOffset.clamp(1, _text.text.length),
        );
        return;
      }
    }

    // "/pdf " followed by a space turns into a tag.
    final typed = RegExp(r'^/(\S+)\s(.*)$').firstMatch(_typed);
    final tag = typed == null ? null : SearchTag.fromSlug(typed.group(1)!);
    if (tag != null) {
      _addTag(tag, rest: typed!.group(2)!);
      return;
    }

    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), _runQuery);
  }

  void _runQuery() {
    if (!mounted) return;
    setState(
      () =>
          _results = filterSearchResults(
            widget.controller.filteredEntities,
            _keyword,
            _tags.toSet(),
          ),
    );
  }

  /// Sets what's typed, adding the sentinel while there are tags.
  void _setText(String value) {
    final text = (_tags.isEmpty ? '' : _tagSentinel) + value;
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _addTag(SearchTag tag, {String rest = ''}) {
    if (!_tags.contains(tag)) _tags.add(tag);
    _setText(rest);
    _focus.requestFocus();
    _runQuery();
  }

  void _removeTag(SearchTag tag) {
    _tags.remove(tag);
    _setText(_typed);
    _runQuery();
  }

  /// The search as typed, tags first, e.g. "/pdf my docs".
  String get _searchString =>
      [for (final t in _tags) '/${t.slug}', _keyword].join(' ').trim();

  void _applyRecent(String search) {
    _tags.clear();
    final words = <String>[];
    for (final word in search.split(RegExp(r'\s+'))) {
      final tag =
          word.startsWith('/') && words.isEmpty
              ? SearchTag.fromSlug(word.substring(1))
              : null;
      if (tag != null) {
        if (!_tags.contains(tag)) _tags.add(tag);
      } else if (word.isNotEmpty) {
        words.add(word);
      }
    }
    _setText(words.join(' '));
    _runQuery();
  }

  Future<void> _saveSearch() async {
    final search = _searchString;
    if (search.isEmpty) return;
    final list = await _history.add(search);
    if (mounted) setState(() => _recent = list);
  }

  void _onSubmitted(String _) {
    if (_tagMode) {
      final exact = SearchTag.fromSlug(_tagFilter);
      final matches = _matchingTags;
      final tag =
          exact != null && !_tags.contains(exact)
              ? exact
              : (matches.length == 1 ? matches.first : null);
      if (tag != null) _addTag(tag);
      return;
    }
    _saveSearch();
  }

  /// Clears the search, or leaves when there is nothing to clear.
  void _onClear() {
    if (_typed.isEmpty && _tags.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    _tags.clear();
    _setText('');
    _focus.requestFocus();
    _runQuery();
  }

  Future<void> _openResult(FileSystemEntity entity) async {
    unawaited(_saveSearch());
    if (entity is Directory) {
      Navigator.of(context).pop(entity);
      return;
    }
    await handleFileTap(
      context,
      entity,
      entity.path,
      false,
      widget.explorerState,
      widget.controller,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      appBar: MechanixAppBar.small(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        leading: MechanixIconButton.standard(
          key: const ValueKey('search_back_button'),
          icon: ImageIcon(
            const AssetImage(FileIcons.back),
            color: colorScheme.onSurface,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: _buildField(context, l10n),
        actions: [
          MechanixIconButton.standard(
            key: const ValueKey('search_clear_button'),
            type: IconButtonType.rounded,
            icon: ImageIcon(
              const AssetImage(FileIcons.close),
              color: colorScheme.onSurface,
            ),
            onPressed: _onClear,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: MechanixDivider(
              space: 1,
              thickness: 1,
              color: colorScheme.outline,
            ),
          ),
          Expanded(
            child: SafeArea(top: false, child: _buildBody(context, l10n)),
          ),
        ],
      ),
    );
  }

  /// Minimum width of the text field after the tags.
  static const double _minFieldWidth = 64;

  /// Tags, then the text field. The whole row scrolls sideways together,
  /// ending at the cursor.
  Widget _buildField(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textStyle = theme.textTheme.titleMedium?.copyWith(
      color: _tagMode ? colorScheme.primary : colorScheme.onSurface,
    );

    final field = TextField(
      key: const ValueKey('search_field'),
      controller: _text,
      focusNode: _focus,
      autofocus: true,
      textInputAction: TextInputAction.search,
      onSubmitted: _onSubmitted,
      cursorColor: colorScheme.primary,
      style: textStyle,
      // Same menu as MechanixTextField: Paste always shown.
      contextMenuBuilder: MechanixTextFieldContextMenu.builder,
      // No underline from the app's input theme.
      decoration: searchFieldDecoration(
        context,
        hintText:
            _tags.isEmpty
                ? l10n.searchIn(folderDisplayName(l10n, widget.rootPath))
                : null,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Without tags the field fills the bar. With tags it is as wide as
        // its text (plus room for the cursor), so it never scrolls on its
        // own; the row scrolls instead. Same widget tree either way, so the
        // field keeps focus when tags come and go.
        final painter = TextPainter(
          text: TextSpan(text: _typed, style: textStyle),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final textWidth = painter.width + 24;
        final fieldWidth =
            _tags.isEmpty
                ? (textWidth > constraints.maxWidth
                    ? textWidth
                    : constraints.maxWidth)
                : (textWidth > _minFieldWidth ? textWidth : _minFieldWidth);
        painter.dispose();

        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            scrollbars: false,
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
              PointerDeviceKind.stylus,
            },
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // Starts at the end, so the cursor stays in view as tags and
            // text are added.
            reverse: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _focus.requestFocus,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final tag in _tags)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: SearchTagChip(
                          key: ValueKey('search_bar_tag_${tag.slug}'),
                          label: tag.label,
                          tonal: true,
                          onTap: () => _removeTag(tag),
                        ),
                      ),
                    SizedBox(width: fieldWidth, child: field),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    if (_tagMode) return _buildTagMenu(context, l10n);

    if (_keyword.isEmpty && _tags.isEmpty) {
      return _recent.isEmpty
          ? _buildSuggested(context, l10n)
          : _buildRecent(context, l10n);
    }

    if (_results.isEmpty) {
      return _buildNoResults(context, l10n);
    }

    return _buildResults(context, l10n);
  }

  /// Typing `/`: every tag not used yet, filtered by what follows.
  Widget _buildTagMenu(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final matching = _matchingTags;
    final noMatch = matching.isEmpty && _tagFilter.isNotEmpty;
    final shown = noMatch ? _availableTags : matching;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      children: [
        if (noMatch) ...[
          Text(
            l10n.noTagsMatch(_tagFilter),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurface,
              fontFamily: MechanixFontFamily.geistMono,
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (shown.isNotEmpty) ...[
          Text(
            l10n.type,
            style: theme.textTheme.labelLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in shown)
                SearchTagChip(
                  key: ValueKey('search_tag_${tag.slug}'),
                  label: tag.label,
                  onTap: () => _addTag(tag),
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// No recent searches yet: the main type tags.
  Widget _buildSuggested(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    const suggested = [
      SearchTag.pdf,
      SearchTag.images,
      SearchTag.audio,
      SearchTag.video,
    ];

    return ListView(
      children: [
        for (final tag in suggested)
          MechanixListTile(
            key: ValueKey('search_suggested_${tag.slug}'),
            minHeight: 56,
            gap: 16,
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leadingIconColor: colorScheme.onSurface,
            leadingWidgets: [ImageIcon(AssetImage(tag.icon), size: 24)],
            label: Text('/${tag.slug}', style: theme.textTheme.titleMedium),
            trailingWidgets: [
              Text(
                l10n.type,
                style: theme.textTheme.bodyLarge!.copyWith(
                  color: colorScheme.onSecondaryFixed,
                ),
              ),
            ],
            onTap: () => _addTag(tag),
          ),
      ],
    );
  }

  Widget _buildRecent(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.recentSearches,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              MechanixButton.text(
                key: const ValueKey('search_clear_recent'),
                size: ButtonSize.xSmall,
                labelText: Text(
                  l10n.clearAll,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
                onPressed: () async {
                  final list = await _history.clear();
                  if (mounted) setState(() => _recent = list);
                },
              ),
            ],
          ),
        ),
        for (final search in _recent)
          MechanixListTile(
            key: ValueKey('search_recent_$search'),
            minHeight: 56,
            gap: 16,
            contentPadding: const EdgeInsets.only(left: 20, right: 8),
            leadingIconColor: colorScheme.onSurface,
            leadingWidgets: const [
              ImageIcon(AssetImage(FileIcons.searchRecent), size: 24),
            ],
            labelText: search,
            label: Text(search, style: theme.textTheme.titleMedium),
            trailingWidgets: [
              MechanixIconButton.standard(
                icon: ImageIcon(
                  const AssetImage(FileIcons.close),
                  color: colorScheme.onSurface,
                ),
                onPressed: () async {
                  final list = await _history.remove(search);
                  if (mounted) setState(() => _recent = list);
                },
              ),
            ],
            onTap: () => _applyRecent(search),
          ),
      ],
    );
  }

  Widget _buildNoResults(BuildContext context, AppLocalizations l10n) {
    if (_keyword.isEmpty) {
      return SearchNoResults(
        title: l10n.noResultsIn(
          _tags.map((t) => t.displayName(l10n)).join(', '),
        ),
      );
    }
    return SearchNoResults(
      title: l10n.noResultsFor(_keyword),
      subtitle: l10n.checkSpellingAndRetry,
    );
  }

  Widget _buildResults(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final nameStyle = theme.textTheme.titleMedium?.copyWith(
      color: colorScheme.onSurface,
    );

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
      ),
      child: ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _results.length,
        itemBuilder: (context, index) {
          final entity = _results[index];
          final explorer = widget.explorerState;

          // Same long-press menu as the folder. Search stays open and its
          // results update when the folder changes.
          void showActions() {
            if (explorer == null || !explorer.mounted) return;
            _focus.unfocus();
            showSingleSelectActionsSheet(
              context,
              path: entity.path,
              controller: widget.controller,
              state: explorer,
            );
          }

          final tile = MechanixListTile(
            key: ValueKey('search_result_${entity.path}'),
            minHeight: 64,
            gap: 16,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 8,
            ),
            leadingWidgets: [FileIconTile(icon: entity.iconPath)],
            label: HighlightedName(
              name: p.basename(entity.path),
              query: _keyword,
              style: nameStyle,
              highlightColor: colorScheme.primary,
            ),
            supportingText: formatModifiedTime(
              context,
              entity.statSync().modified,
            ),
            onTap: () => _openResult(entity),
            onLongPress: explorer == null ? null : showActions,
          );

          return GestureDetector(
            onSecondaryTap: explorer == null ? null : showActions,
            child: tile,
          );
        },
      ),
    );
  }
}

/// A tag button: outlined in the tag menu, tonal in the search bar.
class SearchTagChip extends StatelessWidget {
  final String label;
  final bool tonal;
  final VoidCallback onTap;

  const SearchTagChip({
    super.key,
    required this.label,
    required this.onTap,
    this.tonal = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final radius = BorderRadius.circular(2);

    return Material(
      color: tonal ? colorScheme.surfaceContainerHighest : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: tonal ? BorderSide.none : BorderSide(color: colorScheme.outline),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: tonal ? 8 : 10,
            vertical: tonal ? 4 : 8,
          ),
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color:
                  tonal
                      ? colorScheme.onSecondaryContainer
                      : colorScheme.onSurface,
              fontFamily: MechanixFontFamily.geistMono,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );
  }
}
