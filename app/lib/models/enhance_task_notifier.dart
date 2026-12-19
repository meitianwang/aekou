import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
  final Ref _ref;

  EnhanceTaskNotifier(this._api, this._ref)
      : super(const EnhanceTaskQueueState());

  void enqueue({
    required String name,
    required String audioPath,
    List<String> tags = const [],
  }) {
    final id = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final task = EnhanceTask(
      id: id,
      name: name,
      audioPath: audioPath,
      tags: tags,
    );
    state = state.copyWith(tasks: [task, ...state.tasks]);
    unawaited(_run(id));
  }

  Future<void> _run(String id) async {
    _updateTask(id, (t) => t.copyWith(status: EnhanceTaskStatus.running));

    final task = state.tasks.firstWhere((t) => t.id == id);
    // Notifier 层无 BuildContext，按当前 locale 直接查表。
    final l10n = lookupAppLocalizations(_ref.read(appLocaleProvider));

    try {
      String? vocalsPath; // v3 路径交付
      String? vocalsB64; // v2 base64 回退
      final deliveredPaths = <String, String>{};
      final allStems = <String, String>{};

      await for (final event in _api.separate(
        audioPath: task.audioPath,
        model: 'UVR-MDX-NET-Inst_HQ_3.onnx',
        postprocess: 'both',
      )) {
        final type = event['type'] as String?;
        if (type == 'stem') {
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

      await _ref.read(timbreDbProvider).addTimbre(
        task.name,
        enhancedPath,
        tags: task.tags,
        isPureVocal: true,
      );

      _updateTask(id, (t) => t.copyWith(status: EnhanceTaskStatus.done));
      _ref.read(timbreLibraryProvider.notifier).load();
    } catch (e, st) {
      debugPrint('[EnhanceTask] id=$id failed: $e\n$st');

      try {
        await _ref.read(timbreDbProvider).addTimbre(
          task.name,
          task.audioPath,
          tags: task.tags,
          isPureVocal: false,
        );
        _ref.read(timbreLibraryProvider.notifier).load();
      } catch (_) {}

      _updateTask(id, (t) => t.copyWith(
        status: EnhanceTaskStatus.failed,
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
