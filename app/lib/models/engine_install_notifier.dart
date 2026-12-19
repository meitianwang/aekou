import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../config/l10n.dart';
import '../services/embedded_python.dart';
import '../services/model_installer.dart';
import '../services/providers.dart';
import 'enhance_task_notifier.dart';
import 'enhance_task_state.dart';
import 'manifest.dart';

String formatInstallBytes(int bytes) {
  if (bytes >= 1000 * 1000 * 1000) {
    return '${(bytes / (1000 * 1000 * 1000)).toStringAsFixed(2)} GB';
  }
  if (bytes >= 1000 * 1000) {
    return '${(bytes / (1000 * 1000)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1000) {
    return '${(bytes / 1000).toStringAsFixed(0)} KB';
  }
  return '$bytes B';
}

String formatInstallProgressText(
  AppLocalizations l10n,
  InstallProgress? progress,
) {
  if (progress == null || progress.filesTotal == 0) {
    return l10n.enginePhasePreparing;
  }
  if (progress.phase == 'extract') {
    return l10n.enginePhaseExtract;
  }
  if (progress.phase == 'copy') {
    return l10n.enginePhaseCopy(
      progress.filesDone + 1 > progress.filesTotal
          ? progress.filesTotal
          : progress.filesDone + 1,
      progress.filesTotal,
    );
  }
  final name = progress.currentFile != null
      ? p.basename(progress.currentFile!.path)
      : '';
  final speed = progress.currentBytesPerSec > 0
      ? ' · ${formatInstallBytes(progress.currentBytesPerSec)}/s'
      : '';
  return '${formatInstallBytes(progress.bytesDone)} / ${formatInstallBytes(progress.bytesTotal)}$speed'
      '${name.isNotEmpty ? '  ($name)' : ''}';
}

enum EngineInstallStatus { idle, running, done, failed }

class EngineInstallState {
  final EngineInstallStatus status;
  final InstallProgress? progress;
  final String? error;
  final bool overlayDismissed;

  const EngineInstallState({
    this.status = EngineInstallStatus.idle,
    this.progress,
    this.error,
    this.overlayDismissed = false,
  });

  EngineInstallState copyWith({
    EngineInstallStatus? status,
    InstallProgress? progress,
    String? error,
    bool? overlayDismissed,
  }) {
    return EngineInstallState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      error: error,
      overlayDismissed: overlayDismissed ?? this.overlayDismissed,
    );
  }
}

/// 引擎安装/修复编排：
///   - 默认在线模式（方案 B）：内置 engine 源码解包 + 从 CDN 下载 env 运行时与模型（支持断点续传）；
///   - 本地离线包兜底：用户在无网环境选择本机 manifest.json，从本地目录复制校验。
class EngineInstallNotifier extends StateNotifier<EngineInstallState> {
  final Ref _ref;

  EngineInstallNotifier(this._ref) : super(const EngineInstallState());

  /// engine 源码已内置进 App bundle，在线下载仅拉取运行时 (env) 与必装模型 (convert/separate)。
  static const _onlineCategories = {'convert', 'separate', 'env'};
  static const _offlineCategories = {'convert', 'separate', 'engine', 'env'};

  void dismissOverlay() {
    if (mounted) {
      state = state.copyWith(overlayDismissed: true);
    }
  }

  void showOverlay() {
    if (mounted) {
      state = state.copyWith(overlayDismissed: false);
    }
  }

  /// 默认从 CDN 在线自动下载并初始化引擎（断点续传）。
  Future<void> installOnline({String? manifestUrl}) async {
    if (state.status == EngineInstallStatus.running) return;
    state = const EngineInstallState(
      status: EngineInstallStatus.running,
      overlayDismissed: false,
    );
    await _runInstall(
      fetch: (installer) => manifestUrl != null
          ? installer.fetchManifest(url: manifestUrl)
          : installer.fetchManifest(),
      categories: _onlineCategories,
    );
  }

  /// 无网兜底：选择本地离线包的 manifest.json 导入。
  Future<void> installFromLocalPackage() async {
    if (state.status == EngineInstallStatus.running) return;
    final l10n = lookupAppLocalizations(_ref.read(appLocaleProvider));
    final selection = await FilePicker.platform.pickFiles(
      dialogTitle: l10n.enginePickManifestTitle,
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final manifestPath = selection?.files.single.path;
    if (manifestPath == null) return;

    state = const EngineInstallState(
      status: EngineInstallStatus.running,
      overlayDismissed: false,
    );
    await _runInstall(
      fetch: (installer) => installer.fetchManifest(manifestPath: manifestPath),
      categories: _offlineCategories,
    );
  }

  /// 兼容入口：默认走在线下载。
  Future<void> installOrRepair() => installOnline();

  Future<void> _runInstall({
    required Future<Manifest> Function(ModelInstaller installer) fetch,
    required Set<String> categories,
  }) async {
    final l10n = lookupAppLocalizations(_ref.read(appLocaleProvider));
    final taskQueue = _ref.read(enhanceTaskQueueProvider.notifier);
    final taskId = taskQueue.startExternalTask(
      name: l10n.engineSectionTitle,
      kind: EnhanceTaskKind.engineInstall,
      progressMessage: l10n.enginePhasePreparing,
    );
    var lastQueueText = l10n.enginePhasePreparing;
    var lastPhase = '';
    var lastQueueTick = 0;

    try {
      await EmbeddedPython.ensureBundledEngineExtracted();
      final installer = _ref.read(modelInstallerProvider);
      final manifest = await fetch(installer);
      final plan = await installer.plan(manifest, categories: categories);
      await installer.install(plan, onProgress: (p) {
        if (!mounted) return;
        state = state.copyWith(progress: p);
        final now = DateTime.now().millisecondsSinceEpoch;
        if (p.phase != lastPhase || now - lastQueueTick >= 200) {
          final currentL10n =
              lookupAppLocalizations(_ref.read(appLocaleProvider));
          final text = formatInstallProgressText(currentL10n, p);
          if (text != lastQueueText) {
            lastQueueText = text;
            lastPhase = p.phase;
            lastQueueTick = now;
            taskQueue.updateTaskProgress(taskId, text);
          }
        }
      });

      // 若离线包内含旧版 engine 文件，重新确保内置最新 engine 源码生效
      await EmbeddedPython.ensureBundledEngineExtracted();

      taskQueue.completeExternalTask(taskId);
      if (!mounted) return;
      state = state.copyWith(status: EngineInstallStatus.done);
      await _ref.read(engineProcessProvider).start();
      _ref.invalidate(engineStatusProvider);
    } catch (e) {
      final err = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      taskQueue.failExternalTask(taskId, err);
      if (mounted) {
        state = EngineInstallState(
          status: EngineInstallStatus.failed,
          error: err,
          overlayDismissed: state.overlayDismissed,
        );
      }
    }
  }
}

final engineInstallProvider =
    StateNotifierProvider<EngineInstallNotifier, EngineInstallState>((ref) {
  return EngineInstallNotifier(ref);
});
