import 'dart:ui';

import 'package:file/file.dart';
import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_details_dialog.dart';
import 'package:mechanix_files/features/files_explorer/presentation/name_sheet.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/search/data/search_filter.dart';
import 'package:mechanix_files/features/search/presentation/search_widgets.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Custom bottom-bar content, e.g. the zip being extracted.
class FolderPickerSummary {
  final String icon;
  final String title;
  final Future<String> subtitle;

  const FolderPickerSummary({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
}

/// Full-height sheet for choosing where to put [items] (e.g. "Move to").
/// [allowItemsFolder] allows picking the items' own folder.
Future<String?> showFolderPickerSheet(
  BuildContext context, {
  required String title,
  required List<String> items,
  bool showHiddenFiles = false,
  FolderPickerSummary? summary,
  bool allowItemsFolder = false,
}) {
  return MechanixBottomSheet.showModal<String>(
    context: context,
    showDragHandle: true,
    builder:
        (sheetContext) => SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.9,
          child: FolderPickerSheet(
            title: title,
            items: items,
            showHiddenFiles: showHiddenFiles,
            summary: summary,
            allowItemsFolder: allowItemsFolder,
          ),
        ),
  );
}

class FolderPickerSheet extends StatefulWidget {
  final String title;
  final List<String> items;
  final bool showHiddenFiles;
  final FolderPickerSummary? summary;
  final bool allowItemsFolder;

  const FolderPickerSheet({
    super.key,
    required this.title,
    required this.items,
    this.showHiddenFiles = false,
    this.summary,
    this.allowItemsFolder = false,
  });

  @override
  State<FolderPickerSheet> createState() => _FolderPickerSheetState();
}

/// A starting location in the picker.
class _Location {
  final String path;
  final String label;
  final String icon;

  const _Location(this.path, this.label, this.icon);
}

class _FolderPickerSheetState extends State<FolderPickerSheet> {
  /// Open folder; null shows the list of locations.
  String? _dir;
  List<FileSystemEntity> _entries = [];
  bool _loading = false;

