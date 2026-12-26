import 'dart:async';
import 'dart:ui';

import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/constants/path_constants.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_boc.dart';
import 'package:mechanix_files/features/files_explorer/blocs/file_state.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/app_logger.dart';
import 'package:mechanix_files/core/utils/commons.dart';
import 'package:mechanix_files/core/utils/error_sheet.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_home/data/device_monitor.dart';
import 'package:mechanix_files/features/files_home/data/location_stats.dart';
import 'package:mechanix_files/features/files_home/data/udisks_service.dart';
import 'package:mechanix_files/features/files_home/data/models/file_item.dart';
import 'package:mechanix_files/features/recents/presentation/recent_files.dart';
import 'package:mechanix_files/features/trash/bloc/trash_bloc.dart';
import 'package:mechanix_files/features/trash/bloc/trash_event.dart';
import 'package:mechanix_files/features/trash/bloc/trash_state.dart';
import 'package:mechanix_files/features/trash/presentation/trash.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:widgets/widgets.dart';

class FileHomePage extends StatefulWidget {
  final String title;
  final List<FileItem> path;

  const FileHomePage({super.key, this.title = "", this.path = const []});

  @override
  FileHomePageState createState() => FileHomePageState();
}

class FileHomePageState extends State<FileHomePage> {
  final downloadsDir = AppPaths.downloadsDir;
  final documentsDir = AppPaths.documentsDir;
  final homeDir = AppPaths.homeDir;
  final recentDir = AppPaths.recentDir;

  List<RemovableDrive> _drives = const [];
  final Map<String, LocationStats> _driveStats = {};

  /// Drives that failed to mount, by id, until unplugged or mounted.
  final Map<String, MountFailure> _mountFailures = {};

  /// Reports USB drives and phones as they connect, disconnect or change.
  final _deviceMonitor = DeviceMonitor();
  StreamSubscription<void>? _deviceChanges;

  /// USB drives from udisksd over D-Bus: events, mount and eject.
  final _udisks = UDisksService();
  StreamSubscription<void>? _udisksChanges;
  Timer? _followUpRead;

  /// How long after device events the drives are read once more.
  static const _followUpDelay = Duration(seconds: 2);

  /// Set while drives are being read, so reads do not overlap.
  bool _readingDrives = false;

  /// A refresh asked for while a read was running: done right after it.
  bool _readAgain = false;

  /// Whether the last read came from udisks. Drive ids differ between
  /// udisks and /proc/mounts, so connects and removals are only reported
  /// between two reads from the same source.
  bool? _lastReadFromUdisks;

  /// USB drives ejected here; their removal needs no snackbar.
  final Set<String> _ejectedIds = {};

  @override
  void initState() {
    super.initState();
    _handleAutoNavigation();
    _refreshDrives(force: true);
    // The Trash tile's count and size come from the trash bloc.
    context.read<TrashBloc>().add(LoadTrash());
    _startDeviceMonitor();
  }

  @override
  void dispose() {
    _followUpRead?.cancel();
    _deviceChanges?.cancel();
    _deviceMonitor.dispose();
    _udisksChanges?.cancel();
    _udisks.dispose();
    super.dispose();
  }

  /// Refreshes drives on udisks (USB) and gvfs (phones) events.
  Future<void> _startDeviceMonitor() async {
    _udisksChanges = _udisks.changes.listen((_) => _refreshDrives(force: true));
    if (await _udisks.start()) _refreshDrives(force: true);

    _deviceChanges = _deviceMonitor.changes.listen((_) async {
      await _refreshDrives(force: true);

      // Read again shortly after, once a switching phone has settled.
      _followUpRead?.cancel();
      _followUpRead = Timer(_followUpDelay, () => _refreshDrives(force: true));
    });
    await _deviceMonitor.start();
  }

  /// Rereads drives and phones; stats only if the list changed or [force].
  Future<void> _refreshDrives({bool force = false}) async {
    if (_readingDrives) {
      // Read again after the current read finishes.
      _readAgain = true;
      return;
    }
    _readingDrives = true;
    try {
      await _readDrives(force: force);
      while (_readAgain && mounted) {
        _readAgain = false;
        await _readDrives(force: true);
      }
    } finally {
      _readingDrives = false;
    }
  }

