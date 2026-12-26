import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/presentation/media_controls.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:mechanix_files/features/previews/presentation/preview_failure.dart';
import 'package:video_player/video_player.dart';

/// Video player. Starts playing full screen; a tap shows the top bar and
/// controls.
class VideoPreview extends StatefulWidget {
  final BuildContext rootContext;
  final String filePath;
  final FileExplorerPageState? state;

  const VideoPreview({
    super.key,
    required this.filePath,
    required this.rootContext,
    this.state,
  });

  @override
  State<VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<VideoPreview> {
  static const _skip = Duration(seconds: 10);

  late final VideoPlayerController _controller = VideoPlayerController.file(
    File(widget.filePath),
  );

  // Screen state; rebuilt only when it changes.
  bool _initialized = false;
  bool _hasError = false;
  bool _isPlaying = false;
  bool _isMuted = false;

  /// App bar and controls, toggled by a tap.
  bool _showControls = false;
  Duration _duration = Duration.zero;

  /// Position and drag position: notifiers, so only the progress bar
  /// rebuilds (~10×/s).
  final _position = ValueNotifier<Duration>(Duration.zero);
  final _dragPosition = ValueNotifier<Duration?>(null);
  late final _progress = Listenable.merge([_position, _dragPosition]);

  /// Target of the running seek; player updates are ignored until it lands.
  Duration? _seekTarget;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      await _controller.setLooping(false);
      _controller.addListener(_onPlayerUpdate);
      setState(() {
        _initialized = true;
        _duration = _controller.value.duration;
      });
      await _controller.play();
    } catch (_) {
      if (!mounted) return;
      setState(() => _hasError = true);
      reportDamaged(context);
    }
  }

  /// Player updates (~10×/s): position to its notifier; rebuild only when
  /// playing, length or error change.
  void _onPlayerUpdate() {
    if (!mounted) return;
    final value = _controller.value;
    if (value.hasError) {
      if (!_hasError) {
        setState(() => _hasError = true);
        reportDamaged(context);
      }
      return;
    }
    if (_seekTarget == null) _position.value = value.position;
    if (value.isPlaying != _isPlaying || value.duration != _duration) {
      setState(() {
        _isPlaying = value.isPlaying;
        _duration = value.duration;
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onPlayerUpdate);
    _controller.dispose();
    _position.dispose();
    _dragPosition.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (!_initialized || _hasError) return;
    final value = _controller.value;
    if (value.isPlaying) {
      await _controller.pause();
      return;
    }
    // Finished: restart.
    if (value.duration > Duration.zero && value.position >= value.duration) {
      await _seekTo(Duration.zero);
    }
    await _controller.play();
  }

  Future<void> _skipBy(Duration delta) =>
      _seekTo((_seekTarget ?? _position.value) + delta);

  /// Seeks to [target] (clamped) and shows it at once.
  Future<void> _seekTo(Duration target) async {
    if (!_initialized || _hasError) return;
    if (target < Duration.zero) target = Duration.zero;
    if (_duration > Duration.zero && target > _duration) target = _duration;

    _seekTarget = target;
    _position.value = target;
    try {
      await _controller.seekTo(target);
    } catch (_) {
      // Updates resume below either way.
    }
    // Only the latest seek clears the target.
    if (_seekTarget == target) _seekTarget = null;
  }

  Future<void> _toggleMute() async {
    setState(() => _isMuted = !_isMuted);
    await _controller.setVolume(_isMuted ? 0 : 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ready = _initialized && !_hasError;
    // Keep the bar while loading or on error, for Back.
    final showBars = _showControls || !ready;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      extendBodyBehindAppBar: true,
      appBar:
          showBars
              ? buildPreviewAppBar(
                context: context,
                path: widget.filePath,
                state: widget.state,
                rootContext: widget.rootContext,
              )
              : null,
      body:
          _hasError
              ? Center(
                child: Text(
                  AppLocalizations.of(context)!.cantPlayVideo,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              )
              : !_initialized
              ? const Center(child: CircularProgressIndicator())
              : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _showControls = !_showControls),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Own layer for the per-frame texture.
                    RepaintBoundary(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: _controller.value.aspectRatio,
                          child: VideoPlayer(_controller),
                        ),
                      ),
                    ),

                    /// Dims the video behind the controls
                    AnimatedOpacity(
                      opacity: _showControls ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: ColoredBox(
                        color: colorScheme.scrim.withValues(
                          alpha: mediaScrimAlpha,
                        ),
                      ),
                    ),

                    if (_showControls) ...[
                      Center(
                        child: MediaTransportControls(
                          keyPrefix: 'video',
                          isPlaying: _isPlaying,
                          onBack: () => _skipBy(-_skip),
                          onPlayPause: _togglePlay,
                          onForward: () => _skipBy(_skip),
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        // Own layer: repaints don't spread.
                        child: RepaintBoundary(
                          child: ListenableBuilder(
                            listenable: _progress,
                            builder:
                                (context, _) => MediaProgressBar(
                                  keyPrefix: 'video',
                                  position:
                                      _dragPosition.value ?? _position.value,
                                  duration: _duration,
                                  isMuted: _isMuted,
                                  onDrag:
                                      (target) => _dragPosition.value = target,
                                  onSeek: (target) {
                                    _dragPosition.value = null;
                                    _seekTo(target);
                                  },
                                  onToggleMute: _toggleMute,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
    );
  }
}
