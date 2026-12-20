import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../config/l10n.dart';
import '../services/inference_api.dart';
import '../services/providers.dart';
import 'enhance_task_state.dart';
import 'timbre_library_notifier.dart';

class EnhanceTaskNotifier extends StateNotifier<EnhanceTaskQueueState> {
  final InferenceApi _api;
  final Ref? _ref;
  int _seq = 0;
  Future<void> _serialLock = Future.value();

  EnhanceTaskNotifier(this._api, [this._ref])
      : super(const EnhanceTaskQueueState());

  /// 跨模块串行执行入口，确保同一时刻只有一个推理/分离任务占用本地引擎。
  Future<T> runSerialized<T>(Future<T> Function() action) {
    final result = _serialLock.then((_) => action());
    _serialLock = result.then((_) {}, onError: (_) {});
    return result;
  }

  String _nextId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${_seq++}';

  void enqueue({
    required String name,
    required String audioPath,
    List<String> tags = const [],
  }) {
    final id = _nextId();
    final task = EnhanceTask(
      id: id,
      name: name,
      kind: EnhanceTaskKind.voiceEnhance,
      audioPath: audioPath,
      tags: tags,
      autoOpenPanel: true,
    );
    state = state.copyWith(tasks: [task, ...state.tasks]);
    unawaited(_run(id));
  }

  /// 注册由外部 Notifier/Dialog 驱动的处理任务（调音转换、目标曲库分离、音频提取、引擎下载）。
  String startExternalTask({
    required String name,
    required EnhanceTaskKind kind,
    String? progressMessage,
    bool autoOpenPanel = false,
  }) {
    final id = _nextId();
    final task = EnhanceTask(
      id: id,
      name: name,
      kind: kind,
      status: EnhanceTaskStatus.running,
      progressMessage: progressMessage,
      autoOpenPanel: autoOpenPanel,
    );
    state = state.copyWith(tasks: [task, ...state.tasks]);
    return id;
  }

  /// 批量追加等待执行的外部任务到队列头部，保持传入顺序（首项在最上方）。
  List<String> enqueueExternalTasks(
    List<({String name, EnhanceTaskKind kind, bool autoOpenPanel})> entries,
  ) {
    if (entries.isEmpty) return const [];
    final newTasks = <EnhanceTask>[];
    final ids = <String>[];
    for (final entry in entries) {
      final id = _nextId();
      ids.add(id);
      newTasks.add(
        EnhanceTask(
          id: id,
          name: entry.name,
          kind: entry.kind,
          status: EnhanceTaskStatus.pending,
          autoOpenPanel: entry.autoOpenPanel,
        ),
      );
    }
    state = state.copyWith(tasks: [...newTasks, ...state.tasks]);
    return ids;
  }

  /// 将等待中的任务切换为运行中。
  void startPendingTask(String id, {String? progressMessage}) {
    _updateTask(
      id,
      (t) => t.copyWith(
        status: EnhanceTaskStatus.running,
        progressMessage: progressMessage,
        clearProgress: progressMessage == null || progressMessage.isEmpty,
        clearError: true,
      ),
    );
  }

  /// 批量将指定任务标记为失败（用于引擎未启动等批次级中止场景）。
  void failPendingTasks(Iterable<String> ids, String? errorMessage) {
    final idSet = ids.toSet();
    if (idSet.isEmpty || !mounted) return;
    state = state.copyWith(
      tasks: state.tasks
          .map(
            (t) => idSet.contains(t.id)
                ? t.copyWith(
                    status: EnhanceTaskStatus.failed,
                    clearProgress: true,
                    errorMessage: errorMessage,
                  )
                : t,
          )
          .toList(),
    );
  }

  void updateTaskProgress(String id, String? progressMessage) {
    _updateTask(
      id,
      (t) => t.copyWith(
        progressMessage: progressMessage,
        clearProgress: progressMessage == null || progressMessage.isEmpty,
      ),
    );
  }

  void completeExternalTask(String id) {
    _updateTask(
      id,
      (t) => t.copyWith(
        status: EnhanceTaskStatus.done,
        clearProgress: true,
        clearError: true,
      ),
    );
  }

  void failExternalTask(String id, String? errorMessage) {
    _updateTask(
      id,
      (t) => t.copyWith(
        status: EnhanceTaskStatus.failed,
        clearProgress: true,
        errorMessage: errorMessage,
      ),
    );
  }