  /// Search: filters the locations or the open folder by name.
  bool _searching = false;
  final _searchController = PlainTextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _startSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _searchFocus.requestFocus(),
    );
  }

  /// X: clears the search, or closes it when there is nothing to clear.
  void _clearSearch() {
    if (_searchController.text.isEmpty) {
      _stopSearch();
      return;
    }
    _searchController.clear();
    setState(() => _query = '');
    _searchFocus.requestFocus();
  }

  void _stopSearch() {
    _searchController.clear();
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  bool get _hasQuery => _query.trim().isNotEmpty;

  late final Future<int> _size = _totalSize(widget.items);

  List<_Location> _locations(AppLocalizations l10n) {
    final fs = AppFileSystem.instance;
    return [
      _Location(AppPaths.homeDir, l10n.home, FileIcons.home),
      _Location(AppPaths.documentsDir, l10n.documents, FileIcons.homeDocuments),
      _Location(AppPaths.downloadsDir, l10n.downloads, FileIcons.downloads),
      _Location(AppPaths.picturesDir, l10n.pictures, FileIcons.imageFile),
      _Location(AppPaths.musicDir, l10n.music, FileIcons.audio),
      _Location(AppPaths.videosDir, l10n.videos, FileIcons.videos),
    ].where((l) => fs.directory(l.path).existsSync()).toList();
  }

  static Future<int> _totalSize(List<String> paths) async {
    final fs = AppFileSystem.instance;
    var total = 0;
    for (final path in paths) {
      try {
        if (await fs.isDirectory(path)) {
          total += await loadFolderSize(path) ?? 0;
        } else {
          total += (await fs.file(path).stat()).size;
        }
      } catch (_) {
        // Unreadable item: leave it out.
      }
    }
    return total;
  }

  Future<void> _open(String? dir) async {
    if (_searching) _stopSearch();
    setState(() {
      _dir = dir;
      _entries = [];
      _loading = dir != null;
    });
    if (dir == null) return;

    final entries = <FileSystemEntity>[];
    try {
      await for (final entity in AppFileSystem.instance
          .directory(dir)
          .list(followLinks: false)
          .handleError((_) {})) {
        final name = p.basename(entity.path);
        if (!widget.showHiddenFiles && name.startsWith('.')) continue;
        entries.add(entity);
      }
    } catch (_) {
      // Unreadable folder: show it empty.
    }

    // Folders first, then files, each by name.
    entries.sort((a, b) {
      final aDir = a is Directory, bDir = b is Directory;
      if (aDir != bDir) return aDir ? -1 : 1;
      return p
          .basename(a.path)
          .toLowerCase()
          .compareTo(p.basename(b.path).toLowerCase());
    });

    if (!mounted || _dir != dir) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  void _back(List<_Location> locations) {
    if (_searching) {
      _stopSearch();
      return;
    }
    final dir = _dir;
    if (dir == null) {
      Navigator.of(context).pop();
    } else if (locations.any((l) => l.path == dir) || dir == '/') {
      _open(null);
    } else {
      _open(p.dirname(dir));
    }
  }

  /// True for a folder being moved, or one inside it.
  bool _isMovedFolder(String path) =>
      widget.items.any((item) => path == item || p.isWithin(item, path));

  /// Asks for a name, creates the folder in [dir] and opens it, ready to
  /// pick with the check button.
  Future<void> _createFolder(String dir) async {
    final l10n = AppLocalizations.of(context)!;
    final suggested = await generateUniqueFolderName(context, dir);
    if (!mounted) return;

    final name = await showNameSheet(
      context,
      title: l10n.newFolder,
      initialName: suggested,
      showBack: true,
      showClear: true,
      fieldKey: const ValueKey('new_folder_field'),
      validate: (name) => invalidNameError(l10n, name),
      onSave: (name) async {
        final error = await nameErrorIn(l10n, dir, name);
        if (error != null) return error;
        try {
          await AppFileSystem.instance.directory(p.join(dir, name)).create();
          return null;
        } catch (_) {
          return l10n.createFolderFailed;
        }
      },
    );
    if (name == null || !mounted) return;
    await _open(p.join(dir, name));
  }

  /// Whether the open folder can take the items.
  bool get _canMoveHere {
    final dir = _dir;
    if (dir == null || _isMovedFolder(dir)) return false;
    if (widget.allowItemsFolder) return true;
    // Already there.
    return !widget.items.every((item) => p.dirname(item) == dir);
  }

  /// The open folder's contents matching the search, ordered as in search:
  /// names starting with it first, then A to Z.
  List<FileSystemEntity> get _visibleEntries =>
      _hasQuery
          ? filterByName(_entries, (e) => p.basename(e.path), _query)
          : _entries;

  List<_Location> _visibleLocations(List<_Location> locations) =>
      _hasQuery ? filterByName(locations, (l) => l.label, _query) : locations;

  String _title(AppLocalizations l10n, List<_Location> locations) {
    final dir = _dir;
    if (dir == null) return widget.title;
    for (final location in locations) {
      if (location.path == dir) return location.label;
    }
    return p.basename(dir);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final locations = _locations(l10n);
    // Filtered and sorted once per build, not once per row.
    final visibleLocations = _visibleLocations(locations);
    final visibleEntries = _visibleEntries;

    return PopScope(
      // Back goes up a folder first, then closes the sheet.
      canPop: _dir == null && !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back(locations);
      },
      child: Column(
        children: [
          /// Header: back, title
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                MechanixIconButton.standard(
                  key: const ValueKey('folder_picker_back'),
                  type: IconButtonType.rounded,
                  icon: ImageIcon(
                    const AssetImage(FileIcons.back),
                    color: colorScheme.onSurface,
                    size: 24,
                  ),
                  onPressed: () => _back(locations),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child:
                      _searching
                          ? TextField(
                            key: const ValueKey('folder_picker_search_field'),
                            controller: _searchController,
                            focusNode: _searchFocus,
                            textInputAction: TextInputAction.search,
                            cursorColor: colorScheme.primary,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: colorScheme.onSurface,
                            ),
                            contextMenuBuilder:
                                MechanixTextFieldContextMenu.builder,
                            decoration: searchFieldDecoration(
                              context,
                              hintText:
                                  _dir == null
                                      ? l10n.searchHint
                                      : l10n.searchIn(
                                        _title(l10n, locations),
                                      ),
                            ),
                            onChanged:
                                (query) => setState(() => _query = query),
                          )
                          : Text(
                            _title(l10n, locations),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: colorScheme.onSurface,
                            ),
                          ),
                ),
                if (_searching)
                  MechanixIconButton.standard(
                    key: const ValueKey('folder_picker_search_clear'),
                    type: IconButtonType.rounded,
                    icon: ImageIcon(
                      const AssetImage(FileIcons.close),
                      color: colorScheme.onSurface,
                      size: 24,
                    ),
                    onPressed: _clearSearch,
                  ),
                if (!_searching)
                  MechanixIconButton.standard(
                    key: const ValueKey('folder_picker_search'),
                    type: IconButtonType.rounded,
                    icon: ImageIcon(
                      const AssetImage(FileIcons.search),
                      color: colorScheme.onSurface,
                      size: 24,
                    ),
                    onPressed: _startSearch,
                  ),
                // New folder, inside a folder only (not on the locations
                // list, or in a folder being moved).
                if (!_searching && _dir != null && !_isMovedFolder(_dir!))
                  MechanixIconButton.standard(
                    key: const ValueKey('folder_picker_new_folder'),
                    type: IconButtonType.rounded,
                    icon: ImageIcon(
                      const AssetImage(FileIcons.createFolder),
                      color: colorScheme.onSurface,
                      size: 24,
                    ),
                    onPressed: () => _createFolder(_dir!),
                  ),
              ],
            ),
          ),

          // Same inset line as the search screen, while searching.
          if (_searching)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: MechanixDivider(
                space: 1,
                thickness: 1,
                color: colorScheme.outline,
              ),
            ),

          /// Locations, or the open folder's contents
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
              ),
              child:
                  _dir == null
                      ? (visibleLocations.isEmpty
                          ? SearchNoResults(
                            title: l10n.noResultsFor(_query.trim()),
                            subtitle: l10n.checkSpellingAndRetry,
                          )
                          : ListView(
                            children: [
                              for (final location in visibleLocations)
                                _PickerRow(
                                  icon: location.icon,
                                  label: location.label,
                                  query: _query,
                                  isFolder: true,
                                  onTap: () => _open(location.path),
                                ),
                            ],
                          ))
                      : _loading
                      ? const SizedBox.shrink()
                      : visibleEntries.isEmpty
                      ? (_hasQuery
                          ? SearchNoResults(
                            title: l10n.noResultsFor(_query.trim()),
                            subtitle: l10n.checkSpellingAndRetry,
                          )
                          : Center(
                            child: Text(
                              l10n.emptyFolderMessage,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ))
                      : ListView.builder(
                        itemCount: visibleEntries.length,
                        itemBuilder: (context, index) {
                          final entity = visibleEntries[index];
                          final isFolder = entity is Directory;
                          final blocked =
                              isFolder && _isMovedFolder(entity.path);
                          return _PickerRow(
                            icon: isFolder ? FileIcons.folder : entity.iconPath,
                            label: p.basename(entity.path),
                            query: _query,
                            isFolder: isFolder,
                            enabled: !blocked,
                            trailingText:
                                isFolder
                                    ? null
                                    : formatBytesDecimal(
                                      _safeSize(entity as File),
                                    ),
                            onTap:
                                isFolder && !blocked
                                    ? () => _open(entity.path)
                                    : null,
                          );
                        },
                      ),
            ),
          ),

          /// Items being moved, and the button that picks this folder
          Container(
            color: colorScheme.surfaceContainer,
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  _IconTile(
                    icon: widget.summary?.icon ?? FileIcons.duplicate,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: widget.summary != null
                        ? _SummaryText(summary: widget.summary!)
                        : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.itemCount(widget.items.length),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colorScheme.onSurface,
                          ),
                        ),
                        FutureBuilder<int>(
                          future: _size,
                          builder: (context, size) {
                            final names = widget.items
                                .map(p.basename)
                                .join(', ');
                            final sizeText =
                                size.connectionState == ConnectionState.done
                                    ? formatBytesDecimal(size.data ?? 0)
                                    : l10n.calculating;
                            return Text(
                              '$names · $sizeText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  MechanixIconButton.tonal(
                    key: const ValueKey('folder_picker_confirm'),
                    type: IconButtonType.rounded,
                    size: IconButtonSize.small,
                    backgroundColor: colorScheme.surfaceContainerHighest,
                    icon: ImageIcon(
                      const AssetImage(FileIcons.check),
                      size: 20,
                      // Full onSurface when it can be tapped, faded when not.
                      color:
                          _canMoveHere
                              ? colorScheme.onSurface
                              : colorScheme.onSurface.withValues(alpha: 0.38),
                    ),
                    onPressed:
                        _canMoveHere
                            ? () => Navigator.of(context).pop(_dir)
                            : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static int _safeSize(File file) {
    try {
      return file.statSync().size;
    } catch (_) {
      return 0;
    }
  }
}

/// A folder (with a chevron) or a file (with its size) in the picker.
class _PickerRow extends StatelessWidget {
  final String icon;
  final String label;

  /// Search text to highlight in [label].
  final String query;
  final bool isFolder;
  final bool enabled;
  final String? trailingText;
  final VoidCallback? onTap;

  const _PickerRow({
    required this.icon,
    required this.label,
    this.query = '',
    required this.isFolder,
    this.enabled = true,
    this.trailingText,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Opacity(
      opacity: enabled ? 1 : 0.38,
      child: MechanixListTile(
        minHeight: 56,
        gap: 16,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        leadingWidgets: [_IconTile(icon: icon)],
        label: HighlightedName(
          name: label,
          query: query,
          highlightColor: colorScheme.primary,
          style: theme.textTheme.titleMedium?.copyWith(
            color: colorScheme.onSurface,
          ),
        ),
        trailingWidgets: [
          if (isFolder)
            Icon(
              Icons.chevron_right,
              color: colorScheme.onSurfaceVariant,
              size: 24,
            )
          else if (trailingText != null)
            Text(
              trailingText!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
        ],
        onTap: onTap,
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  final String icon;

  const _IconTile({required this.icon});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ImageIcon(AssetImage(icon), size: 24, color: colorScheme.onSurface);
  }
}

/// Bottom-bar text for a [FolderPickerSummary].
class _SummaryText extends StatelessWidget {
  final FolderPickerSummary summary;

  const _SummaryText({required this.summary});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          summary.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            color: colorScheme.onSurface,
          ),
        ),
        FutureBuilder<String>(
          future: summary.subtitle,
          builder:
              (context, subtitle) => Text(
                subtitle.connectionState == ConnectionState.done
                    ? (subtitle.data ?? '')
                    : l10n.calculating,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
        ),
      ],
    );
  }
}
