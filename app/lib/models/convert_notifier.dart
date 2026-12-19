import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'convert_state.dart';
import 'engine_install_notifier.dart';
import 'enhance_task_notifier.dart';
import 'enhance_task_state.dart';
import 'mixer_notifier.dart';
import 'works_notifier.dart';
import '../config/l10n.dart';
import '../services/audio_mixer.dart';
import '../services/embedded_python.dart';
import '../services/inference_api.dart';
import '../services/history_db.dart';
import '../services/portal_api.dart';
import '../services/providers.dart';

class _SepCacheEntry {
  final String key;
  final String vocalsPath; // temp file path with extracted vocals
  final Map<String, String> allStemPaths; // stemName -> filePath

  _SepCacheEntry({
    required this.key,
    required this.vocalsPath,
    required this.allStemPaths,
  });
}

class _SeparationResult {
  final String vocalsPath;
  final Map<String, String> allStemPaths;
  _SeparationResult(this.vocalsPath, this.allStemPaths);
}

class ConvertNotifier extends StateNotifier<ConvertState> {
  final InferenceApi _api;
  final HistoryDB _historyDb;
  final PortalApi _portalApi;

  /// 按当前 locale 取文案（notifier 无 BuildContext）。
  final AppLocalizations Function() _l10n;
  final VoidCallback? _onEngineUnavailable;
  final VoidCallback? _onConversionCompleted;
  final void Function(ConvertState)? _onResultReady;
  final EnhanceTaskNotifier? _taskQueue;
  final Directory? _outputsDir;
  String? _activeTaskId;
  _SepCacheEntry? _sourceSepCache;
  _SepCacheEntry? _targetSepCache;

  ConvertNotifier(
    this._api,
    this._historyDb,
    this._portalApi,
    this._l10n, {
    VoidCallback? onEngineUnavailable,
    VoidCallback? onConversionCompleted,
    void Function(ConvertState)? onResultReady,
    EnhanceTaskNotifier? taskQueue,
    Directory? outputsDirectory,
  })  : _onEngineUnavailable = onEngineUnavailable,
        _onConversionCompleted = onConversionCompleted,
        _onResultReady = onResultReady,
        _taskQueue = taskQueue,
        _outputsDir = outputsDirectory,
        super(const ConvertState());

  void _updateProgress(
    String message, {
    ConvertStatus? status,
    int? chunksReceived,
  }) {
    state = state.copyWith(
      status: status,
      chunksReceived: chunksReceived,
      progressMessage: message,
    );
    final taskId = _activeTaskId;
    if (taskId != null && message.isNotEmpty) {
      _taskQueue?.updateTaskProgress(taskId, message);
    }
  }

  void setOriginalTrack(String path, String name) {
    if (state.originalTrackPath != path) {
      _sourceSepCache = null;
    }
    state = state.copyWith(
      originalTrackPath: path,
      originalTrackName: name,
      clearSourceVocals: true,
      clearResult: true,
      clearMergedResult: true,
    );
  }

  void clearOriginalTrack() {
    _sourceSepCache = null;
    state = state.copyWith(clearOriginalTrack: true, clearSourceVocals: true);
  }

  void setMelody(String path, String name, {String? instrumentalPath}) {
    if (state.melodyPath != path) {
      _targetSepCache = null;
    }
    state = state.copyWith(
      melodyPath: path,
      melodyName: name,
      targetInstrumentalPath: instrumentalPath,
      clearTargetInstrumental: instrumentalPath == null,
      clearTargetVocals: true,
      clearResult: true,
      clearMergedResult: true,
      mergeWithInstrumental:
          instrumentalPath == null ? false : null,
    );
  }

  void clearMelody() {
    _targetSepCache = null;
    state = state.copyWith(
      clearMelody: true,
      clearTargetVocals: true,
      clearTargetInstrumental: true,
      clearMergedResult: true,
    );
  }

  void setMergeInstrumental(bool value) {
    state = state.copyWith(mergeWithInstrumental: value);
  }

  void updateParams(ConvertParams params) {
    state = state.copyWith(params: params);
  }

  void updateSepSettings(SepSettings settings) {
    final disableMerge =
        !settings.targetEnabled && state.targetInstrumentalPath == null;
    state = state.copyWith(
      sepSettings: settings,
      clearSourceVocals: !settings.sourceEnabled,
      clearTargetVocals: !settings.targetEnabled,
      mergeWithInstrumental: disableMerge ? false : null,
    );
  }

