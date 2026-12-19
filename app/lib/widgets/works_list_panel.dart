import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/l10n.dart';
import '../models/mixer_notifier.dart';
import '../models/mixer_state.dart';
import '../models/works_notifier.dart';
import '../services/providers.dart';

const double _kQueueRowHeight = 36.0;

IconData playModeIcon(PlayMode mode) => switch (mode) {
  PlayMode.repeatAll => Icons.repeat_rounded,
  PlayMode.repeatOne => Icons.repeat_one_rounded,
  PlayMode.shuffle => Icons.shuffle_rounded,
  PlayMode.sequential => Icons.playlist_play_rounded,
};

String playModeLabel(BuildContext context, PlayMode mode) => switch (mode) {
  PlayMode.repeatAll => context.l10n.modeRepeatAll,
  PlayMode.repeatOne => context.l10n.modeRepeatOne,
  PlayMode.shuffle => context.l10n.modeShuffle,
  PlayMode.sequential => context.l10n.modeSequential,
};

IconData volumeIconFor(double volume, {required bool isMuted}) {
  if (isMuted || volume <= 0.0) return Icons.volume_off_rounded;
  if (volume < 0.5) return Icons.volume_down_rounded;
  return Icons.volume_up_rounded;
}

String formatSpeedLabel(double speed) {
  if ((speed - speed.roundToDouble()).abs() < 0.005) {
    return '${speed.toStringAsFixed(1)}x';
  }
  final twoDec = speed.toStringAsFixed(2);
  return twoDec.endsWith('0')
      ? '${speed.toStringAsFixed(1)}x'
      : '${twoDec}x';
}

String voiceInitialOf(String artist, String fallbackTitle) {
  final source = artist.trim().isNotEmpty
      ? artist.trim()
      : fallbackTitle.trim();
  if (source.isEmpty) return '♪';
  final runes = source.runes;
  if (runes.isEmpty) return '♪';
  return String.fromCharCode(runes.first).toUpperCase();
}

Rect? _resolveAnchorRect(BuildContext anchorContext) {
  final renderObj = anchorContext.findRenderObject();
  final overlayObj = Overlay.maybeOf(
    anchorContext,
  )?.context.findRenderObject();
  if (renderObj is RenderBox &&
      renderObj.hasSize &&
      overlayObj is RenderBox &&
      overlayObj.hasSize) {
    final topLeft = renderObj.localToGlobal(Offset.zero, ancestor: overlayObj);
    return topLeft & renderObj.size;
  }
  return null;
}

