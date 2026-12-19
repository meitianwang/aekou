import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/l10n.dart';
import '../../models/mixer_state.dart';
import '../../models/mixer_notifier.dart';

class ABToggle extends ConsumerWidget {
  const ABToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final abSource = ref.watch(mixerProvider.select((s) => s.abSource));
    final notifier = ref.read(mixerProvider.notifier);

    return SegmentedButton<PlaybackSource>(
      segments: [
        ButtonSegment(
          value: PlaybackSource.original,
          label: Text(context.l10n.originalSinging),
          icon: const Icon(Icons.person, size: 16),
        ),
        ButtonSegment(
          value: PlaybackSource.ai,
          label: Text(context.l10n.aiSinging),
          icon: const Icon(Icons.auto_awesome, size: 16),
        ),
      ],
      selected: {abSource},
      onSelectionChanged: (v) => notifier.setABSource(v.first),
      showSelectedIcon: false,
    );
  }
}