  Future<void> startConvert() async {
    if (!state.canConvert) return;

    final initialProgress = _l10n().targetPreparing;
    final sourceLabel = (state.originalTrackName ?? '').trim();
    final targetLabel = (state.melodyName ?? '').trim();
    final taskName = (sourceLabel.isNotEmpty && targetLabel.isNotEmpty)
        ? '$sourceLabel → $targetLabel'
        : (targetLabel.isNotEmpty
            ? targetLabel
            : (sourceLabel.isNotEmpty ? sourceLabel : _l10n().tuning));
    final taskId = _taskQueue?.startExternalTask(
      name: taskName,
      kind: EnhanceTaskKind.voiceConvert,
      progressMessage: initialProgress,
    );
    _activeTaskId = taskId;

    state = state.copyWith(
      status: ConvertStatus.separating,
      chunksReceived: 0,
      clearResult: true,
      clearError: true,
      clearSourceVocals: true,
      clearTargetVocals: true,
      clearMergedResult: true,
      progressMessage: initialProgress,
    );

    try {
      // Step 1 & 2: Separate source and target if enabled
      final paths = await _runSeparationPhase();

      // Step 3: Convert
      await _runConversionPhase(paths.$1, paths.$2);

      if (state.status == ConvertStatus.done) {
        if (taskId != null) _taskQueue?.completeExternalTask(taskId);
        _onConversionCompleted?.call();
        _onResultReady?.call(state);
      } else if (state.status == ConvertStatus.error) {
        if (taskId != null) {
          _taskQueue?.failExternalTask(taskId, state.errorMessage);
        }
      }
    } on EngineUnavailableException {
      _onEngineUnavailable?.call();
      final errMsg = _l10n().errModelMissing;
      state = state.copyWith(
        status: ConvertStatus.error,
        errorMessage: errMsg,
        progressMessage: '',
      );
      if (taskId != null) _taskQueue?.failExternalTask(taskId, errMsg);
    } catch (e) {
      final errMsg = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      state = state.copyWith(
        status: ConvertStatus.error,
        errorMessage: errMsg,
        progressMessage: '',
      );
      if (taskId != null) _taskQueue?.failExternalTask(taskId, errMsg);
    } finally {
      if (_activeTaskId == taskId) {
        _activeTaskId = null;
      }
    }
  }

  /// Run vocal separation for source and/or target, returning actual paths.
  Future<(String, String)> _runSeparationPhase() async {
    final sep = state.sepSettings;
    var actualOriginalTrackPath = state.originalTrackPath!;
    var actualMelodyPath = state.melodyPath!;

    if (sep.sourceEnabled) {
      final result = await _ensureSeparated(
        state.originalTrackPath!, sep, 'source',
        _sourceSepCache, _l10n().progressSeparatingSource,
      );
      actualOriginalTrackPath = result.$1;
      _sourceSepCache = result.$2;
      state = state.copyWith(
        sourceStemPaths: result.$2.allStemPaths,
      );
    }

    if (sep.targetEnabled) {
      final result = await _ensureSeparated(
        state.melodyPath!, sep, 'target',
        _targetSepCache, _l10n().progressSeparatingTarget,
      );
      actualMelodyPath = result.$1;
      _targetSepCache = result.$2;
      state = state.copyWith(
        targetStemPaths: result.$2.allStemPaths,
      );
    }

    return (actualOriginalTrackPath, actualMelodyPath);
  }

  /// Ensure a track is separated, using cache if available.
  Future<(String, _SepCacheEntry)> _ensureSeparated(
    String audioPath,
    SepSettings sep,
    String label,
    _SepCacheEntry? cache,
    String progressMsg,
  ) async {
    final cacheKey = '$audioPath|${sep.model}|${sep.postprocess}';
    if (cache?.key == cacheKey) {
      return (cache!.vocalsPath, cache);
    }

    _updateProgress(progressMsg);
    final result = await _separateAudio(audioPath, sep.model, sep.postprocess, label);
    final entry = _SepCacheEntry(
      key: cacheKey,
      vocalsPath: result.vocalsPath,
      allStemPaths: result.allStemPaths,
    );
    return (result.vocalsPath, entry);
  }

