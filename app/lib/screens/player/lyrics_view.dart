import 'package:flutter/material.dart';
import '../../config/l10n.dart';

/// Scrolling lyrics view — placeholder, will connect to Whisper later.
/// Styled for immersive player: transparent bg, centered text.
class LyricsView extends StatelessWidget {
  const LyricsView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.lyrics_outlined,
            size: 32,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.lyricsSyncTitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.lyricsSyncHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Data model for future lyrics integration.
class LyricLine {
  final String text;
  final Duration startTime;
  final Duration endTime;

  const LyricLine({
    required this.text,
    required this.startTime,
    required this.endTime,
  });
}