  Future<void> _readDrives({required bool force}) async {
    // Noted before reading: udisks may become available meanwhile.
    final fromUdisks = _udisks.isAvailable;
    final usbDrives =
        fromUdisks
            ? [for (final v in _udisks.volumes) RemovableDrive.fromVolume(v)]
            : await findRemovableDrives();
    final drives = [...usbDrives, ...await findPhones()];
    final changed =
        drives.length != _drives.length ||
        drives.any((drive) => !_drives.contains(drive));
    if (!mounted) return;

    // Not on the first read: drives plugged in before the app started.
    if (_lastReadFromUdisks == fromUdisks) {
      _reportUsbChanges(_usbIds(_drives), _usbIds(drives));
    }
    _lastReadFromUdisks = fromUdisks;

    if (changed) {
      // Lists the trashes of drives plugged in, drops those removed.
      context.read<TrashBloc>().add(LoadTrash());
      setState(() {
        _drives = drives;
        _driveStats.removeWhere(
          (id, _) => !drives.any((drive) => drive.id == id),
        );
        _mountFailures.removeWhere(
          (id, _) => !drives.any((drive) => drive.id == id),
        );
      });
    }

    // Measure only if the list changed or a refresh is forced.
    if (!changed && !force) return;

    for (final drive in drives) {
      if (!drive.isMounted) continue;
      final stats = await driveStats(drive);
      if (!mounted || !_drives.contains(drive)) continue;
      setState(() => _driveStats[drive.id] = stats);
    }
  }

  static Set<String> _usbIds(List<RemovableDrive> drives) => {
    for (final drive in drives)
      if (drive.kind == DriveKind.usb) drive.id,
  };

  /// "USB drive connected" or "USB drive removed", with OK, as in the
  /// design. Mounting a connected drive changes nothing here.
  void _reportUsbChanges(Set<String> before, Set<String> now) {
    final removed = before.difference(now).difference(_ejectedIds);
    _ejectedIds.removeAll(before.difference(now));
    final added = now.difference(before);
    final l10n = AppLocalizations.of(context)!;
    final text =
        removed.isNotEmpty
            ? l10n.usbDriveRemoved
            : added.isNotEmpty
            ? l10n.usbDriveConnected
            : null;
    if (text == null) return;
    showAppSnackbar(
      context,
      text,
      actionLabel: l10n.ok.toUpperCase(),
      // The action closes the snackbar; nothing else to do.
      onAction: () {},
    );
  }

  /// Opens a drive.
  Future<void> _openDrive(RemovableDrive drive) async {
    final volume = drive.volume;
    if (volume != null && !drive.isMounted) {
      final String mountPoint;
      try {
        mountPoint = await _udisks.mount(volume);
      } catch (e) {
        AppLogger.e('Mounting ${drive.name}: $e');
        if (!mounted) return;
        final failure = MountFailure.of(e);
        setState(() => _mountFailures[drive.id] = failure);
        final l10n = AppLocalizations.of(context)!;
        // A sheet, not a snackbar: the user has to act (as on Android/iOS).
        // The raw udisks error is only logged.
        await showErrorSheet(
          context,
          icon:
              failure == MountFailure.notAuthorized
                  ? ErrorSheetIcon.lock
                  : ErrorSheetIcon.error,
          title: l10n.mountFailed(_driveLabel(l10n, drive)),
          message: _mountFailureText(l10n, failure),
        );
        return;
      }
      if (!mounted) return;
      setState(() => _mountFailures.remove(drive.id));
      onTap(context, mountPoint, drive.name);
      return;
    }

    if (drive.kind == DriveKind.phone) {
      final stats = await driveStats(drive);
      if (!mounted) return;
      setState(() => _driveStats[drive.id] = stats);

      if (stats.itemCount == 0) {
        showAppSnackbar(
          context,
          AppLocalizations.of(context)!.allowFileTransfer,
        );
        return;
      }
    }
    if (!mounted) return;
    onTap(context, drive.path, drive.name);
  }

  /// Why a drive couldn't be opened, in plain words.
  static String _mountFailureText(
    AppLocalizations l10n,
    MountFailure failure,
  ) => switch (failure) {
    MountFailure.unsupportedOrDamaged => l10n.mountFailedDamaged,
    MountFailure.notAuthorized => l10n.mountFailedNotAllowed,
    MountFailure.noFilesystem => l10n.mountFailedNoFiles,
    MountFailure.other => l10n.mountFailedOther,
  };