  /// Run voice conversion and handle stream events.
  Future<void> _runConversionPhase(String originalPath, String melodyPath) async {
    _updateProgress(
      _l10n().progressStartingConversion,
      status: ConvertStatus.converting,
    );

    await for (final event in _api.convert(
      originalTrackPath: originalPath,
      melodyPath: melodyPath,
      diffusionSteps: state.params.diffusionSteps,
      lengthAdjust: state.params.effectiveLengthAdjust,
      inferenceCfgRate: state.params.inferenceCfgRate,
      autoF0Adjust: state.params.autoF0Adjust,
      pitchShift: state.params.pitchShift,
    )) {
      final type = event['type'] as String?;
      switch (type) {
        case 'progress':
          if (state.chunksReceived == 0) {
            _updateProgress(
              sseProgressText(_l10n(), event['code'] as String?) ??
                  _l10n().converting,
            );
          }
        case 'chunk':
          final nextCount = state.chunksReceived + 1;
          _updateProgress(
            _l10n().progressConvertingChunks(nextCount),
            chunksReceived: nextCount,
          );
        case 'done':
          await _saveConversionResult(event);
        case 'error':
          final code = event['code'] as String?;
          if (code == 'model_missing') {
            _onEngineUnavailable?.call();
          }
          state = state.copyWith(
            status: ConvertStatus.error,
            errorMessage: sseErrorText(_l10n(), code) ??
                event['message'] as String? ??
                _l10n().conversionFailed,
            progressMessage: '',
          );
          return;
      }
    }

    if (state.status == ConvertStatus.converting) {
      state = state.copyWith(
        status: ConvertStatus.error,
        errorMessage: _l10n().streamEndedUnexpectedly,
        progressMessage: '',
      );
    }
  }

