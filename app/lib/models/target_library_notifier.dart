import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config/l10n.dart';
import '../services/inference_api.dart';
import '../services/providers.dart';
import '../services/target_db.dart';
import 'enhance_task_notifier.dart';
import 'enhance_task_state.dart';
import 'target_library_state.dart';

class _TargetEngineUnavailable implements Exception {}

class TargetLibraryNotifier extends StateNotifier<TargetLibraryState> {
  final InferenceApi _api;
  final TargetDB _db;
  final Ref _ref;

  TargetLibraryNotifier(this._api, this._db, this._ref)
    : super(const TargetLibraryState()) {
    load();
  }

  AppLocalizations get _l10n =>
      lookupAppLocalizations(_ref.read(appLocaleProvider));

  Future<void> load() async {
    state = state.copyWith(isLoading: true);
    final items = await _db.loadAll();
    state = state.copyWith(items: items, isLoading: false);
  }

  /// 上传后在本机分离人声和伴奏，再把两轨加入目标曲库。
  Future<TargetItem?> addFromFile(
    String filePath,
    String name, {
    bool separate = false,
    String separationModel = 'UVR-MDX-NET-Inst_HQ_3.onnx',
    String postprocess = 'both',
  }) async {
    if (state.isProcessing) return null;
    final initialProgress = _l10n.targetPreparing;
    state = state.copyWith(
      isProcessing: true,
      processingName: name,
      progressMessage: initialProgress,
      clearError: true,
    );

    final taskQueue =
        separate ? _ref.read(enhanceTaskQueueProvider.notifier) : null;
    final taskId = taskQueue?.startExternalTask(
      name: name,
      kind: EnhanceTaskKind.targetSeparate,
      progressMessage: initialProgress,
    );

    try {
      if (!separate) {
        final item = await _db.addTarget(name: name, vocalsPath: filePath);
        await load();
        if (mounted) {
          state = state.copyWith(
            isProcessing: false,
            clearProcessing: true,
            clearError: true,
          );
        }
        return item;
      }

      if (await _api.fetchStatus() == null) {
        throw _TargetEngineUnavailable();
      }

      final deliveredPaths = <String, String>{};
      final encodedStems = <String, String>{};
      final filenames = <String, String>{};

      await for (final event in _api.separate(
        audioPath: filePath,
        model: separationModel,
        postprocess: postprocess,
      )) {
        final type = event['type'] as String?;
        switch (type) {
          case 'progress':
            final msg = sseProgressText(_l10n, event['code'] as String?) ??
                (event['message'] as String? ?? _l10n.targetProcessing);
            state = state.copyWith(progressMessage: msg);
            if (taskId != null) {
              taskQueue?.updateTaskProgress(taskId, msg);
            }
          case 'stem':
            final stemName = event['name'] as String? ?? 'unknown';
            final filename = event['filename'] as String? ?? '$stemName.wav';
            final path = event['path'] as String?;
            if (path != null) {
              deliveredPaths[stemName] = path;
            } else if (event['audio'] is String) {
              encodedStems[stemName] = event['audio'] as String;
            }
            filenames[stemName] = filename;
          case 'error':
            throw Exception(
              sseErrorText(_l10n, event['code'] as String?) ??
                  (event['message'] as String? ?? _l10n.targetNoAudio),
            );
        }
      }

      final stems = <String, String>{...deliveredPaths};
      if (encodedStems.isNotEmpty) {
        final docs = await getApplicationDocumentsDirectory();
        final tempDir = Directory(p.join(docs.path, 'aekou_temp'));
        await tempDir.create(recursive: true);
        for (final entry in encodedStems.entries) {
          final filename = filenames[entry.key] ?? '${entry.key}.wav';
          final ext = p.extension(filename).isEmpty
              ? '.wav'
              : p.extension(filename);
          final path = p.join(
            tempDir.path,
            'target_${entry.key.toLowerCase()}_${DateTime.now().millisecondsSinceEpoch}$ext',
          );
          await File(path).writeAsBytes(base64Decode(entry.value));
          stems[entry.key] = path;
        }
      }
      if (stems.isEmpty) throw Exception(_l10n.targetNoAudio);

      String? vocalsPath;
      String? instrumentalPath;
      for (final entry in stems.entries) {
        final key = entry.key.toLowerCase();
        if (key.contains('vocal')) vocalsPath = entry.value;
        if (key.contains('instrumental') || key.contains('accompaniment')) {
          instrumentalPath = entry.value;
        }
      }
      vocalsPath ??= stems.entries
          .firstWhere(
            (entry) => !entry.key.toLowerCase().contains('instrumental'),
            orElse: () => stems.entries.first,
          )
          .value;

      final item = await _db.addTarget(
        name: name,
        vocalsPath: vocalsPath,
        instrumentalPath: instrumentalPath,
        originalPath: filePath,
      );
      await load();
      if (taskId != null) {
        taskQueue?.completeExternalTask(taskId);
      }
      if (mounted) {
        state = state.copyWith(
          isProcessing: false,
          clearProcessing: true,
          clearError: true,
          items: state.items,
        );
      }
      return item;
    } catch (e, st) {
      debugPrint('[TargetLibrary] add failed: $e\n$st');
      final message = e is _TargetEngineUnavailable
          ? _l10n.targetEngineUnavailable
          : e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      if (taskId != null) {
        taskQueue?.failExternalTask(taskId, message);
      }
      if (mounted) {
        state = state.copyWith(
          isProcessing: false,
          progressMessage: null,
          clearProcessing: true,
          errorMessage: _l10n.targetAddFailed(message),
        );
      }
      return null;
    }
  }

  Future<void> rename(String id, String name) async {
    await _db.renameTarget(id, name);
    await load();
  }

  Future<void> remove(String id) async {
    await _db.removeTarget(id);
    await load();
  }
}

final targetLibraryProvider =
    StateNotifierProvider<TargetLibraryNotifier, TargetLibraryState>((ref) {
      return TargetLibraryNotifier(
        ref.read(inferenceApiProvider),
        ref.read(targetDbProvider),
        ref,
      );
    });
