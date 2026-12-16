import 'package:flutter/material.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:widgets/widgets.dart';

/// Scrim opacity behind the media controls.
const double mediaScrimAlpha = 0.84;

/// Back 10 s, play/pause, forward 10 s. Keys: `<keyPrefix>_back_10`,
/// `_play_pause`, `_forward_10`.
class MediaTransportControls extends StatelessWidget {
  final String keyPrefix;
  final bool isPlaying;
  final VoidCallback onBack;
  final VoidCallback onPlayPause;
  final VoidCallback onForward;

  const MediaTransportControls({
    super.key,
    required this.keyPrefix,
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
          key: ValueKey('${keyPrefix}_back_10'),
          type: IconButtonType.rounded,
          icon: icon(FileIcons.backward),
          onPressed: onBack,
        ),
        const SizedBox(width: _gap),
        MechanixIconButton.standard(
          key: ValueKey('${keyPrefix}_play_pause'),
          type: IconButtonType.rounded,
          icon: icon(isPlaying ? FileIcons.pause : FileIcons.play),
          onPressed: onPlayPause,
        ),
        const SizedBox(width: _gap),
        MechanixIconButton.standard(
          key: ValueKey('${keyPrefix}_forward_10'),
          type: IconButtonType.rounded,
          icon: icon(FileIcons.forward),
          onPressed: onForward,
        ),
      ],
    );
  }
}

/// Seek slider, "0:42 / 1:58" and mute. Keys: `<keyPrefix>_progress`,
/// `_mute`.
class MediaProgressBar extends StatelessWidget {
  final String keyPrefix;
  final Duration position;
  final Duration duration;
  final bool isMuted;

  /// Position while dragging.
  final ValueChanged<Duration> onDrag;

  /// Where a drag or tap ended; seek there.
  final ValueChanged<Duration> onSeek;
  final VoidCallback onToggleMute;

  const MediaProgressBar({
    super.key,
    required this.keyPrefix,
    required this.position,
    required this.duration,
    required this.isMuted,
    required this.onDrag,
    required this.onSeek,
    required this.onToggleMute,
  });

  static const double _muteIconSize = 20;

  static String format(Duration d) {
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
                key: ValueKey('${keyPrefix}_progress'),
                size: MechanixSliderSize.xSmall,
                showValueLabel: false,
                min: 0,
                // Disabled until the length is known.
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
                    '${format(position)} / ${format(duration)}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                // xSmall: keeps the time close under the slider.
                MechanixIconButton.standard(
                  key: ValueKey('${keyPrefix}_mute'),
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
