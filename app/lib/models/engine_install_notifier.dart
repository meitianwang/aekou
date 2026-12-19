import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/l10n.dart';
import '../services/embedded_python.dart';
import '../services/model_installer.dart';
import '../services/providers.dart';
import 'manifest.dart';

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
    try {
      await EmbeddedPython.ensureBundledEngineExtracted();
      final installer = _ref.read(modelInstallerProvider);
      final manifest = await fetch(installer);
      final plan = await installer.plan(manifest, categories: categories);
      await installer.install(plan, onProgress: (p) {
        if (mounted) state = state.copyWith(progress: p);
      });

      // 若离线包内含旧版 engine 文件，重新确保内置最新 engine 源码生效
      await EmbeddedPython.ensureBundledEngineExtracted();

      if (!mounted) return;
      state = state.copyWith(status: EngineInstallStatus.done);
      await _ref.read(engineProcessProvider).start();
      _ref.invalidate(engineStatusProvider);
    } catch (e) {
      if (mounted) {
        state = EngineInstallState(
          status: EngineInstallStatus.failed,
          error: e.toString(),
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
