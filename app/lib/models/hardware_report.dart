/// 本地推理引擎的硬件适配报告。
///
/// 由 [HardwareCheckService] 在用户点击"安装本地引擎"或进入设置页时生成，
/// UI 据此决定是否允许安装、显示哪些警告、给出预期性能描述。
enum GpuVendor { nvidia, apple, amd, intel, none, unknown }

class GpuInfo {
  final GpuVendor vendor;
  final String name;

  /// 显存大小。Apple Silicon 为统一内存，置 null，verdict 改用 [HardwareReport.ramGb]。
  final double? vramGb;

  const GpuInfo({
    required this.vendor,
    required this.name,
    this.vramGb,
  });

  const GpuInfo.none()
      : vendor = GpuVendor.none,
        name = '',
        vramGb = null;
}

enum HardwareVerdict {
  /// 推荐：本地推理流畅。
  recommended,

  /// 能运行但速度较慢，UI 应显式提示预计耗时。
  okSlow,

  /// 不支持：iOS、磁盘不足、内存不足等硬性条件不满足。
  unsupported,
}

/// 硬件警告的结构化类型。service 层只产出类型 + 参数，
/// 文案由 UI 层按当前 locale 渲染（见 settings_screen）。
enum HardwareWarningKind {
  iosUnsupported,
  platformUnsupported,
  ramInsufficient,
  diskInsufficient,
  unifiedMemoryLow,
  intelMacCpuOnly,
  vramLow,
  noNvidiaGpu,
}

class HardwareWarning {
  final HardwareWarningKind kind;

  /// 容量类参数（GB），无参数的警告为 0。
  final int gb;

  const HardwareWarning(this.kind, [this.gb = 0]);
}

class HardwareReport {
  /// 'macos-arm64' / 'macos-x64' / 'windows-x64' / 'ios' / 其他原始 OS 名。
  final String platform;
  final String osVersion;
  final String cpuName;
  final int cpuCores;
  final double ramGb;

  /// 模型安装目录所在卷的可用空间。探测失败时为 0。
  final double freeDiskGb;
  final GpuInfo gpu;
  final HardwareVerdict verdict;
  final List<HardwareWarning> warnings;

  const HardwareReport({
    required this.platform,
    required this.osVersion,
    required this.cpuName,
    required this.cpuCores,
    required this.ramGb,
    required this.freeDiskGb,
    required this.gpu,
    required this.verdict,
    required this.warnings,
  });

  bool get supportsLocal => verdict != HardwareVerdict.unsupported;
  bool get isRecommended => verdict == HardwareVerdict.recommended;
}
