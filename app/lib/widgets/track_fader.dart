import 'package:flutter/material.dart';
import '../config/l10n.dart';
import '../models/mixer_state.dart';

class TrackFader extends StatelessWidget {
  final TrackState track;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onMuteToggled;
  final VoidCallback onSoloToggled;

  const TrackFader({
    super.key,
    required this.track,
    required this.onVolumeChanged,
    required this.onMuteToggled,
    required this.onSoloToggled,
  });

  IconData _iconForTrack() {
    if (track.trackId.contains('vocal')) return Icons.mic;
    if (track.trackId.contains('instrumental')) return Icons.music_note;
    return Icons.audiotrack;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 40,
      child: Row(
        children: [
          // Track icon
          Icon(
            _iconForTrack(),
            size: 18,
            color: track.isMuted
                ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3)
                : theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),

          // Label
          SizedBox(
            width: 110,
            child: Text(
              trackLabel(context, track.trackId, label: track.label),
              style: theme.textTheme.bodySmall?.copyWith(
                color: track.isMuted
                    ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4)
                    : theme.colorScheme.onSurface,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),

          // Volume slider
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                activeTrackColor: track.isMuted
                    ? theme.colorScheme.outline
                    : theme.colorScheme.primary,
                inactiveTrackColor: theme.colorScheme.outline.withValues(alpha: 0.3),
                thumbColor: track.isMuted
                    ? theme.colorScheme.outline
                    : theme.colorScheme.primary,
              ),
              child: Slider(
                value: track.volume,
                onChanged: track.isMuted ? null : onVolumeChanged,
              ),
            ),
          ),

          // Mute button
          _ToggleButton(
            label: 'M',
            isActive: track.isMuted,
            activeColor: theme.colorScheme.error,
            onTap: onMuteToggled,
          ),
          const SizedBox(width: 4),

          // Solo button
          _ToggleButton(
            label: 'S',
            isActive: track.isSolo,
            activeColor: const Color(0xFFFFB74D),
            onTap: onSoloToggled,
          ),
        ],
      ),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  final String label;
  final bool isActive;
  final Color activeColor;
  final VoidCallback onTap;

  const _ToggleButton({
    required this.label,
    required this.isActive,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: isActive ? activeColor.withValues(alpha: 0.2) : Colors.transparent,
          border: Border.all(
            color: isActive ? activeColor : theme.colorScheme.outline,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isActive ? activeColor : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
