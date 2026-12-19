import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/hardware_report.dart';
import 'engine_process.dart';
import 'hardware_check.dart';
import 'history_db.dart';
import 'inference_api.dart';
import 'model_installer.dart';
import 'portal_api.dart';
import 'target_db.dart';
import 'timbre_db.dart';

// 本地作品库与本机推理引擎。
final portalApiProvider = Provider<PortalApi>((ref) => PortalApi());
final inferenceApiProvider = Provider<InferenceApi>((ref) => InferenceApi());

/// 本机引擎版本握手结果。
enum EngineStatus {
  /// 引擎未运行或不可达 —— 不是错误，不提示。
  notRunning,

  /// 引擎运行中且协议版本满足 app 要求。
  ok,

  /// 引擎运行中但协议过旧（缺 protocol_version 或低于最低要求）。
  outdated,
}

/// 启动时探测一次；需要重新探测时 `ref.refresh(engineStatusProvider)`。
final engineStatusProvider = FutureProvider<EngineStatus>((ref) async {
  final status = await ref.read(inferenceApiProvider).fetchStatus();
  if (status == null) return EngineStatus.notRunning;
  final version = status['protocol_version'] as int? ?? 1;
  return version >= InferenceApi.minProtocolVersion
      ? EngineStatus.ok
      : EngineStatus.outdated;
});

/// 引擎进程托管器：启动/停止/崩溃重启/退出回收。
/// 探活复用 /status（同时验证了端口与鉴权链路）。
final engineProcessProvider =
    ChangeNotifierProvider<EngineProcessManager>((ref) {
  final manager = EngineProcessManager(
    probe: () async =>
        await ref.read(inferenceApiProvider).fetchStatus() != null,
  );
  ref.onDispose(manager.dispose);
  return manager;
});

// 本地持久化。统一走 provider 注入，便于测试时替换实现。
final historyDbProvider = Provider<HistoryDB>((ref) => HistoryDB.instance);
final timbreDbProvider = Provider<TimbreDB>((ref) => TimbreDB.instance);
final targetDbProvider = Provider<TargetDB>((ref) => TargetDB.instance);

final hardwareCheckServiceProvider =
    Provider<HardwareCheckService>((ref) => HardwareCheckService());

/// 一次性硬件探测结果。需要重新探测时调用 `ref.refresh(hardwareReportProvider)`。
final hardwareReportProvider = FutureProvider<HardwareReport>((ref) {
  return ref.read(hardwareCheckServiceProvider).probe();
});

/// 模型安装器。安装目录跟内嵌引擎默认值对齐
/// （macOS: ~/Library/Application Support/Aekou/models）。
final modelInstallerProvider = Provider<ModelInstaller>(
  (ref) => ModelInstaller(installDir: ModelInstaller.defaultInstallDir()),
);

// Generic in-app toast — write to show, shell auto-clears after display
typedef AppToast = ({String title, String subtitle, bool isSuccess});
final appToastProvider = StateProvider<AppToast?>((ref) => null);
