import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import '../../config/l10n.dart';
import '../../services/history_db.dart';
import '../../services/providers.dart';
import 'publish_dialog.dart';

final _historyProvider = FutureProvider.autoDispose<List<HistoryItem>>((ref) {
  return ref.read(historyDbProvider).loadHistory();
});

class HistoryView extends ConsumerWidget {
  final bool showHeader;
  const HistoryView({super.key, this.showHeader = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(_historyProvider);
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Row(
            children: [
              if (showHeader) ...[
                Text(
                  context.l10n.history,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
              ] else ...[
                const Spacer(),
              ],
              IconButton(
                icon: const Icon(Icons.delete_sweep),
                tooltip: context.l10n.clearAll,
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(context.l10n.clearAllConfirm),
                      content: Text(context.l10n.clearAllHint),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text(context.l10n.cancel),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text(context.l10n.clear),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    await ref.read(historyDbProvider).clearAll();
                    ref.invalidate(_historyProvider);
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: historyAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('${context.l10n.error}: $e')),
            data: (items) {
              if (items.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.history,
                        size: 48,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        context.l10n.noHistory,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.l10n.historyHint,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (context, index) => _HistoryCard(
                  item: items[index],
                  onDeleted: () => ref.invalidate(_historyProvider),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _HistoryCard extends ConsumerStatefulWidget {
  final HistoryItem item;
  final VoidCallback onDeleted;

  const _HistoryCard({required this.item, required this.onDeleted});

  @override
  ConsumerState<_HistoryCard> createState() => _HistoryCardState();
}

class _HistoryCardState extends ConsumerState<_HistoryCard> {
  AudioPlayer? _player;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _wavPath;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadWav();
  }

  Future<void> _loadWav() async {
    final path = await ref.read(historyDbProvider).getWavPath(widget.item.id);
    if (!mounted) return;
    setState(() {
      _wavPath = path;
      _loading = false;
    });
    if (path != null) {
      _player = AudioPlayer();
      await _player!.setFilePath(path);
      _duration = _player!.duration ?? Duration.zero;
      _player!.positionStream.listen((pos) {
        if (mounted) setState(() => _position = pos);
      });
      _player!.playerStateStream.listen((s) {
        if (mounted) {
          setState(() => _isPlaying = s.playing);
          if (s.processingState == ProcessingState.completed) {
            _player!.seek(Duration.zero);
            _player!.pause();
          }
        }
      });
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  String _fmtTime(int ts) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts);
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(d.month)}-${pad(d.day)} ${pad(d.hour)}:${pad(d.minute)}';
  }

  String _fmtDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _saveAs() async {
    if (_wavPath == null) return;
    final defaultName = 'aekou_${widget.item.id}.wav';

    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: context.l10n.saveAs,
      fileName: defaultName,
      type: FileType.custom,
      allowedExtensions: ['wav'],
    );
    if (outputPath == null) return;

    final dest = outputPath.endsWith('.wav') ? outputPath : '$outputPath.wav';
    await File(_wavPath!).copy(dest);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.savedTo(p.basename(dest)))),
      );
    }
  }

  Future<void> _showPublishDialog() async {
    final workId = await showDialog<String>(
      context: context,
      builder: (ctx) => PublishDialog(item: widget.item),
    );
    if (workId != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.publishSuccess)));
      widget.onDeleted(); // refresh the list to show "已发布" tag
    }
  }

  Future<void> _delete() async {
    await ref.read(historyDbProvider).deleteItem(widget.item.id);
    widget.onDeleted();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: timestamp + actions
            Row(
              children: [
                Text(
                  _fmtTime(item.timestamp),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
                const Spacer(),
                if (widget.item.publishedWorkId != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      context.l10n.published,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontSize: 10,
                      ),
                    ),
                  ),
                if (_wavPath != null) ...[
                  IconButton(
                    icon: const Icon(Icons.library_add_rounded, size: 20),
                    tooltip: context.l10n.publish,
                    onPressed: widget.item.publishedWorkId != null
                        ? null
                        : _showPublishDialog,
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    icon: const Icon(Icons.save_alt, size: 20),
                    tooltip: context.l10n.saveAs,
                    onPressed: _saveAs,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  tooltip: context.l10n.delete,
                  onPressed: _delete,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            // File info
            Text(
              '${item.sourceName} → ${item.targetName}',
              style: theme.textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
            // Params
            Text(
              '${context.l10n.pitchShift}: ${item.pitchShift > 0 ? "+${item.pitchShift}" : item.pitchShift} · ${context.l10n.speed}: ${item.lengthAdjust}x · ${context.l10n.diffusionSteps}: ${item.diffusionSteps}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
            const SizedBox(height: 8),
            // Player
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_wavPath == null)
              Text(
                context.l10n.audioDeleted,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              )
            else
              Row(
                children: [
                  IconButton(
                    onPressed: () {
                      if (_isPlaying) {
                        _player?.pause();
                      } else {
                        _player?.play();
                      }
                    },
                    icon: Icon(
                      _isPlaying ? Icons.pause : Icons.play_arrow,
                      size: 20,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  Text(
                    _fmtDuration(_position),
                    style: theme.textTheme.labelSmall,
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                      ),
                      child: Slider(
                        value: _duration.inMilliseconds > 0
                            ? _position.inMilliseconds
                                  .clamp(0, _duration.inMilliseconds)
                                  .toDouble()
                            : 0,
                        max: _duration.inMilliseconds > 0
                            ? _duration.inMilliseconds.toDouble()
                            : 1,
                        onChanged: (v) =>
                            _player?.seek(Duration(milliseconds: v.round())),
                      ),
                    ),
                  ),
                  Text(
                    _fmtDuration(_duration),
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
