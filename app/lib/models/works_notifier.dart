import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/history_db.dart';
import '../services/portal_api.dart';
import '../services/providers.dart';
import 'mixer_notifier.dart';
import 'mixer_state.dart';
import 'works_state.dart';

class WorksNotifier extends StateNotifier<WorksState> {
  final PortalApi _api;
  final HistoryDB _historyDb;
  final void Function(List<WorkItem> works)? _onWorksLoaded;
  final void Function(String deletedId)? _onWorkDeleted;

  WorksNotifier(
    this._api,
    this._historyDb, {
    void Function(List<WorkItem> works)? onWorksLoaded,
    void Function(String deletedId)? onWorkDeleted,
  }) : _onWorksLoaded = onWorksLoaded,
       _onWorkDeleted = onWorkDeleted,
       super(const WorksState());

  /// Extract a user-friendly error message from an exception.
  String _friendlyError(Object e) {
    return e.toString();
  }

  Future<void> loadWorks() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _backfillHistory();
      final raw = await _api.fetchWorks();
      final works = raw.map((e) => WorkItem.fromJson(e)).toList();
      state = state.copyWith(works: works, isLoading: false);
      _onWorksLoaded?.call(works);
    } catch (e) {
      debugPrint('[Works] Failed to load works: $e');
      state = state.copyWith(isLoading: false, error: _friendlyError(e));
    }
  }

  /// 旧版本只把转换结果写进历史，这里把尚未发布的历史补录到作品库。
  Future<void> _backfillHistory() async {
    final items = await _historyDb.loadHistory();
    for (final item in items) {
      if (item.publishedWorkId != null) continue;
      final wavPath = await _historyDb.getWavPath(item.id);
      if (wavPath == null) continue;
      final instrumentalPath = await _historyDb.getInstrumentalPath(item.id);
      try {
        final result = await _api.publishWork(
          title: '${item.sourceName} → ${item.targetName}',
          sourceName: item.sourceName,
          targetName: item.targetName,
          vocalsFilePath: wavPath,
          instrumentalFilePath: instrumentalPath,
          withInstrumental: item.id.endsWith('_mix'),
        );
        final workId = result['work']?['id'] as String?;
        if (workId != null) {
          await _historyDb.updateItem(
            item.copyWith(publishedWorkId: workId),
          );
        }
      } catch (e) {
        debugPrint('[Works] Backfill failed for ${item.id}: $e');
      }
    }
  }

  Future<void> deleteWork(String id) async {
    try {
      await _api.deleteWork(id);
      state = state.copyWith(
        works: state.works.where((w) => w.id != id).toList(),
      );
      _onWorkDeleted?.call(id);
    } catch (e) {
      debugPrint('[Works] Failed to delete work: $e');
      state = state.copyWith(error: _friendlyError(e));
    }
  }
}

final worksProvider = StateNotifierProvider<WorksNotifier, WorksState>((ref) {
  final api = ref.read(portalApiProvider);
  return WorksNotifier(
    api,
    ref.read(historyDbProvider),
    onWorksLoaded: (works) {
      final queueItems = works
          .map((w) => w.toQueueItem())
          .whereType<PlayQueueItem>()
          .toList();
      unawaited(
        ref.read(mixerProvider.notifier).syncQueueWithLibrary(
          queueItems,
          loadFirstIfEmpty: true,
        ),
      );
    },
    onWorkDeleted: (deletedId) {
      final mixer = ref.read(mixerProvider);
      final idx = mixer.queue.indexWhere((q) => q.id == deletedId);
      if (idx >= 0) {
        unawaited(ref.read(mixerProvider.notifier).removeFromQueue(idx));
      }
    },
  );
});
