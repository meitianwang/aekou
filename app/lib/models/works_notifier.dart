import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/history_db.dart';
import '../services/portal_api.dart';
import '../services/providers.dart';
import 'works_state.dart';

class WorksNotifier extends StateNotifier<WorksState> {
  final PortalApi _api;
  final HistoryDB _historyDb;

  WorksNotifier(this._api, this._historyDb) : super(const WorksState());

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
    } catch (e) {
      debugPrint('[Works] Failed to delete work: $e');
      state = state.copyWith(error: _friendlyError(e));
    }
  }
}

final worksProvider = StateNotifierProvider<WorksNotifier, WorksState>((ref) {
  final api = ref.read(portalApiProvider);
  return WorksNotifier(api, ref.read(historyDbProvider));
});