  Future<void> _run(String id) async {
    final locale = _ref?.read(appLocaleProvider) ?? const Locale('zh');
    // Notifier 层无 BuildContext，按当前 locale 直接查表。
    final l10n = lookupAppLocalizations(locale);
    _updateTask(
      id,
      (t) => t.copyWith(
        status: EnhanceTaskStatus.running,
        progressMessage: l10n.targetPreparing,
      ),
    );

    final task = state.tasks.firstWhere((t) => t.id == id);

    try {
      String? vocalsPath; // v3 路径交付
      String? vocalsB64; // v2 base64 回退
      final deliveredPaths = <String, String>{};
      final allStems = <String, String>{};

      await for (final event in _api.separate(
        audioPath: task.audioPath!,
        model: 'UVR-MDX-NET-Inst_HQ_3.onnx',
        postprocess: 'both',
      )) {
        final type = event['type'] as String?;
        if (type == 'progress') {
          final msg = sseProgressText(l10n, event['code'] as String?);
          if (msg != null && msg.isNotEmpty) {
            updateTaskProgress(id, msg);
          }
        } else if (type == 'stem') {
          final name = event['name'] as String? ?? 'unknown';
          final path = event['path'] as String?;
          if (path != null) {
            deliveredPaths[name] = path;
            if (name.toLowerCase().contains('vocal')) vocalsPath = path;
          } else {
            final audio = event['audio'] as String;
            allStems[name] = audio;
            if (name.toLowerCase().contains('vocal')) vocalsB64 = audio;
          }
        } else if (type == 'error') {
          throw Exception(sseErrorText(l10n, event['code'] as String?) ??
              event['message'] as String? ??
              l10n.enhanceFailed);
        }
      }

      vocalsPath ??= deliveredPaths.values.firstOrNull;
      if (vocalsB64 == null && allStems.isNotEmpty) {
        vocalsB64 = allStems.values.first;
      }
      if (vocalsPath == null && vocalsB64 == null) {
        throw Exception(l10n.enhanceNoAudioData);
      }

      final String enhancedPath;
      if (vocalsPath != null) {
        // v3：产物已在本地临时目录，addTimbre 会 copy 进音色库
        enhancedPath = vocalsPath;
      } else {
        final dir = await getApplicationDocumentsDirectory();
        final tempDir = Directory(p.join(dir.path, 'aekou_temp'));
        await tempDir.create(recursive: true);
        final ts = DateTime.now().millisecondsSinceEpoch;
        enhancedPath = p.join(tempDir.path, 'enhanced_$ts.wav');
        await File(enhancedPath).writeAsBytes(base64Decode(vocalsB64!));
      }

      if (_ref != null) {
        await _ref.read(timbreDbProvider).addTimbre(
          task.name,
          enhancedPath,
          tags: task.tags,
          isPureVocal: true,
        );
        _ref.read(timbreLibraryProvider.notifier).load();
      }

      _updateTask(
        id,
        (t) => t.copyWith(status: EnhanceTaskStatus.done, clearProgress: true),
      );
    } catch (e, st) {
      debugPrint('[EnhanceTask] id=$id failed: $e\n$st');

      var savedFallback = false;
      if (_ref != null && task.audioPath != null) {
        try {
          await _ref.read(timbreDbProvider).addTimbre(
            task.name,
            task.audioPath!,
            tags: task.tags,
            isPureVocal: false,
          );
          _ref.read(timbreLibraryProvider.notifier).load();
          savedFallback = true;
        } catch (_) {}
      }

      _updateTask(id, (t) => t.copyWith(
        status: EnhanceTaskStatus.failed,
        fallbackSaved: savedFallback,
        clearProgress: true,
        errorMessage: e.toString().replaceFirst(RegExp(r'^Exception:\s*'), ''),
      ));
    }
  }

  void dismissCompleted() {
    state = state.copyWith(
      tasks: state.tasks
          .where((t) =>
              t.status == EnhanceTaskStatus.pending ||
              t.status == EnhanceTaskStatus.running)
          .toList(),
    );
  }

  void _updateTask(String id, EnhanceTask Function(EnhanceTask) updater) {
    if (!mounted) return;
    state = state.copyWith(
      tasks: state.tasks.map((t) => t.id == id ? updater(t) : t).toList(),
    );
  }
}

final enhanceTaskQueueProvider =
    StateNotifierProvider<EnhanceTaskNotifier, EnhanceTaskQueueState>((ref) {
  final api = ref.read(inferenceApiProvider);
  return EnhanceTaskNotifier(api, ref);
});
