import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/hardware_report.dart';

/// 本地推理引擎硬件探测。
///
/// 不依赖 native plugin，全部走系统命令（macOS: sysctl / system_profiler / df，
/// Windows: PowerShell / nvidia-smi）。结果由 [HardwareReport] 表达。
class HardwareCheckService {
  /// 本地引擎安装所需的最低磁盘空间（GB）。
  /// 估算：Python 运行时 ~80MB + PyTorch 等 deps ~2GB
  ///     + 转换模型 ~3GB + 分离模型 ~500MB + 缓存余量。
  static const double requiredDiskGb = 10;

  /// 最低物理内存（GB）。低于此值直接判 unsupported。
  static const double minRamGb = 8;

  /// "推荐"档位的最低显存（NVIDIA 路径用）。
  static const double recommendedVramGb = 6;

  /// "推荐"档位的最低物理内存（Apple Silicon 路径用，统一内存吃 RAM）。
  static const double recommendedRamGb = 16;

  Future<HardwareReport> probe() async {
    if (Platform.isIOS) {
      return const HardwareReport(
        platform: 'ios',
        osVersion: '',
        cpuName: '',
        cpuCores: 0,
        ramGb: 0,
        freeDiskGb: 0,
        gpu: GpuInfo.none(),
        verdict: HardwareVerdict.unsupported,
        warnings: [HardwareWarning(HardwareWarningKind.iosUnsupported)],
      );
    }
    if (Platform.isMacOS) return _probeMacOS();
    if (Platform.isWindows) return _probeWindows();

    return HardwareReport(
      platform: Platform.operatingSystem,
      osVersion: Platform.operatingSystemVersion,
      cpuName: '',
      cpuCores: Platform.numberOfProcessors,
      ramGb: 0,
      freeDiskGb: 0,
      gpu: const GpuInfo.none(),
      verdict: HardwareVerdict.unsupported,
      warnings: const [HardwareWarning(HardwareWarningKind.platformUnsupported)],
    );
  }

  // ── macOS ──────────────────────────────────────────────────────────────────

  Future<HardwareReport> _probeMacOS() async {
    final arch = (await _sh('sysctl', ['-n', 'hw.machine'])).trim();
    final cpu = (await _sh('sysctl', ['-n', 'machdep.cpu.brand_string'])).trim();
    final memBytesStr = (await _sh('sysctl', ['-n', 'hw.memsize'])).trim();
    final ramGb = (int.tryParse(memBytesStr) ?? 0) / (1024 * 1024 * 1024);

    final gpu = await _probeMacGpu(arch);
    final freeDiskGb = await _probeDiskFreeGb();

    final platform = arch == 'arm64' ? 'macos-arm64' : 'macos-x64';
    final warnings = <HardwareWarning>[];
    final verdict = _verdictMac(
      ramGb: ramGb,
      freeDiskGb: freeDiskGb,
      gpu: gpu,
      warnings: warnings,
    );

    return HardwareReport(
      platform: platform,
      osVersion: Platform.operatingSystemVersion,
      cpuName: cpu,
      cpuCores: Platform.numberOfProcessors,
      ramGb: _round1(ramGb),
      freeDiskGb: _round1(freeDiskGb),
      gpu: gpu,
      verdict: verdict,
      warnings: warnings,
    );
  }

