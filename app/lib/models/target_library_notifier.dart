import 'dart:async';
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

class TargetUploadEntry {
  final String name;
  final String filePath;

  const TargetUploadEntry({required this.name, required this.filePath});
}

class _QueuedTargetSeparation {
  final String taskId;
  final TargetUploadEntry entry;
  final String separationModel;
  final String postprocess;
  final Completer<TargetItem?>? completer;

  const _QueuedTargetSeparation({
    required this.taskId,
    required this.entry,
    required this.separationModel,
    required this.postprocess,
    this.completer,
  });
}

class TargetLibraryNotifier extends StateNotifier<TargetLibraryState> {
  final InferenceApi _api;
  final TargetDB _db;
  final Ref _ref;
  final List<_QueuedTargetSeparation> _separationQueue = [];
  bool _drainingQueue = false;

  TargetLibraryNotifier(this._api, this._db, this._ref)
    : super(const TargetLibraryState()) {
    load();
  }

  AppLocalizations get _l10n =>
      lookupAppLocalizations(_ref.read(appLocaleProvider));

  Future<void> load() async {
    state = state.copyWith(isLoading: true);
    final items = await _db.loadAll();
    if (!mounted) return;
    state = state.copyWith(items: items, isLoading: false);
  }

  /// 直接批量保存干净人声到目标曲库，不经过引擎分离。
  Future<({List<TargetItem> added, List<String> failedNames})> addDirectFiles(
    List<TargetUploadEntry> entries,
  ) async {
    final added = <TargetItem>[];
    final failedNames = <String>[];
    Object? lastError;

    for (final entry in entries) {
      try {
        final item = await _db.addTarget(
          name: entry.name,
          vocalsPath: entry.filePath,
        );
        added.add(item);
      } catch (e, st) {
        lastError = e;
        failedNames.add(entry.name);
        debugPrint('[TargetLibrary] direct add failed (${entry.name}): $e\n$st');
      }
    }

    if (added.isNotEmpty) {
      await load();
    }
    if (mounted) {
      if (failedNames.isEmpty) {
        state = state.copyWith(clearError: true);
      } else {
        final message = lastError
            .toString()
            .replaceFirst(RegExp(r'^Exception:\s*'), '');
        state = state.copyWith(errorMessage: _l10n.targetAddFailed(message));
      }
    }
    return (added: added, failedNames: failedNames);
  }

  /// 将一首或多首歌曲加入后台分离队列，按入队顺序串行分离。
  List<String> enqueueSeparations(
    List<TargetUploadEntry> entries, {
    String separationModel = 'UVR-MDX-NET-Inst_HQ_3.onnx',
    String postprocess = 'both',
    bool autoOpenPanel = true,
  }) {
    if (entries.isEmpty) return const [];
    final taskQueue = _ref.read(enhanceTaskQueueProvider.notifier);
    final taskIds = taskQueue.enqueueExternalTasks([
      for (var i = 0; i < entries.length; i++)
        (
          name: entries[i].name,
          kind: EnhanceTaskKind.targetSeparate,
          autoOpenPanel: autoOpenPanel && i == 0,
        ),
    ]);

    for (var i = 0; i < entries.length; i++) {
      _separationQueue.add(
        _QueuedTargetSeparation(
          taskId: taskIds[i],
          entry: entries[i],
          separationModel: separationModel,
          postprocess: postprocess,
        ),
      );
    }
    if (mounted) {
      state = state.copyWith(
        pendingCount: _separationQueue.length,
        clearError: true,
      );
    }
    unawaited(_drainSeparationQueue());
    return taskIds;
  }

