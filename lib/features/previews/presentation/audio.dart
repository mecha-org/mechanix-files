import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/data/audio_artwork.dart';
import 'package:mechanix_files/features/previews/presentation/media_controls.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:mechanix_files/features/previews/presentation/preview_failure.dart';

/// Audio player over the artwork (or a music note). Starts playing with the
/// top bar and controls shown; a tap toggles them.
class AudioPreview extends StatefulWidget {
  final String filePath;
  final FileExplorerPageState? state;

  const AudioPreview({super.key, required this.filePath, this.state});

  @override
  State<AudioPreview> createState() => _AudioPreviewState();
}

class _AudioPreviewState extends State<AudioPreview> {
  static const _skip = Duration(seconds: 10);

  final AudioPlayer _player = AudioPlayer();

  /// Position and drag position: notifiers, so only the progress bar
  /// rebuilds.
  final _position = ValueNotifier<Duration>(Duration.zero);
  final _dragPosition = ValueNotifier<Duration?>(null);
  late final _progress = Listenable.merge([_position, _dragPosition]);

  Duration _duration = Duration.zero;
  PlayerState _playerState = PlayerState.stopped;

  /// App bar and controls, toggled by a tap.
  bool _showControls = true;
  bool _isMuted = false;
  bool _hasError = false;
  Uint8List? _artwork;

  /// Target of the running seek; position events are ignored until it lands.
  Duration? _seekTarget;
  Timer? _seekTimeout;

  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _stateSub;
  StreamSubscription? _seekSub;

  bool get _isPlaying => _playerState == PlayerState.playing;

  @override
  void initState() {
    super.initState();
    _initAudio();
    _loadArtwork();
  }

  Future<void> _initAudio() async {
    // Default updater polls every frame (60 fps); 4×/s is enough.
    _player.positionUpdater = TimerPositionUpdater(
      getPosition: _player.getCurrentPosition,
      interval: const Duration(milliseconds: 250),
    );
    _durSub = _player.onDurationChanged.listen((d) {
      if (mounted) setState(() => _duration = d);
    });
    _posSub = _player.onPositionChanged.listen((p) {
      if (!mounted || _seekTarget != null) return;
      _position.value = p;
    });
    _seekSub = _player.onSeekComplete.listen((_) => _seekDone());
    _stateSub = _player.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      setState(() => _playerState = s);
      if (s == PlayerState.completed) _position.value = _duration;
    });

    try {
      await _player.setSource(DeviceFileSource(widget.filePath));
      await _player.resume();
      // Some backends send the duration late.
      await _knownDuration();
    } catch (_) {
      if (!mounted) return;
      setState(() => _hasError = true);
      reportDamaged(context);
    }
  }

  Future<void> _loadArtwork() async {
    final artwork = await readEmbeddedArtwork(
      AppFileSystem.instance.file(widget.filePath),
    );
    if (mounted && artwork != null) setState(() => _artwork = artwork);
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _seekSub?.cancel();
    _seekTimeout?.cancel();
    _player.dispose();
    _position.dispose();
    _dragPosition.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_hasError) return;
    if (_isPlaying) {
      await _player.pause();
    } else if (_playerState == PlayerState.completed ||
        _playerState == PlayerState.stopped) {
      // Finished: restart.
      await _player.seek(Duration.zero);
      await _player.resume();
    } else {
      await _player.resume();
    }
  }

  /// Track length; asks the player if no duration event came yet.
  Future<Duration> _knownDuration() async {
    if (_duration > Duration.zero) return _duration;
    final duration = await _player.getDuration();
    if (duration != null && duration > Duration.zero && mounted) {
      setState(() => _duration = duration);
      return duration;
    }
    return _duration;
  }

  Future<void> _skipBy(Duration delta) async {
    if (_hasError) return;
    final from = _seekTarget ?? _position.value;
    await _seekTo(from + delta);
  }

  /// Seeks to [target] (clamped) and shows it at once.
  Future<void> _seekTo(Duration target) async {
    if (_hasError) return;
    // Show it before any await, so the slider doesn't jump back.
    _showSeekTarget(_clampToTrack(target, _duration));
    // Stop an earlier seek's timeout ending this one.
    _seekTimeout?.cancel();

    final duration = await _knownDuration();
    target = _clampToTrack(target, duration);
    if (!mounted) return;
    if (target != _seekTarget) _showSeekTarget(target);

    // In case the seek is never reported done; times the seek only.
    _seekTimeout?.cancel();
    _seekTimeout = Timer(const Duration(seconds: 1), _seekDone);

    try {
      await _player.seek(target);
    } catch (_) {
      _seekDone();
    }
  }

  /// Shows [target]; position events are ignored until the seek is done.
  void _showSeekTarget(Duration target) {
    _seekTarget = target;
    _position.value = target;
  }

  /// [target] clamped to 0…[duration] (if known).
  static Duration _clampToTrack(Duration target, Duration duration) {
    if (target < Duration.zero) return Duration.zero;
    if (duration > Duration.zero && target > duration) return duration;
    return target;
  }

  void _seekDone() {
    _seekTimeout?.cancel();
    _seekTimeout = null;
    _seekTarget = null;
  }

  Future<void> _toggleMute() async {
    setState(() => _isMuted = !_isMuted);
    await _player.setVolume(_isMuted ? 0 : 1);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // Keep them on error, for Back.
    final controlsVisible = _showControls || _hasError;
    final artwork = _artwork;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainer,
      extendBodyBehindAppBar: true,
      appBar:
          controlsVisible
              ? buildPreviewAppBar(
                context: context,
                path: widget.filePath,
                state: widget.state,
                rootContext: context,
              )
              : null,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          fit: StackFit.expand,
          children: [
            /// Artwork, or a music note
            if (artwork != null)
              Image.memory(
                artwork,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                // Decode at screen size, not the stored size (often
                // 1000–3000 px); never upscaled.
                cacheWidth: _artworkDecodeSize(context),
                errorBuilder:
                    (context, error, stack) => _musicNote(colorScheme),
              )
            else
              _musicNote(colorScheme),

            /// Dims the background behind the controls
            AnimatedOpacity(
              opacity: controlsVisible ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: ColoredBox(
                color: colorScheme.scrim.withValues(alpha: mediaScrimAlpha),
              ),
            ),

            if (controlsVisible) ...[
              Center(
                child: MediaTransportControls(
                  keyPrefix: 'audio',
                  isPlaying: _isPlaying,
                  onBack: () => _skipBy(-_skip),
                  onPlayPause: _togglePlay,
                  onForward: () => _skipBy(_skip),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                // Own layer: repaints don't redraw the artwork.
                child: RepaintBoundary(
                  child: ListenableBuilder(
                    listenable: _progress,
                    builder:
                        (context, _) => MediaProgressBar(
                          keyPrefix: 'audio',
                          position: _dragPosition.value ?? _position.value,
                          duration: _duration,
                          isMuted: _isMuted,
                          onDrag: (target) => _dragPosition.value = target,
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

  /// Screen's longer side in physical pixels.
  static int _artworkDecodeSize(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return (size.longestSide * ratio).round();
  }

  Widget _musicNote(ColorScheme colorScheme) => Center(
    child: ImageIcon(
      const AssetImage(FileIcons.audio),
      size: 32,
      color: colorScheme.onSurface,
    ),
  );
}
