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
import 'package:aekou_app/screens/studio/studio_screen.dart';
import 'package:aekou_app/screens/targets/target_library_screen.dart';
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

  test(
    'TargetLibraryNotifier.addDirectFiles saves multiple files without ID collision',
    () async {
      final root =
          await Directory.systemTemp.createTemp('aekou-target-direct-');
      try {
        final paths = [
          '${root.path}/song_a.wav',
          '${root.path}/song_b.wav',
          '${root.path}/song_c.wav',
        ];
        for (final path in paths) {
          File(path).writeAsBytesSync(_buildSilentWav());
        }
        final targetDb = TargetDB.forTesting(Directory('${root.path}/targets'));
        final container = ProviderContainer(
          overrides: [
            inferenceApiProvider.overrideWithValue(_StagedInferenceApi(root)),
            targetDbProvider.overrideWithValue(targetDb),
          ],
        );
        addTearDown(container.dispose);

        final result = await container
            .read(targetLibraryProvider.notifier)
            .addDirectFiles([
              TargetUploadEntry(name: '白月光与朱砂痣', filePath: paths[0]),
              TargetUploadEntry(name: '春风吹', filePath: paths[1]),
              TargetUploadEntry(name: '发如雪', filePath: paths[2]),
            ]);

        expect(result.failedNames, isEmpty);
        expect(result.added.length, 3);
        expect(result.added.map((e) => e.id).toSet().length, 3);
        expect(result.added.map((e) => e.vocalsFile).toSet().length, 3);
        final stored = await targetDb.loadAll();
        expect(
          stored.map((e) => e.name).toSet(),
          {'白月光与朱砂痣', '春风吹', '发如雪'},
        );
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  test(
    'TargetLibraryNotifier.enqueueSeparations runs queued songs sequentially and isolates failures',
    () async {
      final root =
          await Directory.systemTemp.createTemp('aekou-target-batch-sep-');
      try {
        final pathA = '${root.path}/a.wav';
        final pathB = '${root.path}/b.wav';
        final pathC = '${root.path}/c.wav';
        for (final path in [pathA, pathB, pathC]) {
          File(path).writeAsBytesSync(_buildSilentWav());
        }

        final gateA = Completer<void>();
        final gateC = Completer<void>();
        var activeSeparations = 0;
        var maxConcurrentSeparations = 0;
        final startedOrder = <String>[];

        final fakeApi = _StagedInferenceApi(
          root,
          separateGatesByPath: {pathA: gateA, pathC: gateC},
          failSeparatePaths: {pathB},
          onSeparateStart: (path) {
            startedOrder.add(path);
            activeSeparations++;
            if (activeSeparations > maxConcurrentSeparations) {
              maxConcurrentSeparations = activeSeparations;
            }
          },
          onSeparateEnd: (_) => activeSeparations--,
        );
        final targetDb = TargetDB.forTesting(Directory('${root.path}/targets'));
        final container = ProviderContainer(
          overrides: [
            inferenceApiProvider.overrideWithValue(fakeApi),
            targetDbProvider.overrideWithValue(targetDb),
          ],
        );
        addTearDown(container.dispose);

        final ids = container
            .read(targetLibraryProvider.notifier)
            .enqueueSeparations([
              TargetUploadEntry(name: '白月光', filePath: pathA),
              TargetUploadEntry(name: '损坏文件', filePath: pathB),
              TargetUploadEntry(name: '关山酒', filePath: pathC),
            ]);

        expect(ids.length, 3);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // Song A running, B and C pending in order at top of queue.
        final q1 = container.read(enhanceTaskQueueProvider);
        expect(q1.activeCount, 3);
        expect(q1.tasks.map((t) => t.name).toList(), ['白月光', '损坏文件', '关山酒']);
        expect(q1.tasks.map((t) => t.status).toList(), [
          EnhanceTaskStatus.running,
          EnhanceTaskStatus.pending,
          EnhanceTaskStatus.pending,
        ]);
        expect(q1.tasks.first.autoOpenPanel, isTrue);
        expect(q1.tasks[1].autoOpenPanel, isFalse);
        expect(container.read(targetLibraryProvider).pendingCount, 2);

        // Complete A -> B runs & fails -> C automatically starts.
        gateA.complete();
        await Future<void>.delayed(const Duration(milliseconds: 40));

        final q2 = container.read(enhanceTaskQueueProvider);
        expect(q2.tasks.map((t) => t.status).toList(), [
          EnhanceTaskStatus.done,
          EnhanceTaskStatus.failed,
          EnhanceTaskStatus.running,
        ]);
        expect(q2.tasks[1].errorMessage, contains('分离失败'));
        expect(container.read(targetLibraryProvider).pendingCount, 0);

        gateC.complete();
        await Future<void>.delayed(const Duration(milliseconds: 40));

        final q3 = container.read(enhanceTaskQueueProvider);
        expect(q3.activeCount, 0);
        expect(q3.tasks.map((t) => t.status).toList(), [
          EnhanceTaskStatus.done,
          EnhanceTaskStatus.failed,
          EnhanceTaskStatus.done,
        ]);
        expect(maxConcurrentSeparations, 1);
        expect(startedOrder, [pathA, pathB, pathC]);

        final libState = container.read(targetLibraryProvider);
        expect(libState.isProcessing, isFalse);
        expect(libState.pendingCount, 0);
        expect(libState.items.map((e) => e.name).toSet(), {'白月光', '关山酒'});
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  test(
    'TargetLibraryNotifier.enqueueSeparations fails remaining tasks when engine unavailable',
    () async {
      final root =
          await Directory.systemTemp.createTemp('aekou-target-no-engine-');
      try {
        final fakeApi = _StagedInferenceApi(root, statusAvailable: false);
        final targetDb = TargetDB.forTesting(Directory('${root.path}/targets'));
        final container = ProviderContainer(
          overrides: [
            inferenceApiProvider.overrideWithValue(fakeApi),
            targetDbProvider.overrideWithValue(targetDb),
          ],
        );
        addTearDown(container.dispose);

        container.read(targetLibraryProvider.notifier).enqueueSeparations([
          TargetUploadEntry(name: '一', filePath: '${root.path}/1.wav'),
          TargetUploadEntry(name: '二', filePath: '${root.path}/2.wav'),
          TargetUploadEntry(name: '三', filePath: '${root.path}/3.wav'),
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 40));

        final queue = container.read(enhanceTaskQueueProvider);
        expect(queue.activeCount, 0);
        expect(
          queue.tasks.every((t) => t.status == EnhanceTaskStatus.failed),
          isTrue,
        );
        expect(container.read(targetLibraryProvider).isProcessing, isFalse);
        expect(container.read(targetLibraryProvider).pendingCount, 0);
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  testWidgets(
    'TargetUploadDialog supports picking multiple files, deduplicating, removing, and queueing',
    (tester) async {
      TargetUploadRequest? submitted;
      var pickCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  submitted = await showDialog<TargetUploadRequest>(
                    context: context,
                    builder: (_) => TargetUploadDialog(
                      onPickFiles: () async {
                        pickCount++;
                        if (pickCount == 1) {
                          return [
                            (path: '/tmp/a.m4a', name: '白月光与朱砂痣-翻唱.m4a'),
                            (path: '/tmp/b.mp3', name: '春风吹-翻唱.mp3'),
                          ];
                        }
                        return [
                          // Duplicate should be ignored
                          (path: '/tmp/a.m4a', name: '白月光与朱砂痣-翻唱.m4a'),
                          (path: '/tmp/c.mp3', name: '发如雪-翻唱.mp3'),
                        ];
                      },
                    ),
                  );
                },
                child: const Text('打开弹窗'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('打开弹窗'));
      await tester.pumpAndSettle();

      // First pick: 2 files
      await tester.tap(find.text('上传目标歌曲'));
      await tester.pumpAndSettle();
      expect(find.text('已选择 2 个文件'), findsOneWidget);
      expect(find.text('白月光与朱砂痣-翻唱'), findsOneWidget);
      expect(find.text('春风吹-翻唱'), findsOneWidget);
      expect(find.text('保存 (2)'), findsOneWidget);
      expect(find.text('目标歌曲名称'), findsNothing);

      // Second pick: 1 duplicate + 1 new => 3 files
      await tester.tap(find.text('继续添加音频'));
      await tester.pumpAndSettle();
      expect(find.text('已选择 3 个文件'), findsOneWidget);
      expect(find.text('发如雪-翻唱'), findsOneWidget);

      // Remove second item ("春风吹-翻唱")
      await tester.tap(find.byIcon(Icons.close_rounded).at(1));
      await tester.pumpAndSettle();
      expect(find.text('已选择 2 个文件'), findsOneWidget);
      expect(find.text('春风吹-翻唱'), findsNothing);

      // Enable separation -> button switches to "加入队列 (2)"
      await tester.tap(find.text('分离人声和伴奏'));
      await tester.pumpAndSettle();
      expect(find.text('加入队列 (2)'), findsOneWidget);

      await tester.tap(find.text('加入队列 (2)'));
      await tester.pumpAndSettle();

      expect(submitted, isNotNull);
      expect(submitted!.separate, isTrue);
      expect(
        submitted!.items.map((e) => (e.name, e.filePath)).toList(),
        [
          ('白月光与朱砂痣-翻唱', '/tmp/a.m4a'),
          ('发如雪-翻唱', '/tmp/c.mp3'),
        ],
      );
    },
  );

  test(
    'ConvertNotifier.enqueueConvert snapshots params, runs sequentially, and isolates failures',
    () async {
      final root =
          await Directory.systemTemp.createTemp('aekou-conv-batch-');
      try {
        final timbreA = File('${root.path}/timbre_a.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final timbreB = File('${root.path}/timbre_b.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final melodyA = File('${root.path}/melody_a.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final melodyB = File('${root.path}/melody_b.wav')
          ..writeAsBytesSync(_buildSilentWav());

        final gateA = Completer<void>();
        final gateB = Completer<void>();
        var activeCount = 0;
        var maxConcurrent = 0;

        final fakeApi = _StagedInferenceApi(
          root,
          convertGatesByMelody: {melodyA.path: gateA, melodyB.path: gateB},
          failConvertMelodies: {melodyA.path},
          onConvertStart: () {
            activeCount++;
            if (activeCount > maxConcurrent) maxConcurrent = activeCount;
          },
          onConvertEnd: () => activeCount--,
        );
        final taskQueue = EnhanceTaskNotifier(fakeApi);
        final historyDb = HistoryDB.forTesting(Directory('${root.path}/hist'));
        final portalApi = PortalApi(
          directory: Directory('${root.path}/works'),
          durationReader: (_) async => 1,
        );
        final notifier = ConvertNotifier(
          fakeApi,
          historyDb,
          portalApi,
          () => lookupAppLocalizations(const Locale('zh')),
          taskQueue: taskQueue,
          outputsDirectory: Directory('${root.path}/outputs'),
        );

        // Enqueue song A with pitch -1, speed 1.0
        notifier.setOriginalTrack(timbreA.path, '爱情转移');
        notifier.setMelody(melodyA.path, '鸳鸯戏');
        notifier.updateParams(
          notifier.state.params.copyWith(pitchShift: -1, lengthAdjust: 1.0),
        );
        final nameA = notifier.enqueueConvert();
        expect(nameA, '爱情转移 → 鸳鸯戏');
        expect(notifier.state.canConvert, isTrue);

        // Immediately switch to song B with pitch +2, speed 1.25 while A runs
        notifier.setOriginalTrack(timbreB.path, '十年');
        notifier.setMelody(melodyB.path, '晴天');
        notifier.updateParams(
          notifier.state.params.copyWith(pitchShift: 2, lengthAdjust: 1.25),
        );
        final nameB = notifier.enqueueConvert();
        expect(nameB, '十年 → 晴天');

        await Future<void>.delayed(const Duration(milliseconds: 30));

        // A running, B pending; switching state did not block or corrupt A.
        expect(taskQueue.state.activeCount, 2);
        EnhanceTask taskByName(String name) =>
            taskQueue.state.tasks.firstWhere((t) => t.name == name);
        expect(taskByName('爱情转移 → 鸳鸯戏').status, EnhanceTaskStatus.running);
        expect(taskByName('十年 → 晴天').status, EnhanceTaskStatus.pending);

        gateA.complete();
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(taskByName('爱情转移 → 鸳鸯戏').status, EnhanceTaskStatus.failed);
        expect(taskByName('十年 → 晴天').status, EnhanceTaskStatus.running);

        gateB.complete();
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(taskQueue.state.activeCount, 0);
        expect(taskByName('爱情转移 → 鸳鸯戏').status, EnhanceTaskStatus.failed);
        expect(taskByName('十年 → 晴天').status, EnhanceTaskStatus.done);
        expect(maxConcurrent, 1);

        expect(fakeApi.recordedConverts.length, 2);
        expect(fakeApi.recordedConverts[0].originalPath, timbreA.path);
        expect(fakeApi.recordedConverts[0].melodyPath, melodyA.path);
        expect(fakeApi.recordedConverts[0].pitchShift, -1);
        expect(fakeApi.recordedConverts[0].lengthAdjust, closeTo(1.0, 1e-9));

        expect(fakeApi.recordedConverts[1].originalPath, timbreB.path);
        expect(fakeApi.recordedConverts[1].melodyPath, melodyB.path);
        expect(fakeApi.recordedConverts[1].pitchShift, 2);
        expect(fakeApi.recordedConverts[1].lengthAdjust, closeTo(0.8, 1e-9));

        final works = await portalApi.fetchWorks();
        expect(works.length, 1);
        expect(works.single['title'], '十年 → 晴天');
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  test(
    'Target separation and Studio conversion serialize through shared queue lock',
    () async {
      final root =
          await Directory.systemTemp.createTemp('aekou-shared-queue-');
      try {
        final songFile = File('${root.path}/song.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final timbreFile = File('${root.path}/timbre.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final melodyFile = File('${root.path}/melody.wav')
          ..writeAsBytesSync(_buildSilentWav());

        final sepGate = Completer<void>();
        final convGate = Completer<void>();
        var activeEngineOps = 0;
        var maxActiveEngineOps = 0;

        final fakeApi = _StagedInferenceApi(
          root,
          separateGate: sepGate,
          convertGate: convGate,
          onSeparateStart: (_) {
            activeEngineOps++;
            if (activeEngineOps > maxActiveEngineOps) {
              maxActiveEngineOps = activeEngineOps;
            }
          },
          onSeparateEnd: (_) => activeEngineOps--,
          onConvertStart: () {
            activeEngineOps++;
            if (activeEngineOps > maxActiveEngineOps) {
              maxActiveEngineOps = activeEngineOps;
            }
          },
          onConvertEnd: () => activeEngineOps--,
        );
        final targetDb = TargetDB.forTesting(Directory('${root.path}/targets'));
        final historyDb = HistoryDB.forTesting(Directory('${root.path}/hist'));
        final portalApi = PortalApi(
          directory: Directory('${root.path}/works'),
          durationReader: (_) async => 1,
        );

        final container = ProviderContainer(
          overrides: [
            inferenceApiProvider.overrideWithValue(fakeApi),
            targetDbProvider.overrideWithValue(targetDb),
            historyDbProvider.overrideWithValue(historyDb),
            portalApiProvider.overrideWithValue(portalApi),
          ],
        );
        addTearDown(container.dispose);

        container.read(targetLibraryProvider.notifier).enqueueSeparations([
          TargetUploadEntry(name: '目标A', filePath: songFile.path),
        ]);
        final convNotifier = container.read(convertProvider.notifier);
        convNotifier.setOriginalTrack(timbreFile.path, '音色A');
        convNotifier.setMelody(melodyFile.path, '旋律A');
        convNotifier.enqueueConvert();

        await Future<void>.delayed(const Duration(milliseconds: 30));

        final midQueue = container.read(enhanceTaskQueueProvider);
        expect(
          midQueue.tasks
              .where((t) => t.status == EnhanceTaskStatus.running)
              .length,
          1,
        );
        expect(
          midQueue.tasks
              .where((t) => t.status == EnhanceTaskStatus.pending)
              .length,
          1,
        );

        sepGate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        convGate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 40));

        expect(maxActiveEngineOps, 1);
        expect(container.read(enhanceTaskQueueProvider).activeCount, 0);
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  testWidgets(
    'StudioScreen enqueues conversion without locking the button or showing blocking progress bar',
    (tester) async {
      final root = Directory.systemTemp.createTempSync('aekou-studio-ui-');
      try {
        final timbreFile = File('${root.path}/timbre.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final melodyFile = File('${root.path}/melody.wav')
          ..writeAsBytesSync(_buildSilentWav());
        final sepGate = Completer<void>();
        final fakeApi = _StagedInferenceApi(
          root,
          separateGate: sepGate,
          convertErrorMessage: '测试中断',
        );
        final historyDb = HistoryDB.forTesting(Directory('${root.path}/hist'));
        final portalApi = PortalApi(
          directory: Directory('${root.path}/works'),
          durationReader: (_) async => 1,
        );

        final container = ProviderContainer(
          overrides: [
            inferenceApiProvider.overrideWithValue(fakeApi),
            historyDbProvider.overrideWithValue(historyDb),
            portalApiProvider.overrideWithValue(portalApi),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(convertProvider.notifier);
        notifier.setOriginalTrack(timbreFile.path, '爱情转移');
        notifier.setMelody(melodyFile.path, '鸳鸯戏');
        notifier.updateSepSettings(
          notifier.state.sepSettings.copyWith(sourceEnabled: true),
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('zh'),
              home: const StudioScreen(),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('开始转换'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));

        // Task is running in queue, but Studio button stays active and unlocked.
        expect(container.read(enhanceTaskQueueProvider).activeCount, 1);
        expect(find.text('分离中...'), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.text('开始转换'), findsOneWidget);
        expect(
          container.read(appToastProvider)?.title,
          '已加入调音队列',
        );

        // Button can be tapped again immediately to add another queued job.
        await tester.tap(find.text('开始转换'));
        await tester.pump();
        expect(container.read(enhanceTaskQueueProvider).activeCount, 2);

        sepGate.complete();
        await tester.pump();
      } finally {
        if (root.existsSync()) {
          root.deleteSync(recursive: true);
        }
      }
    },
  );
}

class _StagedInferenceApi extends InferenceApi {
  final Directory root;
  final Completer<void>? convertGate;
  final Completer<void>? separateGate;
  final Map<String, Completer<void>> separateGatesByPath;
  final Map<String, Completer<void>> convertGatesByMelody;
  final Set<String> failSeparatePaths;
  final Set<String> failConvertMelodies;
  final bool statusAvailable;
  final void Function(String path)? onSeparateStart;
  final void Function(String path)? onSeparateEnd;
  final VoidCallback? onConvertStart;
  final VoidCallback? onConvertEnd;
  final String? convertErrorMessage;
  final List<
    ({
      String originalPath,
      String melodyPath,
      int pitchShift,
      double lengthAdjust,
    })
  > recordedConverts = [];
  int _seq = 0;

  _StagedInferenceApi(
    this.root, {
    this.convertGate,
    this.separateGate,
    this.separateGatesByPath = const {},
    this.convertGatesByMelody = const {},
    this.failSeparatePaths = const {},
    this.failConvertMelodies = const {},
    this.statusAvailable = true,
    this.onSeparateStart,
    this.onSeparateEnd,
    this.onConvertStart,
    this.onConvertEnd,
    this.convertErrorMessage,
  });

  @override
  Future<Map<String, dynamic>?> fetchStatus() async =>
      statusAvailable ? const {'loaded': true} : null;

  @override
  Stream<Map<String, dynamic>> separate({
    required String audioPath,
    String model = 'UVR-MDX-NET-Inst_HQ_3.onnx',
    String postprocess = '',
    String singleStem = '',
  }) async* {
    onSeparateStart?.call(audioPath);
    try {
      yield {'type': 'progress', 'code': 'separating'};
      yield {'type': 'progress', 'code': 'postprocessing'};
      if (failSeparatePaths.contains(audioPath)) {
        yield {'type': 'error', 'message': '分离失败'};
        return;
      }
      final pathGate = separateGatesByPath[audioPath];
      if (pathGate != null) {
        await pathGate.future;
      } else if (separateGate != null) {
        await separateGate!.future;
      }
      final vocals = File('${root.path}/vocals_${_seq++}.wav')
        ..writeAsBytesSync(_buildSilentWav());
      final inst = File('${root.path}/inst_${_seq++}.wav')
        ..writeAsBytesSync(_buildSilentWav());
      yield {'type': 'stem', 'name': 'Vocals', 'path': vocals.path};
      yield {'type': 'stem', 'name': 'Instrumental', 'path': inst.path};
    } finally {
      onSeparateEnd?.call(audioPath);
    }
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
    recordedConverts.add((
      originalPath: originalTrackPath,
      melodyPath: melodyPath,
      pitchShift: pitchShift,
      lengthAdjust: lengthAdjust,
    ));
    onConvertStart?.call();
    try {
      final melodyGate = convertGatesByMelody[melodyPath];
      if (melodyGate != null) {
        await melodyGate.future;
      }
      if (convertErrorMessage != null ||
          failConvertMelodies.contains(melodyPath)) {
        yield {'type': 'error', 'message': convertErrorMessage ?? '转换失败'};
        return;
      }
      yield {'type': 'chunk'};
      if (convertGate != null) {
        await convertGate!.future;
      }
      final out = File('${root.path}/out_${_seq++}.wav')
        ..writeAsBytesSync(_buildSilentWav());
      yield {'type': 'done', 'path': out.path};
    } finally {
      onConvertEnd?.call();
    }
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