  /// 上传后在本机分离人声和伴奏，再把两轨加入目标曲库（单首兼容入口）。
  Future<TargetItem?> addFromFile(
    String filePath,
    String name, {
    bool separate = false,
    String separationModel = 'UVR-MDX-NET-Inst_HQ_3.onnx',
    String postprocess = 'both',
  }) async {
    final entry = TargetUploadEntry(name: name, filePath: filePath);
    if (!separate) {
      final result = await addDirectFiles([entry]);
      return result.added.isEmpty ? null : result.added.first;
    }

    final completer = Completer<TargetItem?>();
    final taskQueue = _ref.read(enhanceTaskQueueProvider.notifier);
    final taskId = taskQueue.enqueueExternalTasks([
      (
        name: name,
        kind: EnhanceTaskKind.targetSeparate,
        autoOpenPanel: false,
      ),
    ]).single;

    _separationQueue.add(
      _QueuedTargetSeparation(
        taskId: taskId,
        entry: entry,
        separationModel: separationModel,
        postprocess: postprocess,
        completer: completer,
      ),
    );
    if (mounted) {
      state = state.copyWith(
        pendingCount: _separationQueue.length,
        clearError: true,
      );
    }
    unawaited(_drainSeparationQueue());
    return completer.future;
  }

  Future<void> _drainSeparationQueue() async {
    if (_drainingQueue) return;
    _drainingQueue = true;
    final taskQueue = _ref.read(enhanceTaskQueueProvider.notifier);

    try {
      while (_separationQueue.isNotEmpty && mounted) {
        final job = _separationQueue.removeAt(0);
        var engineUnavailable = false;

        Future<void> runJob() async {
          if (!mounted) return;
          final initialProgress = _l10n.targetPreparing;
          state = state.copyWith(
            isProcessing: true,
            processingName: job.entry.name,
            progressMessage: initialProgress,
            pendingCount: _separationQueue.length,
            clearError: true,
          );
          taskQueue.startPendingTask(
            job.taskId,
            progressMessage: initialProgress,
          );

          try {
            if (await _api.fetchStatus() == null) {
              throw _TargetEngineUnavailable();
            }

            final item = await _separateAndSave(job, taskQueue);
            await load();
            taskQueue.completeExternalTask(job.taskId);
            job.completer?.complete(item);
          } on _TargetEngineUnavailable {
            engineUnavailable = true;
            final message = _l10n.targetEngineUnavailable;
            taskQueue.failExternalTask(job.taskId, message);
            job.completer?.complete(null);
            if (_separationQueue.isNotEmpty) {
              final remaining = List<_QueuedTargetSeparation>.from(
                _separationQueue,
              );
              _separationQueue.clear();
              taskQueue.failPendingTasks(
                remaining.map((r) => r.taskId),
                message,
              );
              for (final r in remaining) {
                r.completer?.complete(null);
              }
            }
            if (mounted) {
              state = state.copyWith(
                errorMessage: _l10n.targetAddFailed(message),
                pendingCount: 0,
              );
            }
          } catch (e, st) {
            debugPrint(
              '[TargetLibrary] add failed (${job.entry.name}): $e\n$st',
            );
            final message = e
                .toString()
                .replaceFirst(RegExp(r'^Exception:\s*'), '');
            taskQueue.failExternalTask(job.taskId, message);
            job.completer?.complete(null);
            if (mounted) {
              state = state.copyWith(
                errorMessage: _l10n.targetAddFailed(message),
              );
            }
          }
        }

        await taskQueue.runSerialized(runJob);
        if (engineUnavailable) break;
      }
    } finally {
      _drainingQueue = false;
      if (mounted) {
        state = state.copyWith(
          isProcessing: false,
          clearProcessing: true,
        );
      }
    }
  }

  Future<TargetItem> _separateAndSave(
    _QueuedTargetSeparation job,
    EnhanceTaskNotifier taskQueue,
  ) async {
    final deliveredPaths = <String, String>{};
    final encodedStems = <String, String>{};
    final filenames = <String, String>{};

    await for (final event in _api.separate(
      audioPath: job.entry.filePath,
      model: job.separationModel,
      postprocess: job.postprocess,
    )) {
      final type = event['type'] as String?;
      switch (type) {
        case 'progress':
          final msg = sseProgressText(_l10n, event['code'] as String?) ??
              (event['message'] as String? ?? _l10n.targetProcessing);
          if (mounted) {
            state = state.copyWith(progressMessage: msg);
          }
          taskQueue.updateTaskProgress(job.taskId, msg);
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
          'target_${entry.key.toLowerCase()}_${DateTime.now().microsecondsSinceEpoch}$ext',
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

    return _db.addTarget(
      name: job.entry.name,
      vocalsPath: vocalsPath,
      instrumentalPath: instrumentalPath,
      originalPath: job.entry.filePath,
    );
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