  Future<GpuInfo> _probeMacGpu(String arch) async {
    final out = await _sh('system_profiler', ['SPDisplaysDataType', '-json']);
    if (out.isEmpty) return const GpuInfo.none();
    try {
      final json = jsonDecode(out) as Map<String, dynamic>;
      final list = (json['SPDisplaysDataType'] as List?) ?? const [];
      if (list.isEmpty) return const GpuInfo.none();
      final first = list.first as Map<String, dynamic>;
      final name =
          (first['sppci_model'] ?? first['_name'] ?? 'GPU').toString();
      final vendor = arch == 'arm64' ? GpuVendor.apple : _vendorFromString(name);

      // Apple Silicon 的 spdisplays_vram_shared 仅是统一内存的一个切片，
      // 不能作为容量判据；置 null 让 verdict 改看 ramGb。
      double? vramGb;
      if (vendor != GpuVendor.apple) {
        final vramStr = (first['spdisplays_vram_shared'] ??
                first['spdisplays_vram'] ??
                first['_spdisplays_vram'] ??
                '')
            .toString();
        final m = RegExp(r'(\d+(?:\.\d+)?)\s*GB').firstMatch(vramStr);
        if (m != null) vramGb = double.tryParse(m.group(1)!);
      }

      return GpuInfo(vendor: vendor, name: name, vramGb: vramGb);
    } catch (_) {
      return const GpuInfo.none();
    }
  }

  HardwareVerdict _verdictMac({
    required double ramGb,
    required double freeDiskGb,
    required GpuInfo gpu,
    required List<HardwareWarning> warnings,
  }) {
    if (ramGb < minRamGb) {
      warnings.add(HardwareWarning(HardwareWarningKind.ramInsufficient, minRamGb.toInt()));
      return HardwareVerdict.unsupported;
    }
    if (freeDiskGb > 0 && freeDiskGb < requiredDiskGb) {
      warnings.add(HardwareWarning(HardwareWarningKind.diskInsufficient, requiredDiskGb.toInt()));
      return HardwareVerdict.unsupported;
    }
    if (gpu.vendor == GpuVendor.apple) {
      if (ramGb >= recommendedRamGb) return HardwareVerdict.recommended;
      warnings.add(HardwareWarning(HardwareWarningKind.unifiedMemoryLow, ramGb.round()));
      return HardwareVerdict.okSlow;
    }
    // Intel Mac：PyTorch 没有可用 GPU 后端，纯 CPU。
    warnings.add(const HardwareWarning(HardwareWarningKind.intelMacCpuOnly));
    return HardwareVerdict.okSlow;
  }

  // ── Windows ────────────────────────────────────────────────────────────────

  Future<HardwareReport> _probeWindows() async {
    final memOut = await _ps(
        '(Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory');
    final ramGb = (int.tryParse(memOut.trim()) ?? 0) / (1024 * 1024 * 1024);

    final cpu = (await _ps(
            '(Get-CimInstance Win32_Processor | Select-Object -First 1).Name'))
        .trim();

    final gpu = await _probeWindowsGpu();
    final freeDiskGb = await _probeDiskFreeGb();

    final warnings = <HardwareWarning>[];
    final verdict = _verdictWindows(
      ramGb: ramGb,
      freeDiskGb: freeDiskGb,
      gpu: gpu,
      warnings: warnings,
    );

    return HardwareReport(
      platform: 'windows-x64',
      osVersion: Platform.operatingSystemVersion,
      cpuName: cpu,
      cpuCores: Platform.numberOfProcessors,
      ramGb: _round1(ramGb),
      freeDiskGb: _round1(freeDiskGb),
      gpu: gpu,
      verdict: verdict,
      warnings: warnings,
    );
  }

  Future<GpuInfo> _probeWindowsGpu() async {
    // 优先 nvidia-smi —— 显存读数最准。
    final nv = await _sh('nvidia-smi', [
      '--query-gpu=name,memory.total',
      '--format=csv,noheader,nounits',
    ]);
    if (nv.trim().isNotEmpty) {
      final firstLine = nv.trim().split('\n').first;
      final parts = firstLine.split(',');
      if (parts.length >= 2) {
        final name = parts[0].trim();
        final vramMb = double.tryParse(parts[1].trim()) ?? 0;
        return GpuInfo(
          vendor: GpuVendor.nvidia,
          name: name,
          vramGb: vramMb / 1024,
        );
      }
    }

    // Fallback：WMI。注意 AdapterRAM 是 uint32，>4GB 的卡会被截断。
    final out = await _ps(
        'Get-CimInstance Win32_VideoController | Select-Object Name, AdapterRAM | ConvertTo-Json -Compress');
    if (out.trim().isEmpty) return const GpuInfo.none();
    try {
      final raw = jsonDecode(out);
      final entry = raw is List ? (raw.isEmpty ? null : raw.first) : raw;
      if (entry == null) return const GpuInfo.none();
      final m = entry as Map<String, dynamic>;
      final name = (m['Name'] ?? '').toString();
      final adapterRam = m['AdapterRAM'];
      double? vramGb;
      if (adapterRam is num && adapterRam > 0) {
        vramGb = adapterRam.toDouble() / (1024 * 1024 * 1024);
      }
      return GpuInfo(
        vendor: _vendorFromString(name),
        name: name,
        vramGb: vramGb,
      );
    } catch (_) {
      return const GpuInfo.none();
    }
  }

