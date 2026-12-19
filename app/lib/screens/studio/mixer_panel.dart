import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/l10n.dart';
import '../../models/mixer_notifier.dart';
import '../../widgets/track_fader.dart';

class MixerPanel extends ConsumerWidget {
  const MixerPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mixer = ref.watch(mixerProvider);
    final notifier = ref.read(mixerProvider.notifier);
    final theme = Theme.of(context);

    if (!mixer.hasContent) return const SizedBox.shrink();

    final trackEntries = mixer.tracks.entries.toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.mixer, style: theme.textTheme.titleSmall),
            const SizedBox(height: 12),
            for (var i = 0; i < trackEntries.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              TrackFader(
                track: trackEntries[i].value,
                onVolumeChanged: (v) => notifier.setVolume(trackEntries[i].key, v),
                onMuteToggled: () => notifier.toggleMute(trackEntries[i].key),
                onSoloToggled: () => notifier.toggleSolo(trackEntries[i].key),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
