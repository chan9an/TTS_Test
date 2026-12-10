import 'package:material_ui/material_ui.dart';

import '../../core/haptics/haptic_service.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/tabular.dart';
import 'playback_controller.dart';

/// The thumb-zone control panel: progress and status, transport (section,
/// sentence, play), and speed, voice volume and a [trailing] action.
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    super.key,
    required this.controller,
    required this.haptics,
    required this.trailing,
  });

  /// The speed range the selector offers, in 0.25× detents.
  static const double minSpeed = 0.75;
  static const double maxSpeed = 2.5;
  static const double speedStep = 0.25;

  final PlaybackController controller;
  final HapticService haptics;
  final Widget trailing;

  Future<void> _step(bool atBoundary, Future<void> Function() action) async {
    if (atBoundary) {
      await haptics.doublePulse();
      return;
    }
    await haptics.lowTick();
    await action();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: ValueListenableBuilder<PlayerState>(
          valueListenable: controller.state,
          builder: (context, s, _) {
            final document = controller.document;
            final cursor = s.sentenceIndex;
            final last = s.sentenceCount - 1;
            final active = s.status == PlayerStatus.playing || s.status == PlayerStatus.buffering;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text('${cursor + 1} / ${s.sentenceCount}', style: theme.textTheme.labelLarge.tabular),
                      const SizedBox(width: 12),
                      Expanded(child: _StatusLine(state: s)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.keyboard_double_arrow_up),
                        tooltip: 'Previous section',
                        onPressed: s.hasHeadings
                            ? () => _step(document?.previousSectionStart(cursor) == null, controller.previousSection)
                            : null,
                      ),
                      IconButton(
                        icon: const Icon(Icons.skip_previous),
                        iconSize: 32,
                        tooltip: 'Previous sentence',
                        onPressed: () => _step(false, controller.previousSentence),
                      ),
                      _PlayButton(
                        active: active,
                        buffering: s.status == PlayerStatus.buffering,
                        onPressed: () {
                          haptics.click();
                          controller.togglePlay();
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.skip_next),
                        iconSize: 32,
                        tooltip: 'Next sentence',
                        onPressed: () => _step(cursor >= last, controller.nextSentence),
                      ),
                      IconButton(
                        icon: const Icon(Icons.keyboard_double_arrow_down),
                        tooltip: 'Next section',
                        onPressed: s.hasHeadings
                            ? () => _step(document?.nextSectionStart(cursor) == null, controller.nextSection)
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      TextButton.icon(
                        icon: const Icon(Icons.speed),
                        label: Text('${_formatSpeed(s.speed)}×', style: theme.textTheme.labelLarge.tabular),
                        onPressed: () => _showSpeedSheet(context, s.speed),
                      ),
                      Expanded(child: _VolumeSlider(volume: s.volume, controller: controller, haptics: haptics)),
                      trailing,
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showSpeedSheet(BuildContext context, double current) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _SpeedSheet(initial: current, controller: controller, haptics: haptics),
    );
  }
}

String _formatSpeed(double speed) => speed.toStringAsFixed(2);

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.state});

  final PlayerState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (text, color) = switch (state.status) {
      PlayerStatus.buffering => ('Buffering…', theme.colorScheme.primary),
      PlayerStatus.error => (state.errorMessage ?? 'Playback error', theme.colorScheme.error),
      PlayerStatus.ended => ('Finished', theme.colorScheme.onSurfaceVariant),
      _ => ('', theme.colorScheme.onSurfaceVariant),
    };
    return Text(
      text,
      textAlign: TextAlign.end,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelMedium?.copyWith(color: color),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.active, required this.buffering, required this.onPressed});

  static const double size = 72;

  final bool active;
  final bool buffering;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(shape: const CircleBorder(), padding: EdgeInsets.zero),
              child: Icon(active ? Icons.pause : Icons.play_arrow, size: 36, semanticLabel: active ? 'Pause' : 'Play'),
            ),
            if (buffering)
              IgnorePointer(
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Theme.of(context).colorScheme.onPrimary,
                  semanticsLabel: 'Buffering',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VolumeSlider extends StatelessWidget {
  const _VolumeSlider({required this.volume, required this.controller, required this.haptics});

  static const int detents = 10;

  final double volume;
  final PlaybackController controller;
  final HapticService haptics;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(volume == 0 ? Icons.volume_off_outlined : Icons.volume_up_outlined,
            color: Theme.of(context).colorScheme.onSurfaceVariant),
        Expanded(
          child: Slider(
            value: volume,
            divisions: detents,
            semanticFormatterCallback: (v) => 'Voice volume ${(v * 100).round()}%',
            onChanged: (v) {
              if (v == volume) return;
              haptics.lowTick();
              controller.setVolume(v);
            },
          ),
        ),
      ],
    );
  }
}

class _SpeedSheet extends StatefulWidget {
  const _SpeedSheet({required this.initial, required this.controller, required this.haptics});

  final double initial;
  final PlaybackController controller;
  final HapticService haptics;

  @override
  State<_SpeedSheet> createState() => _SpeedSheetState();
}

class _SpeedSheetState extends State<_SpeedSheet> {
  late double _speed =
      widget.initial.clamp(PlayerControls.minSpeed, PlayerControls.maxSpeed);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const divisions = (PlayerControls.maxSpeed - PlayerControls.minSpeed) ~/ PlayerControls.speedStep;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Speed', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('${_formatSpeed(_speed)}×', style: theme.textTheme.displaySmall.tabular),
          Slider(
            value: _speed,
            min: PlayerControls.minSpeed,
            max: PlayerControls.maxSpeed,
            divisions: divisions,
            semanticFormatterCallback: (v) => 'Speed ${_formatSpeed(v)} times',
            onChanged: (v) {
              if (v == _speed) return;
              widget.haptics.lowTick();
              setState(() => _speed = v);
            },
            onChangeEnd: widget.controller.setSpeed,
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${_formatSpeed(PlayerControls.minSpeed)}×', style: theme.textTheme.labelMedium.tabular),
              Text('Pitch stays natural', style: theme.textTheme.labelMedium),
              Text('${_formatSpeed(PlayerControls.maxSpeed)}×', style: theme.textTheme.labelMedium.tabular),
            ],
          ),
        ],
      ),
    );
  }
}