  HardwareVerdict _verdictWindows({
    required double ramGb,
    required double freeDiskGb,
    required GpuInfo gpu,
    required List<HardwareWarning> warnings,
  }) {
    if (ramGb < minRamGb) {
      warnings.add(HardwareWarning(HardwareWarningKind.ramInsufficient, minRamGb.toInt()));
      return HardwareVerdict.unsupported;
    }
    if (freeDiskGb > 0 && freeDiskGb < requiredDiskGb) {
      warnings.add(HardwareWarning(HardwareWarningKind.diskInsufficient, requiredDiskGb.toInt()));
      return HardwareVerdict.unsupported;
    }
    final vram = gpu.vramGb ?? 0;
    if (gpu.vendor == GpuVendor.nvidia &&
        vram >= recommendedVramGb &&
        ramGb >= recommendedRamGb) {
      return HardwareVerdict.recommended;
    }
    if (gpu.vendor == GpuVendor.nvidia && vram >= 4) {
      warnings.add(HardwareWarning(HardwareWarningKind.vramLow, vram.round()));
      return HardwareVerdict.okSlow;
    }
    warnings.add(const HardwareWarning(HardwareWarningKind.noNvidiaGpu));
    return HardwareVerdict.okSlow;
  }

  // ── 共用辅助 ────────────────────────────────────────────────────────────────

  Future<double> _probeDiskFreeGb() async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (Platform.isMacOS) {
        final out = await _sh('df', ['-k', '-P', dir.path]);
        final lines = out.trim().split('\n');
        if (lines.length >= 2) {
          final fields = lines[1].split(RegExp(r'\s+'));
          if (fields.length >= 4) {
            final availKb = int.tryParse(fields[3]) ?? 0;
            return availKb / (1024 * 1024);
          }
        }
      } else if (Platform.isWindows) {
        final driveLetter =
            dir.path.isNotEmpty ? dir.path.substring(0, 1) : 'C';
        final out = await _ps('(Get-PSDrive $driveLetter).Free');
        final bytes = int.tryParse(out.trim()) ?? 0;
        return bytes / (1024 * 1024 * 1024);
      }
    } catch (_) {}
    return 0;
  }

  Future<String> _sh(String exe, List<String> args) async {
    try {
      final r = await Process.run(exe, args);
      if (r.exitCode != 0) return '';
      return (r.stdout as Object?)?.toString() ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<String> _ps(String script) =>
      _sh('powershell.exe', ['-NoProfile', '-Command', script]);

  GpuVendor _vendorFromString(String s) {
    final lower = s.toLowerCase();
    if (lower.contains('nvidia') ||
        lower.contains('geforce') ||
        lower.contains('rtx') ||
        lower.contains('gtx') ||
        lower.contains('quadro')) {
      return GpuVendor.nvidia;
    }
    if (lower.contains('apple')) return GpuVendor.apple;
    if (lower.contains('amd') || lower.contains('radeon')) return GpuVendor.amd;
    if (lower.contains('intel')) return GpuVendor.intel;
    return GpuVendor.unknown;
  }

  double _round1(double v) => (v * 10).roundToDouble() / 10;
}