Future<void> _showAnchoredPopover({
  required BuildContext anchorContext,
  required double panelWidth,
  required double bottomClearance,
  required bool centerOnAnchor,
  required Widget Function(BuildContext context, double maxHeight) builder,
}) {
  final anchorRect = _resolveAnchorRect(anchorContext);

  return showGeneralDialog<void>(
    context: anchorContext,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(
      anchorContext,
    ).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogCtx, _, _) {
      final size = MediaQuery.sizeOf(dialogCtx);
      final theme = Theme.of(dialogCtx);
      final maxHeight = (size.height - bottomClearance - 56.0).clamp(
        240.0,
        436.0,
      );

      double? left;
      double? right;
      if (anchorRect != null) {
        if (centerOnAnchor) {
          left = (anchorRect.center.dx - panelWidth / 2).clamp(
            16.0,
            max(16.0, size.width - panelWidth - 16.0),
          );
        } else if (anchorRect.center.dx <= size.width / 2) {
          left = anchorRect.left.clamp(
            16.0,
            max(16.0, size.width - panelWidth - 16.0),
          );
        } else {
          right = (size.width - anchorRect.right).clamp(
            12.0,
            max(12.0, size.width - panelWidth - 12.0),
          );
        }
      } else {
        right = 16.0;
      }

      return Stack(
        children: [
          Positioned(
            left: left,
            right: right,
            bottom: bottomClearance,
            width: min(panelWidth, max(240.0, size.width - 24.0)),
            child: Material(
              elevation: 12,
              shadowColor: Colors.black.withValues(alpha: 0.5),
              color: theme.colorScheme.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.45,
                  ),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: builder(dialogCtx, maxHeight),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Anchored playback speed popover floating directly above the speed button.
Future<void> showPlaybackSpeedSelector(
  BuildContext anchorContext, {
  double bottomClearance = 68,
}) {
  return _showAnchoredPopover(
    anchorContext: anchorContext,
    panelWidth: 312,
    bottomClearance: bottomClearance,
    centerOnAnchor: true,
    builder: (_, _) => const _PlaybackSpeedSheet(),
  );
}

class _PlaybackSpeedSheet extends ConsumerWidget {
  const _PlaybackSpeedSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final speed = ref.watch(mixerProvider.select((s) => s.playbackSpeed));
    final notifier = ref.read(mixerProvider.notifier);
    final isNonDefault = (speed - 1.0).abs() >= 0.01;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                context.l10n.playbackSpeedTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (isNonDefault)
                TextButton(
                  onPressed: () => notifier.setPlaybackSpeed(1.0),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(
                    context.l10n.speedReset,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              SizedBox(
                width: 28,
                height: 28,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: MixerState.speedPresets.map((preset) {
              final selected = (speed - preset).abs() < 0.015;
              return InkWell(
                onTap: () => notifier.setPlaybackSpeed(preset),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? theme.colorScheme.primary.withValues(alpha: 0.16)
                        : theme.colorScheme.surface.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: selected
                          ? theme.colorScheme.primary.withValues(alpha: 0.7)
                          : theme.colorScheme.outlineVariant.withValues(
                              alpha: 0.4,
                            ),
                    ),
                  ),
                  child: Text(
                    formatSpeedLabel(preset),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '0.5x',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFamily: 'monospace',
                  fontSize: 11,
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2.5,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
                  ),
                  child: Slider(
                    value: speed.clamp(0.5, 2.0),
                    min: 0.5,
                    max: 2.0,
                    divisions: 30,
                    onChanged: notifier.setPlaybackSpeed,
                  ),
                ),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  formatSpeedLabel(speed),
                  textAlign: TextAlign.right,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Opens the Play Queue floating popover anchored directly above the clicked queue button
/// without overlapping or clipping the bottom transport bar.
Future<void> showPlayQueueSheet(
  BuildContext anchorContext, {
  double bottomClearance = 68,
}) {
  return _showAnchoredPopover(
    anchorContext: anchorContext,
    panelWidth: 388,
    bottomClearance: bottomClearance,
    centerOnAnchor: false,
    builder: (_, maxHeight) => SizedBox(
      height: maxHeight,
      child: const WorksListPanel(showHeader: true),
    ),
  );
}

/// Play Queue Panel — auto-scrolls to the currently playing track on open and
/// keeps header, search bar, and rows strictly aligned.
class WorksListPanel extends ConsumerStatefulWidget {
  final bool showHeader;
  const WorksListPanel({super.key, this.showHeader = false});

  @override
  ConsumerState<WorksListPanel> createState() => _WorksListPanelState();
}

class _WorksListPanelState extends ConsumerState<WorksListPanel> {
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToCurrentTrack();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToCurrentTrack() {
    if (!mounted || !_scrollController.hasClients) return;
    final idx = ref.read(mixerProvider).currentIndex;
    if (idx <= 0) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    if (maxScroll <= 0) return;
    final target = (idx * _kQueueRowHeight - _kQueueRowHeight * 2).clamp(
      0.0,
      maxScroll,
    );
    _scrollController.jumpTo(target);
  }

  String _fmtSeconds(int seconds) {
    if (seconds <= 0) return '';
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _reloadAllWorksIntoQueue() async {
    await ref.read(worksProvider.notifier).loadWorks();
    if (!mounted) return;
    final works = ref.read(worksProvider).works;
    final withInst = works.where((w) => w.withInstrumental).toList();
    final source = withInst.isNotEmpty ? withInst : works;
    final items = source
        .map((w) => w.toQueueItem())
        .whereType<PlayQueueItem>()
        .toList();
    if (items.isNotEmpty) {
      await ref
          .read(mixerProvider.notifier)
          .setQueueAndPlay(items, initialIndex: 0, autoPlay: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mixer = ref.watch(mixerProvider);
    final notifier = ref.read(mixerProvider.notifier);
    final theme = Theme.of(context);
    final queue = mixer.queue;

    final query = _searchQuery.trim().toLowerCase();
    final isFiltering = query.isNotEmpty;
    final indexedItems = <({int index, PlayQueueItem item})>[
      for (var i = 0; i < queue.length; i++)
        if (!isFiltering ||
            queue[i].displayTitle.toLowerCase().contains(query) ||
            queue[i].displayArtist.toLowerCase().contains(query))
          (index: i, item: queue[i]),
    ];

    return Column(
      children: [
        if (widget.showHeader) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
            child: Row(
              children: [
                Text(
                  context.l10n.playQueueCount(queue.length),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: notifier.cyclePlayMode,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          playModeIcon(mixer.playMode),
                          size: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          playModeLabel(context, mixer.playMode),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                if (queue.isNotEmpty)
                  InkWell(
                    onTap: notifier.clearQueue,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.delete_sweep_outlined,
                            size: 15,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            context.l10n.clearQueue,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(width: 2),
                SizedBox(
                  width: 28,
                  height: 28,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ],

        // Search bar — strictly 14px left/right margin matching header and rows
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
          child: SizedBox(
            height: 32,
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                hintText: context.l10n.searchHint,
                prefixIcon: const Icon(Icons.search_rounded, size: 16),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
                contentPadding: const EdgeInsets.only(right: 10),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ),

        Expanded(
          child: queue.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.music_off_rounded,
                        size: 32,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.l10n.emptyQueue,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      TextButton.icon(
                        onPressed: _reloadAllWorksIntoQueue,
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(context.l10n.emptyQueueLoadWorks),
                      ),
                    ],
                  ),
                )
              : isFiltering
              ? ListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                  itemExtent: _kQueueRowHeight,
                  itemCount: indexedItems.length,
                  itemBuilder: (context, i) {
                    final entry = indexedItems[i];
                    final isCurrent = entry.index == mixer.currentIndex;
                    return _QueueItemRow(
                      key: ValueKey('filtered_${entry.item.id}_${entry.index}'),
                      item: entry.item,
                      queueIndex: entry.index,
                      isSelected: isCurrent,
                      durationLabel: _fmtSeconds(entry.item.durationSeconds),
                      canDrag: false,
                      onTap: () => notifier.playQueueAt(entry.index),
                      onPlayNext: isCurrent
                          ? null
                          : () {
                              notifier.playNextInQueue(entry.item);
                              ref.read(appToastProvider.notifier).state = (
                                title: context.l10n.addedToPlayNext,
                                subtitle: entry.item.displayTitle,
                                isSuccess: true,
                              );
                            },
                      onRemove: () => notifier.removeFromQueue(entry.index),
                    );
                  },
                )
              : ReorderableListView.builder(
                  scrollController: _scrollController,
                  buildDefaultDragHandles: false,
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
                  itemExtent: _kQueueRowHeight,
                  itemCount: queue.length,
                  onReorder: notifier.reorderQueue,
                  proxyDecorator: (child, index, animation) {
                    return Material(
                      color: theme.colorScheme.surfaceContainerHighest,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(6),
                      child: child,
                    );
                  },
                  itemBuilder: (context, index) {
                    final item = queue[index];
                    final isCurrent = index == mixer.currentIndex;
                    return _QueueItemRow(
                      key: ValueKey('queue_${item.id}'),
                      item: item,
                      queueIndex: index,
                      isSelected: isCurrent,
                      durationLabel: _fmtSeconds(item.durationSeconds),
                      canDrag: queue.length > 1,
                      onTap: () {
                        if (isCurrent) {
                          notifier.togglePlayPause();
                        } else {
                          notifier.playQueueAt(index);
                        }
                      },
                      onPlayNext: isCurrent
                          ? null
                          : () {
                              notifier.playNextInQueue(item);
                              ref.read(appToastProvider.notifier).state = (
                                title: context.l10n.addedToPlayNext,
                                subtitle: item.displayTitle,
                                isSuccess: true,
                              );
                            },
                      onRemove: () => notifier.removeFromQueue(index),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _QueueItemRow extends StatelessWidget {
  final PlayQueueItem item;
  final int queueIndex;
  final bool isSelected;
  final String durationLabel;
  final bool canDrag;
  final VoidCallback onTap;
  final VoidCallback? onPlayNext;
  final VoidCallback onRemove;

  const _QueueItemRow({
    super.key,
    required this.item,
    required this.queueIndex,
    required this.isSelected,
    required this.durationLabel,
    required this.canDrag,
    required this.onTap,
    this.onPlayNext,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final artist = item.displayArtist;
    final label = artist.isNotEmpty
        ? '$artist - ${item.displayTitle}'
        : item.displayTitle;

    return SizedBox(
      height: _kQueueRowHeight,
      child: Material(
        color: isSelected
            ? theme.colorScheme.primary.withValues(alpha: 0.1)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                // Fixed 16x16 indicator slot so active and inactive titles align to the exact pixel
                SizedBox(
                  width: 16,
                  height: 16,
                  child: Center(
                    child: isSelected
                        ? Icon(
                            Icons.equalizer_rounded,
                            size: 15,
                            color: theme.colorScheme.primary,
                          )
                        : Icon(
                            Icons.circle,
                            size: 5,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.35),
                          ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                if (durationLabel.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    durationLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.65,
                      ),
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ],
                const SizedBox(width: 4),
                if (onPlayNext != null)
                  _RowActionBtn(
                    icon: Icons.playlist_play_rounded,
                    iconSize: 17,
                    tooltip: context.l10n.playNext,
                    color: theme.colorScheme.onSurfaceVariant,
                    onTap: onPlayNext!,
                  )
                else
                  const SizedBox(width: 26),
                _RowActionBtn(
                  icon: Icons.close_rounded,
                  iconSize: 15,
                  tooltip: context.l10n.removeFromQueue,
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.7,
                  ),
                  onTap: onRemove,
                ),
                if (canDrag)
                  ReorderableDragStartListener(
                    index: queueIndex,
                    child: SizedBox(
                      width: 24,
                      height: 26,
                      child: Center(
                        child: Icon(
                          Icons.drag_handle_rounded,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RowActionBtn extends StatelessWidget {
  final IconData icon;
  final double iconSize;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _RowActionBtn({
    required this.icon,
    required this.iconSize,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 26,
          height: 26,
          child: Center(
            child: Icon(icon, size: iconSize, color: color),
          ),
        ),
      ),
    );
  }
}
