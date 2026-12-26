import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/core/utils/snackbar.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/data/image_edit.dart';
import 'package:mechanix_files/features/previews/presentation/crop_frame.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:mechanix_files/features/previews/presentation/preview_failure.dart';
import 'package:path/path.dart' as p;
import 'package:photo_view/photo_view.dart';
import 'package:widgets/widgets.dart';

/// Full-screen image viewer. Tapping the image shows or hides the bars.
///
/// JPEG, PNG, BMP and WebP images can be cropped and rotated; ✓ saves the
/// result as a new copy next to the original and opens it.
class ImagePreview extends StatefulWidget {
  final String imagePath;
  final FileExplorerPageState? state;

  const ImagePreview({super.key, required this.imagePath, this.state});

  @override
  State<ImagePreview> createState() => _ImagePreviewState();
}

enum _EditMode { none, crop, rotate }

class _ImagePreviewState extends State<ImagePreview> {
  /// How far the crop frame starts inside the image's edges, so its
  /// handles are easy to grab.
  static const double _cropInset = 16;

  Uint8List? _bytes;
  Size? _imageSize;

  /// What's displayed: the image decoded at screen size.
  ImageProvider? _provider;
  bool _loaded = false;

  /// Bars start hidden so the whole image shows; a tap shows them.
  bool _showBars = false;
  _EditMode _mode = _EditMode.none;

  /// Crop as fractions of the image; set when the crop view is first laid
  /// out, from [_cropInset]. [_cropStart] is that starting frame.
  Rect? _crop;
  Rect? _cropStart;
  int _turns = 0;
  bool _saving = false;

  /// Whether there's an image to show. Raster images Flutter can't decode
  /// (e.g. HEIC data, or a damaged file) count as not showable.
  bool get _canShow => _bytes != null && (_isSvg || _imageSize != null);

  bool get _isSvg => widget.imagePath.toLowerCase().endsWith('.svg');
  bool get _canEdit =>
      !_isSvg && _imageSize != null && isEditableImage(widget.imagePath);

