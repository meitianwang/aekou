import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/l10n.dart';
import '../../models/mixer_notifier.dart';
import '../../models/mixer_state.dart';
import '../../models/works_notifier.dart';
import '../../models/works_state.dart';
import '../../services/providers.dart';

class WorksScreen extends ConsumerStatefulWidget {
  const WorksScreen({super.key});

  @override
  ConsumerState<WorksScreen> createState() => _WorksScreenState();
}

class _WorksScreenState extends ConsumerState<WorksScreen> {
  bool _withInstrumental = true;

  @override
  void initState() {
    super.initState();
    // Load works when screen is first shown
    Future.microtask(() => ref.read(worksProvider.notifier).loadWorks());
  }

  List<WorkItem> _filteredItems(WorksState state) {
    return state.works
        .where((item) => item.withInstrumental == _withInstrumental)
        .toList();
  }

  Future<void> _playTabAt(List<WorkItem> tabItems, int clickedIndex) async {
    final clicked = tabItems[clickedIndex];
    final mixer = ref.read(mixerProvider);
    final mixerNotifier = ref.read(mixerProvider.notifier);

    if (mixer.currentQueueItem?.id == clicked.id && mixer.hasContent) {
      await mixerNotifier.togglePlayPause();
      return;
    }

    final queueItems = <PlayQueueItem>[];
    var targetQueueIndex = 0;
    for (var i = 0; i < tabItems.length; i++) {
      final q = tabItems[i].toQueueItem();
      if (q != null) {
        if (i == clickedIndex) {
          targetQueueIndex = queueItems.length;
        }
        queueItems.add(q);
      }
    }

    if (queueItems.isEmpty) return;
    await mixerNotifier.setQueueAndPlay(
      queueItems,
      initialIndex: targetQueueIndex,
      autoPlay: true,
    );
  }

  Future<void> _playAllInTab(List<WorkItem> tabItems) async {
    final queueItems = tabItems
        .map((w) => w.toQueueItem())
        .whereType<PlayQueueItem>()
        .toList();
    if (queueItems.isEmpty) return;
    await ref
        .read(mixerProvider.notifier)
        .setQueueAndPlay(queueItems, initialIndex: 0, autoPlay: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(worksProvider);
    final notifier = ref.read(worksProvider.notifier);
    final mixer = ref.watch(mixerProvider);
    final tabItems = _filteredItems(state);

    return Column(
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Row(
            children: [
              Text(
                context.l10n.myWorks,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (tabItems.isNotEmpty) ...[
                TextButton.icon(
                  onPressed: () => _playAllInTab(tabItems),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(context.l10n.playAll),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: true,
                    label: Text(context.l10n.worksWithInstrumental),
                  ),
                  ButtonSegment(
                    value: false,
                    label: Text(context.l10n.worksWithoutInstrumental),
                  ),
                ],
                selected: {_withInstrumental},
                showSelectedIcon: false,
                onSelectionChanged: (selection) {
                  setState(() => _withInstrumental = selection.first);
                },
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: notifier.loadWorks,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Content
        Expanded(child: _buildContent(theme, state, tabItems, mixer, notifier)),
      ],
    );
  }

  Widget _buildContent(
    ThemeData theme,
    WorksState state,
    List<WorkItem> items,
    MixerState mixer,
    WorksNotifier notifier,
  ) {
    if (state.isLoading && state.works.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null && state.works.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_off_rounded,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            Text(context.l10n.loadFailed, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              state.error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: notifier.loadWorks,
              child: Text(context.l10n.retry),
            ),
          ],
        ),
      );
    }

    if (state.works.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_awesome_mosaic_rounded,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            Text(context.l10n.noWorks, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              context.l10n.noWorksPublishHint,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_awesome_mosaic_rounded,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.noWorksInTab,
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      );
    }

    final activeId = mixer.currentQueueItem?.id;

    return RefreshIndicator(
      onRefresh: notifier.loadWorks,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final item = items[index];
          final isCurrent = activeId == item.id;
          final isPlaying = isCurrent && mixer.isPlaying;
          final qItem = item.toQueueItem();

          return _WorkCard(
            item: item,
            isCurrent: isCurrent,
            isPlaying: isPlaying,
            onTap: qItem == null ? null : () => _playTabAt(items, index),
            onPlayNext: qItem == null || isCurrent
                ? null
                : () {
                    ref.read(mixerProvider.notifier).playNextInQueue(qItem);
                    ref.read(appToastProvider.notifier).state = (
                      title: context.l10n.addedToPlayNext,
                      subtitle: item.displayTitle,
                      isSuccess: true,
                    );
                  },
            onDelete: () => _confirmDelete(item, notifier),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(WorkItem item, WorksNotifier notifier) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.deleteWork),
        content: Text(context.l10n.deleteWorkHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (confirm == true) {
      notifier.deleteWork(item.id);
    }
  }
}

class _WorkCard extends StatelessWidget {
  final WorkItem item;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback? onTap;
  final VoidCallback? onPlayNext;
  final VoidCallback onDelete;

  const _WorkCard({
    required this.item,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    this.onPlayNext,
    required this.onDelete,
  });

  String _fmtDate(DateTime dt) {
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(dt.month)}-${pad(dt.day)} ${pad(dt.hour)}:${pad(dt.minute)}';
  }

  String _fmtDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Original color indicator with music note (or equalizer when active)
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _parseColor(item.coverColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Icon(
                    isPlaying
                        ? Icons.equalizer_rounded
                        : Icons.music_note_rounded,
                    size: 20,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isCurrent ? theme.colorScheme.primary : null,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${cleanAudioTitle(item.sourceName)} → ${cleanAudioTitle(item.targetName)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_fmtDate(item.createdAt)} · ${_fmtDuration(item.durationSeconds)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              // Actions
              if (onPlayNext != null)
                IconButton(
                  icon: const Icon(Icons.playlist_play_rounded, size: 20),
                  tooltip: context.l10n.playNext,
                  onPressed: onPlayNext,
                  visualDensity: VisualDensity.compact,
                ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                tooltip: context.l10n.delete,
                onPressed: onDelete,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _parseColor(String hex) {
    try {
      final value = int.parse(hex.replaceFirst('#', ''), radix: 16);
      return Color(0xFF000000 | value);
    } catch (_) {
      return const Color(0xFF607D8B);
    }
  }
}
