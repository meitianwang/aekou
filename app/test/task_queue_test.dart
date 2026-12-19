import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aekou_app/l10n/app_localizations.dart';
import 'package:aekou_app/models/convert_notifier.dart';
import 'package:aekou_app/models/convert_state.dart';
import 'package:aekou_app/models/enhance_task_notifier.dart';
import 'package:aekou_app/models/enhance_task_state.dart';
import 'package:aekou_app/models/target_library_notifier.dart';
import 'package:aekou_app/services/history_db.dart';
import 'package:aekou_app/services/inference_api.dart';
import 'package:aekou_app/services/portal_api.dart';
import 'package:aekou_app/services/providers.dart';
import 'package:aekou_app/services/target_db.dart';
import 'package:aekou_app/widgets/enhance_task_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'ConvertNotifier reports running progress and completion into processing queue',
    () async {
      final root = await Directory.systemTemp.createTemp('aekou-queue-conv-');
      try {
        final timbreFile = File('${root.path}/timbre.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final melodyFile = File('${root.path}/melody.wav')
          ..writeAsBytesSync(_buildSilentWav());

        final convertGate = Completer<void>();
        final fakeApi = _StagedInferenceApi(root, convertGate: convertGate);
        final taskQueue = EnhanceTaskNotifier(fakeApi);
        final historyDb = HistoryDB.forTesting(Directory('${root.path}/hist'));
        final portalApi = PortalApi(
          directory: Directory('${root.path}/works'),
          durationReader: (_) async => 1,
        );

        var worksReloaded = 0;
        final observedProgress = <String?>[];
        taskQueue.addListener((s) {
          if (s.tasks.isNotEmpty) {
            observedProgress.add(s.tasks.first.progressMessage);
          }
        });

        final notifier = ConvertNotifier(
          fakeApi,
          historyDb,
          portalApi,
          () => lookupAppLocalizations(const Locale('zh')),
          taskQueue: taskQueue,
          onConversionCompleted: () => worksReloaded++,
          outputsDirectory: Directory('${root.path}/outputs'),
        );

        notifier.setOriginalTrack(timbreFile.path, '爱情转移');
        notifier.setMelody(melodyFile.path, '发如雪-翻唱.mp3');
        notifier.updateSepSettings(
          notifier.state.sepSettings.copyWith(targetEnabled: true),
        );

        final future = notifier.startConvert();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // While paused at convertGate, task must be visible as running in queue.
        expect(taskQueue.state.activeCount, 1);
        final runningTask = taskQueue.state.tasks.single;
        expect(runningTask.kind, EnhanceTaskKind.voiceConvert);
        expect(runningTask.name, '爱情转移 → 发如雪-翻唱.mp3');
        expect(runningTask.status, EnhanceTaskStatus.running);
        expect(runningTask.progressMessage, '正在转换声音（已完成 1 段）...');

        convertGate.complete();
        await future;

        expect(notifier.state.status, ConvertStatus.done);
        expect(worksReloaded, 1);
        expect(taskQueue.state.activeCount, 0);
        final completedTask = taskQueue.state.tasks.single;
        expect(completedTask.status, EnhanceTaskStatus.done);
        expect(completedTask.progressMessage, isNull);
        expect(
          observedProgress,
          containsAll([
            '准备处理...',
            '正在提取目标旋律人声...',
            '正在启动声音转换...',
            '正在转换声音（已完成 1 段）...',
          ]),
        );
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  test(
    'ConvertNotifier marks queue task failed on SSE error without fallbackSaved',
    () async {
      final root =
          await Directory.systemTemp.createTemp('aekou-queue-conv-err-');
      try {
        final timbreFile = File('${root.path}/timbre.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final melodyFile = File('${root.path}/melody.wav')
          ..writeAsBytesSync(_buildSilentWav());

        final fakeApi = _StagedInferenceApi(
          root,
          convertErrorMessage: '推理显存不足',
        );
        final taskQueue = EnhanceTaskNotifier(fakeApi);
        final notifier = ConvertNotifier(
          fakeApi,
          HistoryDB.forTesting(Directory('${root.path}/hist')),
          PortalApi(
            directory: Directory('${root.path}/works'),
            durationReader: (_) async => 1,
          ),
          () => lookupAppLocalizations(const Locale('zh')),
          taskQueue: taskQueue,
          outputsDirectory: Directory('${root.path}/outputs'),
        );

        notifier.setOriginalTrack(timbreFile.path, '爱情转移');
        notifier.setMelody(melodyFile.path, '发如雪');
        await notifier.startConvert();

        expect(notifier.state.status, ConvertStatus.error);
        expect(taskQueue.state.activeCount, 0);
        final failedTask = taskQueue.state.tasks.single;
        expect(failedTask.kind, EnhanceTaskKind.voiceConvert);
        expect(failedTask.status, EnhanceTaskStatus.failed);
        expect(failedTask.fallbackSaved, isFalse);
        expect(failedTask.errorMessage, '推理显存不足');
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  test(
    'TargetLibraryNotifier tracks stem separation in processing queue',
    () async {
      final root =
          await Directory.systemTemp.createTemp('aekou-queue-target-');
      try {
        final songFile = File('${root.path}/song.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final sepGate = Completer<void>();
        final fakeApi = _StagedInferenceApi(root, separateGate: sepGate);
        final targetDb = TargetDB.forTesting(Directory('${root.path}/targets'));

        final container = ProviderContainer(
          overrides: [
            inferenceApiProvider.overrideWithValue(fakeApi),
            targetDbProvider.overrideWithValue(targetDb),
          ],
        );
        addTearDown(container.dispose);

        final future = container.read(targetLibraryProvider.notifier).addFromFile(
              songFile.path,
              '青花瓷',
              separate: true,
            );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final runningQueue = container.read(enhanceTaskQueueProvider);
        expect(runningQueue.activeCount, 1);
        expect(runningQueue.tasks.single.kind, EnhanceTaskKind.targetSeparate);
        expect(runningQueue.tasks.single.name, '青花瓷');
        expect(
          runningQueue.tasks.single.progressMessage,
          '正在后处理人声...',
        );

        sepGate.complete();
        final item = await future;
        expect(item, isNotNull);

        final finishedQueue = container.read(enhanceTaskQueueProvider);
        expect(finishedQueue.activeCount, 0);
        expect(finishedQueue.tasks.single.status, EnhanceTaskStatus.done);
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  testWidgets(
    'EnhanceTaskPanel renders task kinds, live progress, and failure labels',
    (tester) async {
      final fakeApi = InferenceApi();
      final queueNotifier = EnhanceTaskNotifier(fakeApi);
      final runningId = queueNotifier.startExternalTask(
        name: '爱情转移 → 发如雪-翻唱.mp3',
        kind: EnhanceTaskKind.voiceConvert,
        progressMessage: '正在转换声音（已完成 2 段）...',
      );
      final doneTargetId = queueNotifier.startExternalTask(
        name: '晴天',
        kind: EnhanceTaskKind.targetSeparate,
      );
      queueNotifier.completeExternalTask(doneTargetId);

      final failedConvertId = queueNotifier.startExternalTask(
        name: '十年 → 富士山下',
        kind: EnhanceTaskKind.voiceConvert,
      );
      queueNotifier.failExternalTask(failedConvertId, '模型文件损坏');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            enhanceTaskQueueProvider.overrideWith((_) => queueNotifier),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: EnhanceTaskPanel(onClose: () {}),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('处理队列'), findsOneWidget);
      expect(find.text('爱情转移 → 发如雪-翻唱.mp3'), findsOneWidget);
      expect(find.text('调音转换 · 正在转换声音（已完成 2 段）...'), findsOneWidget);
      expect(find.text('曲库分离 · 完成'), findsOneWidget);
      expect(find.text('调音转换 · 失败'), findsOneWidget);
      expect(find.text('模型文件损坏'), findsOneWidget);

      // Dismiss completed/failed tasks leaves only the active task
      await tester.tap(find.text('清除已完成'));
      await tester.pump();

      expect(queueNotifier.state.tasks.map((t) => t.id).toList(), [runningId]);
      expect(find.text('爱情转移 → 发如雪-翻唱.mp3'), findsOneWidget);
      expect(find.text('晴天'), findsNothing);
      expect(find.text('十年 → 富士山下'), findsNothing);
    },
  );
}

class _StagedInferenceApi extends InferenceApi {
  final Directory root;
  final Completer<void>? convertGate;
  final Completer<void>? separateGate;
  final String? convertErrorMessage;
  int _seq = 0;

  _StagedInferenceApi(
    this.root, {
    this.convertGate,
    this.separateGate,
    this.convertErrorMessage,
  });

  @override
  Future<Map<String, dynamic>?> fetchStatus() async => const {'loaded': true};

  @override
  Stream<Map<String, dynamic>> separate({
    required String audioPath,
    String model = 'UVR-MDX-NET-Inst_HQ_3.onnx',
    String postprocess = '',
    String singleStem = '',
  }) async* {
    yield {'type': 'progress', 'code': 'separating'};
    yield {'type': 'progress', 'code': 'postprocessing'};
    if (separateGate != null) {
      await separateGate!.future;
    }
    final vocals = File('${root.path}/vocals_${_seq++}.wav')
      ..writeAsBytesSync(_buildSilentWav());
    final inst = File('${root.path}/inst_${_seq++}.wav')
      ..writeAsBytesSync(_buildSilentWav());
    yield {'type': 'stem', 'name': 'Vocals', 'path': vocals.path};
    yield {'type': 'stem', 'name': 'Instrumental', 'path': inst.path};
  }

  @override
  Stream<Map<String, dynamic>> convert({
    required String originalTrackPath,
    required String melodyPath,
    int diffusionSteps = 50,
    double lengthAdjust = 1.0,
    double inferenceCfgRate = 0.7,
    bool autoF0Adjust = false,
    int pitchShift = 0,
  }) async* {
    if (convertErrorMessage != null) {
      yield {'type': 'error', 'message': convertErrorMessage};
      return;
    }
    yield {'type': 'chunk'};
    if (convertGate != null) {
      await convertGate!.future;
    }
    final out = File('${root.path}/out_${_seq++}.wav')
      ..writeAsBytesSync(_buildSilentWav());
    yield {'type': 'done', 'path': out.path};
  }
}

Uint8List _buildSilentWav({
  double durationSeconds = 0.2,
  int sampleRate = 16000,
}) {
  final numSamples = (durationSeconds * sampleRate).round();
  final dataSize = numSamples * 2;
  final buffer = ByteData(44 + dataSize);

  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      buffer.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  buffer.setUint32(4, 36 + dataSize, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  buffer.setUint32(16, 16, Endian.little);
  buffer.setUint16(20, 1, Endian.little);
  buffer.setUint16(22, 1, Endian.little);
  buffer.setUint32(24, sampleRate, Endian.little);
  buffer.setUint32(28, sampleRate * 2, Endian.little);
  buffer.setUint16(32, 2, Endian.little);
  buffer.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  buffer.setUint32(40, dataSize, Endian.little);
  return buffer.buffer.asUint8List();
}