  bool get _hasChanges => switch (_mode) {
    _EditMode.crop => _crop != null && _crop != _cropStart,
    _EditMode.rotate => _turns % 4 != 0,
    _EditMode.none => false,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Uint8List? bytes;
    ImageProvider? provider;
    Size? size;
    try {
      final file = AppFileSystem.instance.file(widget.imagePath);
      if (await file.exists() && await file.length() > 0) {
        bytes = await file.readAsBytes();
        if (!_isSvg) {
          provider = _displayProvider(bytes);
          size = await _resolveSize(provider);
        }
      }
    } catch (_) {
      // Read or decode failed.
      if (mounted) reportDamaged(context);
      return;
    }
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _provider = provider;
      _imageSize = size;
      _loaded = true;
    });
    // Has content but can't be decoded; an empty file stays as "empty".
    if (!_canShow && bytes != null) reportDamaged(context);
  }

  /// [bytes] decoded at no more than twice the screen's longest side, so a
  /// large photo doesn't decode at full resolution (memory and time). Edits
  /// still use the original [bytes].
  static ImageProvider _displayProvider(Uint8List bytes) {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    final screen = views.isEmpty ? 0.0 : views.first.physicalSize.longestSide;
    final maxSide = (screen * 2).clamp(1024.0, 4096.0).round();
    return ResizeImage(
      MemoryImage(bytes),
      width: maxSide,
      height: maxSide,
      policy: ResizeImagePolicy.fit,
      allowUpscaling: false,
    );
  }

  /// Decodes [provider] once (the result is cached for display) and gives
  /// its size as shown, after EXIF orientation, or null if it can't be
  /// decoded. Only the aspect ratio is used.
  static Future<Size?> _resolveSize(ImageProvider provider) {
    final completer = Completer<Size?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) {
          completer.complete(
            Size(info.image.width.toDouble(), info.image.height.toDouble()),
          );
        }
        stream.removeListener(listener);
      },
      // Handled here, so a bad file doesn't log an exception.
      onError: (error, stackTrace) {
        if (!completer.isCompleted) completer.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  void _startEdit(_EditMode mode) {
    setState(() {
      _mode = mode;
      _crop = null;
      _cropStart = null;
      // Rotate starts with one turn, as in the design.
      _turns = mode == _EditMode.rotate ? 1 : 0;
    });
  }

  void _endEdit() => setState(() {
    _mode = _EditMode.none;
    _crop = null;
    _cropStart = null;
    _turns = 0;
  });

  /// X or Back while editing: asks first if something changed.
  Future<void> _closeEdit() async {
    if (_saving) return;
    if (!_hasChanges) {
      _endEdit();
      return;
    }
    final discard = await showDiscardChangesSheet(context);
    if (discard == true && mounted) _endEdit();
  }

  /// ✓: saves the edit as a new copy and opens it.
  Future<void> _applyEdit() async {
    final bytes = _bytes;
    if (_saving || bytes == null) return;
    if (!_hasChanges) {
      _endEdit();
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final crop =
        _mode == _EditMode.crop
            ? _crop ?? const Rect.fromLTRB(0, 0, 1, 1)
            : const Rect.fromLTRB(0, 0, 1, 1);
    final edit = ImageEdit(
      left: crop.left,
      top: crop.top,
      right: crop.right,
      bottom: crop.bottom,
      quarterTurns: _mode == _EditMode.rotate ? _turns : 0,
    );

    setState(() => _saving = true);
    final String target;
    try {
      final fs = AppFileSystem.instance;
      target = editedCopyPath(fs, widget.imagePath);
      final edited = await editImageInBackground(
        bytes,
        editedExtension(widget.imagePath),
        edit,
      );
      await fs.file(target).writeAsBytes(edited, flush: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackbar(context, l10n.imageEditFailed);
      return;
    }
    if (!mounted) return;

    // Saved. Show it in the folder behind, then open it here. The snackbar
    // goes on the screen's overlay, so it stays when this route is replaced.
    widget.state?.controller.reload();
    showAppSnackbar(context, l10n.savedAs(p.basename(target)));
    unawaited(
      openPreview(
        context,
        target,
        (_) => ImagePreview(imagePath: target, state: widget.state),
        replace: true,
      ),
    );
  }

  void _onToolPressed(_EditMode tool) {
    if (_mode == _EditMode.none) {
      _startEdit(tool);
    } else if (_mode == _EditMode.rotate && tool == _EditMode.rotate) {
      // Each tap turns another 90°.
      setState(() => _turns = (_turns + 1) % 4);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final editing = _mode != _EditMode.none;
    // Always shown while editing, or when there's no image to tap.
    final barsVisible = editing || _showBars || (_loaded && !_canShow);

    return PopScope(
      canPop: !editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeEdit();
      },
      child: Scaffold(
        backgroundColor: colorScheme.surfaceContainerLowest,
        extendBodyBehindAppBar: true,
        extendBody: true,
        appBar:
            !barsVisible
                ? null
                : editing
                ? _buildEditAppBar(context)
                : buildPreviewAppBar(
                  context: context,
                  path: widget.imagePath,
                  state: widget.state,
                  rootContext: context,
                  backgroundColor: colorScheme.surfaceContainer,
                ),
        bottomNavigationBar:
            barsVisible && _canEdit ? _buildToolBar(context) : null,
        body: _buildBody(context),
      ),
    );
  }

  PreferredSizeWidget _buildEditAppBar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return MechanixAppBar.small(
      automaticallyImplyLeading: false,
      backgroundColor: colorScheme.surfaceContainer,
      leading: MechanixIconButton.standard(
        key: const ValueKey('image_edit_close'),
        icon: ImageIcon(
          const AssetImage(FileIcons.close),
          color: colorScheme.onSurface,
        ),
        onPressed: _closeEdit,
      ),
      title: Text(
        _mode == _EditMode.crop ? l10n.crop : l10n.rotate,
        style: theme.textTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
        ),
      ),
      actions: [
        if (_saving)
          const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else
          MechanixIconButton.standard(
            key: const ValueKey('image_edit_apply'),
            icon: ImageIcon(
              const AssetImage(FileIcons.check),
              color: colorScheme.onSurface,
            ),
            onPressed: _applyEdit,
          ),
      ],
    );
  }

  /// Crop and rotate. While editing, only the open tool is enabled.
  Widget _buildToolBar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    Widget tool(_EditMode mode, String icon, String key) {
      final enabled = !_saving && (_mode == _EditMode.none || _mode == mode);
      return MechanixIconButton.standard(
        key: ValueKey(key),
        type: IconButtonType.rounded,
        icon: ImageIcon(
          AssetImage(icon),
          color:
              enabled
                  ? colorScheme.onSurface
                  : colorScheme.onSurface.withValues(alpha: 0.38),
        ),
        onPressed: enabled ? () => _onToolPressed(mode) : null,
      );
    }

    return Container(
      color: colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              tool(_EditMode.crop, FileIcons.crop, 'image_tool_crop'),
              tool(_EditMode.rotate, FileIcons.rotate, 'image_tool_rotate'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bytes = _bytes;

    if (!_loaded) return const SizedBox.shrink();
    if (bytes == null) {
      return Center(
        child: Text(
          AppLocalizations.of(context)!.imageFileEmpty,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    // Decoding failed: a message, not PhotoView's error and log noise.
    if (!_canShow) {
      return Center(
        child: Text(
          AppLocalizations.of(context)!.cantShowImage,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    final image = _provider ?? MemoryImage(bytes);
    switch (_mode) {
      case _EditMode.crop:
        // As large as fits between the bars, so the frame is never under
        // them; the frame starts slightly inside the image.
        return SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final shown =
                  applyBoxFit(
                    BoxFit.contain,
                    _imageSize!,
                    constraints.biggest,
                  ).destination;
              if (_cropStart == null && !shown.isEmpty) {
                final dx = (_cropInset / shown.width).clamp(0.0, 0.1);
                final dy = (_cropInset / shown.height).clamp(0.0, 0.1);
                _cropStart = Rect.fromLTRB(dx, dy, 1 - dx, 1 - dy);
                _crop = _cropStart;
              }
              return CropFrame(
                image: image,
                imageSize: _imageSize!,
                rect: _crop ?? const Rect.fromLTRB(0, 0, 1, 1),
                onChanged: (rect) => setState(() => _crop = rect),
              );
            },
          ),
        );
      case _EditMode.rotate:
        return SafeArea(
          child: Center(
            child: RotatedBox(
              quarterTurns: _turns,
              child: Image(image: image, fit: BoxFit.contain),
            ),
          ),
        );
      case _EditMode.none:
        final background = BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
        );
        void toggleBars() => setState(() => _showBars = !_showBars);

        if (_isSvg) {
          return GestureDetector(
            onTap: toggleBars,
            child: PhotoView.customChild(
              backgroundDecoration: background,
              minScale: PhotoViewComputedScale.contained,
              maxScale: PhotoViewComputedScale.covered * 2,
              child: SvgPicture.memory(
                bytes,
                fit: BoxFit.contain,
                placeholderBuilder: (_) => const CircularProgressIndicator(),
              ),
            ),
          );
        }
        return PhotoView(
          imageProvider: image,
          backgroundDecoration: background,
          minScale: PhotoViewComputedScale.contained,
          maxScale: PhotoViewComputedScale.covered * 2,
          onTapUp: (context, details, value) => toggleBars(),
        );
    }
  }
}

/// "Discard changes?" with Keep editing and Discard; true to discard.
Future<bool?> showDiscardChangesSheet(BuildContext context) {
  return MechanixBottomSheet.showModal<bool>(
    context: context,
    showDragHandle: true,
    isDismissible: false,
    enableDrag: false,
    builder: (sheetContext) {
      final l10n = AppLocalizations.of(sheetContext)!;
      final theme = Theme.of(sheetContext);
      final colorScheme = theme.colorScheme;

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.discardChangesTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.discardChangesMessage,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSecondaryFixedVariant,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: MechanixButton.outline(
                      key: const ValueKey('discard_keep_editing'),
                      size: ButtonSize.medium,
                      label: l10n.keepEditing.toUpperCase(),
                      widthSizing: ButtonLayoutSizing.fill,
                      onPressed: () => Navigator.pop(sheetContext, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MechanixButton.filled(
                      key: const ValueKey('discard_confirm'),
                      size: ButtonSize.medium,
                      label: l10n.discard.toUpperCase(),
                      widthSizing: ButtonLayoutSizing.fill,
                      backgroundColor: colorScheme.surfaceContainerHigh,
                      foregroundColor: colorScheme.error,
                      onPressed: () => Navigator.pop(sheetContext, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
