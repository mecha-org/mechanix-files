import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/features/files_explorer/presentation/file_explorer.dart';
import 'package:mechanix_files/features/previews/data/audio_artwork.dart';
import 'package:mechanix_files/features/previews/presentation/preview_action_bar.dart';
import 'package:widgets/widgets.dart';

/// Audio player over the artwork (or a music note). Starts playing on open
/// with the top bar, back 10 s / play-pause / forward 10 s, and the progress
/// slider with time and mute shown; a tap hides or shows them.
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

  /// Playback position and, while dragging the slider, where it is before
  /// seeking. Notifiers, not state: they change several times a second, and
  /// only the progress bar listens, so the rest of the screen isn't rebuilt.
  final _position = ValueNotifier<Duration>(Duration.zero);
  final _dragPosition = ValueNotifier<Duration?>(null);
  late final _progress = Listenable.merge([_position, _dragPosition]);

  Duration _duration = Duration.zero;
  PlayerState _playerState = PlayerState.stopped;

  /// App bar and controls: shown at first, toggled by a tap.
  bool _showControls = true;
  bool _isMuted = false;
  bool _hasError = false;
  Uint8List? _artwork;

  /// Where a seek is going while it runs. Position events still report the
  /// old place until it lands, so they're ignored meanwhile and the next
  /// ±10 s counts from here.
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
    // The default updater polls the position every frame, keeping the
    // engine drawing at 60 fps while playing; 4 updates a second are enough
    // for a seconds counter and the slider.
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
      // Some backends send no duration event until later.
      await _knownDuration();
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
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
      // Finished: start again from the beginning.
      await _player.seek(Duration.zero);
      await _player.resume();
    } else {
      await _player.resume();
    }
  }

  /// The track length; asks the player if no duration event came yet
  /// (some backends only send it after playback starts).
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

  /// Seeks to [target] (kept within the track) and shows it right away.
  Future<void> _seekTo(Duration target) async {
    if (_hasError) return;
    // Show the target at once, before any await, so the slider and time
    // don't flick back to the old position (e.g. right after a drag).
    _showSeekTarget(_clampToTrack(target, _duration));
    // A previous seek's timeout mustn't end this one while it waits below.
    _seekTimeout?.cancel();

    final duration = await _knownDuration();
    target = _clampToTrack(target, duration);
    if (!mounted) return;
    if (target != _seekTarget) _showSeekTarget(target);

    // In case the backend never reports the seek as done; started only now
    // so it times the seek itself, not the wait for the duration.
    _seekTimeout?.cancel();
    _seekTimeout = Timer(const Duration(seconds: 1), _seekDone);

    try {
      await _player.seek(target);
    } catch (_) {
      _seekDone();
    }
  }

  /// Shows [target] as the position; position events are ignored until the
  /// seek is done.
  void _showSeekTarget(Duration target) {
    _seekTarget = target;
    _position.value = target;
  }

  /// [target] kept within 0 and [duration] (if known).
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
    // Always shown when the file can't play, so Back is reachable.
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
                // Decode at about the screen size, not the stored cover size
                // (often 1000–3000 px). The longer side, as `cover` scales
                // the picture to fill the screen; never upscaled.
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
                color: colorScheme.scrim.withValues(alpha: 0.84),
              ),
            ),

            if (controlsVisible) ...[
              Center(
                child: _Controls(
                  isPlaying: _isPlaying,
                  onBack: () => _skipBy(-_skip),
                  onPlayPause: _togglePlay,
                  onForward: () => _skipBy(_skip),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                // Own layer: its frequent repaints don't redraw the artwork
                // and scrim behind it.
                child: RepaintBoundary(
                  child: ListenableBuilder(
                    listenable: _progress,
                    builder:
                        (context, _) => _ProgressBar(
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

  /// The screen's longer side in physical pixels: the width to decode the
  /// artwork at.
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

/// Back 10 s, play/pause and forward 10 s.
class _Controls extends StatelessWidget {
  final bool isPlaying;
  final VoidCallback onBack;
  final VoidCallback onPlayPause;
  final VoidCallback onForward;

  const _Controls({
    required this.isPlaying,
    required this.onBack,
    required this.onPlayPause,
    required this.onForward,
  });

  static const double _iconSize = 24;
  static const double _gap = 40;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onPrimary;

    Widget icon(String asset) =>
        ImageIcon(AssetImage(asset), size: _iconSize, color: color);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MechanixIconButton.standard(
          key: const ValueKey('audio_back_10'),
          type: IconButtonType.rounded,
          icon: icon(FileIcons.backward),
          onPressed: onBack,
        ),
        const SizedBox(width: _gap),
        MechanixIconButton.standard(
          key: const ValueKey('audio_play_pause'),
          type: IconButtonType.rounded,
          icon: icon(isPlaying ? FileIcons.pause : FileIcons.play),
          onPressed: onPlayPause,
        ),
        const SizedBox(width: _gap),
        MechanixIconButton.standard(
          key: const ValueKey('audio_forward_10'),
          type: IconButtonType.rounded,
          icon: icon(FileIcons.forward),
          onPressed: onForward,
        ),
      ],
    );
  }
}

/// Progress slider (drag or tap to seek), then "0:42 / 1:58" and mute.
class _ProgressBar extends StatelessWidget {
  final Duration position;
  final Duration duration;
  final bool isMuted;

  /// While dragging, the position under the finger.
  final ValueChanged<Duration> onDrag;

  /// Where a drag or tap ended.
  final ValueChanged<Duration> onSeek;
  final VoidCallback onToggleMute;

  const _ProgressBar({
    required this.position,
    required this.duration,
    required this.isMuted,
    required this.onDrag,
    required this.onSeek,
    required this.onToggleMute,
  });

  static const double _muteIconSize = 20;

  static String _format(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      final m = minutes.remainder(60).toString().padLeft(2, '0');
      return '${d.inHours}:$m:$seconds';
    }
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final totalMs = duration.inMilliseconds.toDouble();
    final canSeek = totalMs > 0;

    Duration at(double ms) => Duration(milliseconds: ms.round());

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: MechanixSlider(
                key: const ValueKey('audio_progress'),
                size: MechanixSliderSize.xSmall,
                showValueLabel: false,
                min: 0,
                // Disabled until the length is known (max must exceed min).
                max: canSeek ? totalMs : 1,
                value:
                    canSeek
                        ? position.inMilliseconds
                            .toDouble()
                            .clamp(0.0, totalMs)
                            .toDouble()
                        : 0,
                onChanged: canSeek ? (ms) => onDrag(at(ms)) : null,
                onChangeEnd: canSeek ? (ms) => onSeek(at(ms)) : null,
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${_format(position)} / ${_format(duration)}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                // xSmall keeps the row as tall as the slider, so the time
                // sits close under the bar as in the design.
                MechanixIconButton.standard(
                  key: const ValueKey('audio_mute'),
                  type: IconButtonType.rounded,
                  size: IconButtonSize.xSmall,
                  icon: ImageIcon(
                    AssetImage(
                      isMuted ? FileIcons.volumeMute : FileIcons.volume,
                    ),
                    size: _muteIconSize,
                    color: colorScheme.onSurface,
                  ),
                  onPressed: onToggleMute,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
