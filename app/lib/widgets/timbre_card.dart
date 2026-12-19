import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import '../config/l10n.dart';
import '../services/providers.dart';
import '../services/timbre_db.dart';

class TimbreCard extends ConsumerStatefulWidget {
  final TimbreItem item;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onRename;

  const TimbreCard({
    super.key,
    required this.item,
    required this.onTap,
    required this.onDelete,
    this.onRename,
  });

  @override
  ConsumerState<TimbreCard> createState() => _TimbreCardState();
}

class _TimbreCardState extends ConsumerState<TimbreCard> {
  AudioPlayer? _player;
  StreamSubscription? _playerStateSub;
  bool _isPlaying = false;
  bool _isLoading = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final player = _player = AudioPlayer();
    _playerStateSub = player.playerStateStream.listen((state) {
      if (!mounted) return;
      setState(() {
        _isPlaying = state.playing;
        if (state.processingState == ProcessingState.completed) {
          _isPlaying = false;
          player.seek(Duration.zero);
        }
      });
    });
    return player;
  }

  @override
  void didUpdateWidget(TimbreCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _player?.stop();
      _loaded = false;
    }
  }

  @override
  void dispose() {
    _playerStateSub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _togglePreview() async {
    if (_isLoading) return;
    if (_isPlaying) {
      await _player?.pause();
      return;
    }
    if (!_loaded) {
      setState(() => _isLoading = true);
      try {
        final player = _ensurePlayer();
        await player.stop();
        final path = await ref.read(timbreDbProvider).getFilePath(widget.item);
        await player.setFilePath(path);
        _loaded = true;
      } catch (e) {
        debugPrint('[TimbreCard] Preview error: $e');
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      if (mounted) setState(() => _isLoading = false);
    }
    await _player?.play();
  }

  String _formatDate(int timestamp) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Icon
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.record_voice_over,
                size: 20,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),

            // Name + tags + date
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.item.name,
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.item.isPureVocal || widget.item.tags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          if (widget.item.isPureVocal)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.tertiary.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: theme.colorScheme.tertiary.withValues(
                                    alpha: 0.4,
                                  ),
                                  width: 0.5,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 9,
                                    color: theme.colorScheme.tertiary,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    context.l10n.pureVocal,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.tertiary,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ...widget.item.tags.map(
                            (tag) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.2,
                                  ),
                                  width: 0.5,
                                ),
                              ),
                              child: Text(
                                tagLabel(context, tag),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    _formatDate(widget.item.addedAt),
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ),

            // Actions
            IconButton(
              icon: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              onPressed: widget.onTap,
              tooltip: context.l10n.useThisVoice,
            ),
            _isLoading
                ? const SizedBox(
                    width: 36,
                    height: 36,
                    child: Padding(
                      padding: EdgeInsets.all(8),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    icon: Icon(
                      _isPlaying
                          ? Icons.pause_circle_outline
                          : Icons.play_circle_outline,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    onPressed: _togglePreview,
                    tooltip: _isPlaying
                        ? context.l10n.pause
                        : context.l10n.preview,
                  ),
            if (widget.onRename != null)
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: widget.onRename,
                tooltip: context.l10n.rename,
              ),
            IconButton(
              icon: Icon(
                Icons.delete_outline,
                size: 18,
                color: theme.colorScheme.error,
              ),
              onPressed: widget.onDelete,
              tooltip: context.l10n.delete,
            ),
          ],
        ),
      ),
    );
  }
}