  /// Unmounts and powers off a USB drive so it can be pulled out.
  Future<void> _ejectDrive(RemovableDrive drive) async {
    final volume = drive.volume;
    if (volume == null) return;
    final l10n = AppLocalizations.of(context)!;

    try {
      _ejectedIds.add(drive.id);
      await _udisks.eject(volume);
      if (mounted) showAppSnackbar(context, l10n.ejected(drive.name));
    } catch (e) {
      _ejectedIds.remove(drive.id);
      AppLogger.e('Ejecting ${drive.name}: $e');
      if (mounted) showAppSnackbar(context, l10n.ejectFailed(drive.name));
    }
    _refreshDrives(force: true);
  }

  void _handleAutoNavigation() {
    if (widget.path.isEmpty) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(
          builder:
              (_) => FileExplorerPage(
                startPath: "/${widget.path.map((e) => e.name).join("/")}",
                path: widget.path,
              ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocSelector<
      FilesBloc,
      FilesState,
      ({
        bool isCopyMode,
        bool isMoveMode,
        List<String> copiedPaths,
        List<String> movePaths,
      })
    >(
      selector:
          (state) => (
            isCopyMode: state.isCopyMode,
            isMoveMode: state.isMoveMode,
            copiedPaths: state.copiedPaths,
            movePaths: state.movedPaths,
          ),
      builder: (context, selectionState) {
        // Copied and cut items are pasted from a folder's menu, so the
        // title stays the same in those modes.
        final title = AppLocalizations.of(context)!.filesHomeTitle;

        final l10n = AppLocalizations.of(context)!;
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;

        return Scaffold(
          backgroundColor: colorScheme.surfaceContainerLowest,
          appBar: MechanixAppBar.small(
            automaticallyImplyLeading: false,
            backgroundColor: Colors.transparent,
            title: Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            actions: const [],
          ),

          body: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MechanixList(
                    children: [
                      _LocationTile(
                        key: const ValueKey('location_on_this_device'),
                        icon: FileIcons.comet,
                        label: l10n.onThisDevice,
                        onTap: () => onTap(context, homeDir, l10n.onThisDevice),
                      ),
                      _LocationTile(
                        key: const ValueKey('location_recents'),
                        icon: FileIcons.recent,
                        label: l10n.recent,
                        onTap: () => onTap(context, recentDir, l10n.recent),
                      ),
                      _LocationTile(
                        key: const ValueKey('location_downloads'),
                        icon: FileIcons.downloads,
                        label: l10n.downloads,
                        onTap:
                            () => onTap(context, downloadsDir, l10n.downloads),
                      ),
                      _LocationTile(
                        key: const ValueKey('location_documents'),
                        icon: FileIcons.homeDocuments,
                        label: l10n.documents,
                        onTap:
                            () => onTap(context, documentsDir, l10n.documents),
                      ),
                      _LocationTile(
                        key: const ValueKey('location_music'),
                        icon: FileIcons.audio,
                        label: l10n.music,
                        onTap:
                            () => onTap(context, AppPaths.musicDir, l10n.music),
                      ),
                      _LocationTile(
                        key: const ValueKey('location_videos'),
                        icon: FileIcons.videos,
                        label: l10n.videos,
                        onTap:
                            () =>
                                onTap(context, AppPaths.videosDir, l10n.videos),
                      ),
                    ],
                  ),

                  /// Mounted USB drives and connected phones
                  if (_drives.isNotEmpty) ...[
                    const _SectionDivider(),
                    MechanixList(
                      children: [
                        for (final drive in _drives)
                          _LocationTile(
                            key: ValueKey('location_drive_${drive.id}'),
                            icon:
                                drive.kind == DriveKind.phone
                                    ? FileIcons.mobile
                                    : FileIcons.hardDrive,
                            iconColor: colorScheme.primary,
                            label: _driveLabel(l10n, drive),
                            supportingText: _driveText(l10n, drive),
                            actions: [
                              if (drive.volume != null)
                                MechanixIconButton.standard(
                                  key: ValueKey('eject_${drive.id}'),
                                  type: IconButtonType.rounded,
                                  icon: const Icon(Icons.eject),
                                  onPressed: () => _ejectDrive(drive),
                                ),
                            ],
                            onTap: () => _openDrive(drive),
                          ),
                      ],
                    ),
                  ],

                  const _SectionDivider(),

                  MechanixList(
                    children: [
                      // Follows items trashed, restored or deleted anywhere.
                      BlocSelector<
                        TrashBloc,
                        TrashState,
                        ({int count, int? size})
                      >(
                        selector:
                            (state) =>
                                (count: state.entries.length, size: state.size),
                        builder:
                            (context, trash) => _LocationTile(
                              key: const ValueKey('location_trash'),
                              icon: FileIcons.trash,
                              label: l10n.trash,
                              supportingText: _trashText(l10n, trash.count, trash.size),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const TrashPage(),
                                  ),
                                );
                                // Restoring may have changed a drive.
                                _refreshDrives(force: true);
                              },
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Phone: its name. USB: "USB drive", or its name if several.
  String _driveLabel(AppLocalizations l10n, RemovableDrive drive) {
    if (drive.kind == DriveKind.phone) return drive.name;
    final usbCount = _drives.where((d) => d.kind == DriveKind.usb).length;
    return usbCount == 1 ? l10n.usbDrive : drive.name;
  }

  /// "96 items · 14.2 GB", "Not mounted", or a hint for a phone that
  /// shares nothing.
  String? _driveText(AppLocalizations l10n, RemovableDrive drive) {
    if (!drive.isMounted) {
      return _mountFailures.containsKey(drive.id)
          ? l10n.cantBeOpened
          : l10n.notMounted;
    }
    final stats = _driveStats[drive.id];
    if (drive.kind == DriveKind.phone && stats?.itemCount == 0) {
      return l10n.phoneNotSharing;
    }
    return _statsText(l10n, stats);
  }

  /// "5 items · 56 MB", or nothing until the stats are loaded.
  String? _statsText(AppLocalizations l10n, LocationStats? stats) {
    if (stats == null) return null;
    return l10n.itemCountWithSize(
      stats.itemCount,
      formatBytesDecimal(stats.bytes),
    );
  }

  /// "5 items · 56 MB", or nothing until the size is known.
  String? _trashText(AppLocalizations l10n, int count, int? size) {
    if (size == null) return null;
    return l10n.itemCountWithSize(count, formatBytesDecimal(size));
  }

  /// Opens [path] in the explorer, creating it if missing.
  Future<void> _openLocation(String path) async {
    final dir = AppFileSystem.instance.directory(path);
    if (!await dir.exists()) {
      try {
        await dir.create(recursive: true);
      } catch (_) {
        // Opening it shows the error instead.
      }
    }
    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FileExplorerPage(startPath: path)),
    );
    _refreshDrives(force: true);
  }

  void onTap(BuildContext context, String path, String title) {
    if (path == recentDir) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const RecentFilesExplorerPage()),
      );
    } else {
      _openLocation(path);
    }
  }
}

List<FileItem> pathToSegments(String fullPath) {
  // Remove leading/trailing slashes, then split
  final segments =
      fullPath.split('/').where((segment) => segment.isNotEmpty).toList();

  return segments.map((name) {
    return FileItem(name: name, type: 'dir', children: null);
  }).toList();
}

/// A row of the Locations page.
class _LocationTile extends StatelessWidget {
  final String icon;
  final Color? iconColor;
  final String label;
  final String? supportingText;
  final VoidCallback onTap;

  /// Buttons shown before the chevron, such as eject.
  final List<Widget> actions;

  const _LocationTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
    this.supportingText,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return MechanixListTile(
      minHeight: 56,
      gap: 16,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leadingWidgets: [
        ImageIcon(
          AssetImage(icon),
          size: 24,
          color: iconColor ?? colorScheme.onPrimary,
        ),
      ],
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(
          color: colorScheme.onSurface,
        ),
      ),
      supportingText: supportingText,
      supportingTextColor: colorScheme.onSurfaceVariant,
      trailingWidgets: [
        ...actions,
        Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
      ],
      onTap: onTap,
    );
  }
}

/// The line between the location groups.
class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) {
    return const MechanixDivider(space: 1, indent: 20, endIndent: 20);
  }
}
