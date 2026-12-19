import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/mixer_notifier.dart';

class TransportBar extends ConsumerWidget {
  const TransportBar({super.key});

  static String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mixer = ref.watch(mixerProvider);
    final notifier = ref.read(mixerProvider.notifier);
    final theme = Theme.of(context);

    final posMs = mixer.position.inMilliseconds.toDouble();
    final durMs = mixer.duration.inMilliseconds.toDouble();
    final maxVal = durMs > 0 ? durMs : 1.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: mixer.duration > Duration.zero
                  ? () {
                      if (mixer.isPlaying) {
                        notifier.pause();
                      } else {
                        notifier.play();
                      }
                    }
                  : null,
              icon: Icon(
                mixer.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 32,
              ),
              style: IconButton.styleFrom(
                foregroundColor: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 4),
            Text(_fmt(mixer.position), style: theme.textTheme.labelMedium),
            const SizedBox(width: 8),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                ),
                child: Slider(
                  value: posMs.clamp(0, maxVal),
                  max: maxVal,
                  onChanged: (v) {
                    notifier.seek(Duration(milliseconds: v.round()));
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(_fmt(mixer.duration), style: theme.textTheme.labelMedium),
          ],
        ),
      ],
    );
  }
}