  /// Save conversion result to file and history database.
  /// v3 引擎路径交付（event['path']）零拷贝；v2 回退 base64 解码落盘。
  Future<void> _saveConversionResult(Map<String, dynamic> event) async {
    final deliveredPath = event['path'] as String?;

    String filePath;
    List<int>? wavBytes;
    if (deliveredPath != null && await File(deliveredPath).exists()) {
      filePath = await _moveToOutputs(deliveredPath);
    } else {
      final wavB64 = event['audio'] as String?;
      if (wavB64 == null) {
        throw Exception(_l10n().enhanceNoAudioData);
      }
      wavBytes = base64Decode(wavB64);
      filePath = await _saveWav(wavBytes);
    }

    final instrumentalSource = state.targetInstrumentalPath ??
        (state.sepSettings.targetEnabled
            ? _findTargetInstrumentalPath(state.targetStemPaths)
            : null);

    String? mergedPath;
    if (state.mergeWithInstrumental && instrumentalSource != null) {
      _updateProgress(_l10n().progressMixingInstrumental);
      mergedPath = await AudioMixer.mix(
        vocalsPath: filePath,
        instrumentalPath: instrumentalSource,
        speed: state.params.lengthAdjust,
        outputDirectory: _outputsDir,
      );
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final histId = timestamp.toRadixString(36);
    String? instrumentalPath;
    if (instrumentalSource != null) {
      instrumentalPath = await _historyDb.saveInstrumental(
        histId,
        instrumentalSource,
      );
    }

    final item = HistoryItem(
      id: histId,
      timestamp: timestamp,
      sourceName: state.originalTrackName ?? '',
      targetName: state.melodyName ?? '',
      diffusionSteps: state.params.diffusionSteps,
      pitchShift: state.params.pitchShift,
      lengthAdjust: state.params.lengthAdjust,
      inferenceCfgRate: state.params.inferenceCfgRate,
      instrumentalPath: instrumentalPath,
    );
    if (wavBytes != null) {
      await _historyDb.addItem(item, wavBytes);
    } else {
      await _historyDb.addItemFromFile(item, filePath);
    }
    await _publishToWorks(item, filePath, instrumentalPath);

    if (mergedPath != null && instrumentalSource != null) {
      final mergedId = '${histId}_mix';
      final mergedInstrumental = await _historyDb.saveInstrumental(
        mergedId,
        instrumentalSource,
      );
      final mergedItem = HistoryItem(
        id: mergedId,
        timestamp: timestamp,
        sourceName: state.originalTrackName ?? '',
        targetName: '${state.melodyName ?? ''} · ${_l10n().withInstrumental}',
        diffusionSteps: state.params.diffusionSteps,
        pitchShift: state.params.pitchShift,
        lengthAdjust: state.params.lengthAdjust,
        inferenceCfgRate: state.params.inferenceCfgRate,
        instrumentalPath: mergedInstrumental,
      );
      await _historyDb.addItemFromFile(mergedItem, mergedPath);
      await _publishToWorks(
        mergedItem,
        mergedPath,
        null,
        withInstrumental: true,
      );
    }

    state = state.copyWith(
      status: ConvertStatus.done,
      resultFilePath: filePath,
      mergedFilePath: mergedPath,
      progressMessage: '',
    );
  }

  /// 转换结果同时写入本地作品库，保证“我的作品”无需手动发布也能看到。
  Future<void> _publishToWorks(
    HistoryItem item,
    String vocalsPath,
    String? instrumentalPath,
    {bool withInstrumental = false}
  ) async {
    try {
      final result = await _portalApi.publishWork(
        title: '${item.sourceName} → ${item.targetName}',
        sourceName: item.sourceName,
        targetName: item.targetName,
        vocalsFilePath: vocalsPath,
        instrumentalFilePath: instrumentalPath,
        withInstrumental: withInstrumental,
      );
      final workId = result['work']?['id'] as String?;
      if (workId != null) {
        await _historyDb.updateItem(
          item.copyWith(publishedWorkId: workId),
        );
      }
    } catch (e) {
      debugPrint('[Convert] Auto publish failed: $e');
    }
  }

  Future<Directory> _resolveOutputsDir() async {
    final override = _outputsDir;
    if (override != null) {
      await override.create(recursive: true);
      return override;
    }
    final dir = await getApplicationDocumentsDirectory();
    final outputDir = Directory(p.join(dir.path, 'aekou_outputs'));
    await outputDir.create(recursive: true);
    return outputDir;
  }

  /// 把交付到临时目录的产物移到 aekou_outputs（与 b64 链路同一归宿）。
  /// 同卷 rename 零拷贝；跨卷回退 copy+delete。
  Future<String> _moveToOutputs(String srcPath) async {
    final outputDir = await _resolveOutputsDir();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final destPath = p.join(outputDir.path, 'aekou_$timestamp.wav');
    try {
      await File(srcPath).rename(destPath);
    } on FileSystemException {
      await File(srcPath).copy(destPath);
      await File(srcPath).delete();
    }
    return destPath;
  }

  /// Separate audio file via /separate endpoint.
  /// v3 引擎直接交付文件路径（零拷贝）；v2 回退 base64，解码后
  /// 立即落盘 —— 两条链路最终都只持有文件路径。
  /// [label] is used to create unique filenames (e.g. 'source', 'target').
  Future<_SeparationResult> _separateAudio(
    String audioPath, String model, String postprocess, String label,
  ) async {
    String? vocalsStem;
    final deliveredPaths = <String, String>{}; // stemName -> 交付路径（v3）
    final allStems = <String, String>{}; // stemName -> base64（v2 回退）
    final allFilenames = <String, String>{}; // stemName -> filename

    await for (final event in _api.separate(
      audioPath: audioPath,
      model: model,
      postprocess: postprocess,
    )) {
      final type = event['type'] as String?;
      switch (type) {
        case 'progress':
          final code = event['code'] as String?;
          final stageFallback = label == 'source'
              ? _l10n().progressSeparatingSource
              : _l10n().progressSeparatingTarget;
          _updateProgress(
            code == 'separating'
                ? stageFallback
                : (sseProgressText(_l10n(), code) ?? stageFallback),
          );
        case 'stem':
          final name = event['name'] as String? ?? 'unknown';
          final filename = event['filename'] as String? ?? '$name.wav';
          final path = event['path'] as String?;
          if (path != null) {
            deliveredPaths[name] = path;
          } else {
            allStems[name] = event['audio'] as String;
          }
          allFilenames[name] = filename;
          // Identify vocals
          if (name.toLowerCase().contains('vocal') ||
              filename.toLowerCase().contains('vocal')) {
            vocalsStem = name;
          }
        case 'error':
          final code = event['code'] as String?;
          if (code == 'model_missing') {
            _onEngineUnavailable?.call();
          }
          final localized = sseErrorText(_l10n(), code);
          final detail = (event['message'] as String?)?.trim();
          final msg = (localized != null &&
                  detail != null &&
                  detail.isNotEmpty &&
                  code != 'model_missing' &&
                  code != 'cuda_oom')
              ? '$localized ($detail)'
              : (localized ?? detail ?? _l10n().errSeparationFailed);
          throw Exception(msg);
      }
    }

    if (allStems.isEmpty && deliveredPaths.isEmpty) {
      throw Exception(_l10n().targetNoAudio);
    }

    // Fallback: if no explicit vocals found, pick non-instrumental stem
    final stemNames = <String>{...deliveredPaths.keys, ...allStems.keys};
    if (vocalsStem == null) {
      for (final key in stemNames) {
        final lower = key.toLowerCase();
        if (!lower.contains('instrumental') && !lower.contains('accompaniment')) {
          vocalsStem = key;
          break;
        }
      }
      vocalsStem ??= stemNames.first;
    }

    final stemPaths = <String, String>{...deliveredPaths};

    // v2 回退：base64 stems 落盘到临时目录
    if (allStems.isNotEmpty) {
      final dir = await getApplicationDocumentsDirectory();
      final tempDir = Directory(p.join(dir.path, 'aekou_temp'));
      await tempDir.create(recursive: true);

      for (final entry in allStems.entries) {
        final stemName = entry.key;
        final filename = allFilenames[stemName] ?? '$stemName.wav';
        final ext = p.extension(filename).isNotEmpty ? p.extension(filename) : '.wav';
        final filePath = p.join(tempDir.path, '${label}_${stemName.toLowerCase()}$ext');
        await File(filePath).writeAsBytes(base64Decode(entry.value));
        stemPaths[stemName] = filePath;
      }
    }

    final vocalsPath = stemPaths[vocalsStem] ?? stemPaths.values.first;

    return _SeparationResult(vocalsPath, stemPaths);
  }

  /// Find the target melody's instrumental file path from separation results.
  /// Never fall back to source (timbre reference) stems — the reference track
  /// is a different recording and would pad or corrupt the converted song.
  String? _findTargetInstrumentalPath(Map<String, String>? targetStems) {
    if (targetStems == null) return null;
    for (final entry in targetStems.entries) {
      final key = entry.key.toLowerCase();
      if (key.contains('instrumental') || key.contains('accompaniment')) {
        return entry.value;
      }
    }
    return null;
  }

  Future<String> _saveWav(List<int> wavBytes) async {
    final outputDir = await _resolveOutputsDir();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final filePath = p.join(outputDir.path, 'aekou_$timestamp.wav');
    await File(filePath).writeAsBytes(wavBytes);
    return filePath;
  }

  void clearError() {
    state = state.copyWith(
      status: ConvertStatus.idle,
      clearError: true,
      progressMessage: '',
    );
  }

  void reset() {
    _sourceSepCache = null;
    _targetSepCache = null;
    state = const ConvertState();
  }
}

final convertProvider =
    StateNotifierProvider<ConvertNotifier, ConvertState>((ref) {
  final api = ref.read(inferenceApiProvider);
  final historyDb = ref.read(historyDbProvider);
  final portalApi = ref.read(portalApiProvider);
  return ConvertNotifier(
    api,
    historyDb,
    portalApi,
    () => lookupAppLocalizations(ref.read(appLocaleProvider)),
    taskQueue: ref.read(enhanceTaskQueueProvider.notifier),
    onConversionCompleted: () {
      ref.read(worksProvider.notifier).loadWorks();
    },
    onResultReady: (completed) {
      final playPath = completed.mergedFilePath ?? completed.resultFilePath;
      if (playPath != null) {
        ref.read(mixerProvider.notifier).loadTracks(
          originalStems: const {},
          aiVocalsPath: playPath,
          title: completed.melodyName ?? completed.originalTrackName,
          subtitle: completed.originalTrackName,
        );
      }
    },
    onEngineUnavailable: () {
      final notifier = ref.read(engineInstallProvider.notifier);
      notifier.showOverlay();
      notifier.installOnline();
    },
  );
});
