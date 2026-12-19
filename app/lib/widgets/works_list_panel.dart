import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/l10n.dart';
import '../models/mixer_notifier.dart';
import '../services/history_db.dart';
import '../services/providers.dart';

/// Provider to load history items for the works list.
final worksListProvider = FutureProvider.autoDispose<List<HistoryItem>>((ref) {
  return ref.read(historyDbProvider).loadHistory();
});

/// Left panel: scrollable list of user's converted works (like OmuSinger's 我的作品).
class WorksListPanel extends ConsumerStatefulWidget {
  const WorksListPanel({super.key});

  @override
  ConsumerState<WorksListPanel> createState() => _WorksListPanelState();
}

class _WorksListPanelState extends ConsumerState<WorksListPanel> {
  String? _selectedId;
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final worksAsync = ref.watch(worksListProvider);
    final theme = Theme.of(context);

    return Column(
      children: [
        // Search bar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SizedBox(
            height: 36,
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                hintText: context.l10n.searchHint,
                prefixIcon: const Icon(Icons.search, size: 18),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
        ),
        // List
        Expanded(
          child: worksAsync.when(
            loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            error: (e, _) => Center(child: Text('$e', style: theme.textTheme.bodySmall)),
            data: (items) {
              final filtered = _searchQuery.isEmpty
                  ? items
                  : items.where((i) =>
                      i.sourceName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                      i.targetName.toLowerCase().contains(_searchQuery.toLowerCase())).toList();

              if (filtered.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.music_off, size: 32,
                          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3)),
                      const SizedBox(height: 8),
                      Text(context.l10n.noWorks, style: theme.textTheme.bodySmall),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final item = filtered[index];
                  final isSelected = item.id == _selectedId;
                  return _WorkItem(
                    item: item,
                    isSelected: isSelected,
                    onTap: () => _selectWork(item),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _selectWork(HistoryItem item) async {
    setState(() => _selectedId = item.id);
    final path = await ref.read(historyDbProvider).getWavPath(item.id);
    if (path != null && mounted) {
      final notifier = ref.read(mixerProvider.notifier);
      await notifier.loadTracks(
        originalStems: {},
        aiVocalsPath: path,
        title: item.targetName.isNotEmpty ? item.targetName : item.sourceName,
      );
      await notifier.play();
    }
  }
}

class _WorkItem extends StatelessWidget {
  final HistoryItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _WorkItem({required this.item, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: isSelected
            ? theme.colorScheme.primary.withValues(alpha: 0.1)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                // Playing indicator
                if (isSelected)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(Icons.equalizer, size: 16, color: theme.colorScheme.primary),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(Icons.circle, size: 6,
                        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3)),
                  ),
                // Song info
                Expanded(
                  child: Text(
                    '${item.sourceName} - ${item.targetName}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurface,
                      fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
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
