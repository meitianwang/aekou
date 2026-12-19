import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../models/manifest.dart';

/// 本地推理引擎资源安装器：
///   1. 默认在线模式：从 CDN 拉取 manifest.json，支持 HTTP(S) Range 断点续传、
///      5 次指数退避自动重试、SHA-256 严格校验与环境压缩包自动解压；
///   2. 离线兜底模式：用户选择本机离线包的 manifest.json，从同级目录复制校验。
class ModelInstaller {
  static const defaultManifestUrl = 'https://cdn.aekou.site/manifest.json';
  static const _userAgent = 'Aekou/0.1 (Desktop Engine Installer)';
  static const _maxRetries = 5;

  final String installDir;
  final HttpClient Function() _httpClientFactory;

  String? _localSourceDir;
  Uri? _remoteBaseUri;

  ModelInstaller({
    required this.installDir,
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? _defaultHttpClient;

  static HttpClient _defaultHttpClient() {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30)
      ..idleTimeout = const Duration(seconds: 30)
      ..userAgent = _userAgent;
    return client;
  }

  static String defaultInstallDir() {
    final home = Platform.environment['HOME'] ?? '';
    if (Platform.isMacOS) {
      return p.join(home, 'Library', 'Application Support', 'Aekou', 'models');
    }
    if (Platform.isWindows) {
      final appData =
          Platform.environment['APPDATA'] ?? p.join(home, 'AppData', 'Roaming');
      return p.join(appData, 'Aekou', 'models');
    }
    return p.join(home, '.aekou', 'models');
  }

  String get aekouRoot => p.dirname(installDir);

  static String currentEnginePlatform() {
    if (Platform.isWindows) return 'windows-x64';
    if (Platform.isMacOS) {
      return Platform.version.contains('arm64') ? 'macos-arm64' : 'macos-x64';
    }
    return 'linux-x64';
  }

  String destPathOf(ManifestFile file) =>
      p.join(file.installRoot == 'aekou' ? aekouRoot : installDir, file.path);

  String _stampPathOf(ManifestFile file) => '${destPathOf(file)}.stamp';

  bool _appliesToPlatform(ManifestFile file) =>
      file.platform == null || file.platform == currentEnginePlatform();

  bool _hasUsableRuntime() {
    final runtimeDir = p.join(aekouRoot, 'runtime');
    if (Platform.isWindows) {
      final dir = Directory(runtimeDir);
      if (!dir.existsSync()) return false;
      return dir.listSync().any((e) =>
          e is File &&
          RegExp(r'^python3\d+\.dll$', caseSensitive: false)
              .hasMatch(p.basename(e.path)));
    }
    final libDir = Directory(p.join(runtimeDir, 'lib'));
    if (!libDir.existsSync()) return false;
    final ext = Platform.isMacOS ? '.dylib' : '.so';
    return libDir.listSync().any((e) =>
        e is File &&
        p.basename(e.path).startsWith('libpython3.') &&
        p.basename(e.path).contains(ext));
  }

  /// 获取清单：传 [manifestPath] 时走本地离线包，否则走在线 [url]。
  Future<Manifest> fetchManifest({
    String url = defaultManifestUrl,
    String? manifestPath,
  }) async {
    if (manifestPath != null) {
      final manifestFile = File(manifestPath);
      final raw = await manifestFile.readAsString();
      _localSourceDir = manifestFile.parent.path;
      _remoteBaseUri = null;
      return Manifest.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    }

    final uri = Uri.parse(url);
    final client = _httpClientFactory();
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != HttpStatus.ok) {
        throw InstallException(
          'Failed to fetch manifest (${resp.statusCode}) from $url',
        );
      }
      final raw = await utf8.decoder.bind(resp).join();
      _localSourceDir = null;
      _remoteBaseUri = uri;
      return Manifest.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } finally {
      client.close(force: false);
    }
  }

  Future<InstallPlan> plan(
    Manifest manifest, {
    required Set<String> categories,
  }) async {
    final selected = manifest.files.where(
      (file) => categories.contains(file.category) && _appliesToPlatform(file),
    );
    final toDownload = <ManifestFile>[];
    final toSkip = <ManifestFile>[];
    var totalBytes = 0;

    for (final file in selected) {
      if (file.extract) {
        final stamp = File(_stampPathOf(file));
        final stampMatches = await stamp.exists() &&
            (await stamp.readAsString()).trim() == file.sha256;
        // 若已有完整可用的 runtime 目录（如已安装或本地已有环境）且非强制覆盖，直接跳过
        if (stampMatches && _hasUsableRuntime()) {
          toSkip.add(file);
          continue;
        }
        if (file.category == 'env' && !await stamp.exists() && _hasUsableRuntime()) {
          toSkip.add(file);
          continue;
        }
      } else {
        final local = File(destPathOf(file));
        if (await local.exists() &&
            await local.length() == file.size &&
            await _sha256(local) == file.sha256) {
          toSkip.add(file);
          continue;
        }
      }
      toDownload.add(file);
      totalBytes += file.size;
    }

    return InstallPlan(
      toDownload: toDownload,
      toSkip: toSkip,
      totalBytesToDownload: totalBytes,
    );
  }

  Future<void> install(
    InstallPlan plan, {
    void Function(InstallProgress progress)? onProgress,
  }) async {
    final localSourceDir = _localSourceDir;
    final remoteBaseUri = _remoteBaseUri;
    if (localSourceDir == null && remoteBaseUri == null) {
      throw InstallException('Call fetchManifest() before installing');
    }

    final initialPhase = localSourceDir != null ? 'copy' : 'download';
    final state = _ProgressState(
      filesTotal: plan.toDownload.length,
      bytesTotal: plan.totalBytesToDownload,
      phase: initialPhase,
    );
    onProgress?.call(state.snapshot());

    for (final file in plan.toDownload) {
      state.currentFile = file;
      state.currentBytes = 0;
      state.currentBps = 0;
      state.phase = initialPhase;
      onProgress?.call(state.snapshot());

      if (localSourceDir != null) {
        await _copyOne(file, localSourceDir, state, onProgress);
      } else {
        await _downloadOne(file, remoteBaseUri!, state, onProgress);
      }

      state.bytesDone += file.size;
      state.filesDone += 1;
      state.currentBytes = 0;
    }

    state.currentFile = null;
    state.currentBps = 0;
    onProgress?.call(state.snapshot());
  }

  Future<List<ManifestFile>> verify(
    Manifest manifest, {
    required Set<String> categories,
  }) async {
    final corrupt = <ManifestFile>[];
    for (final file in manifest.files.where(
      (item) => categories.contains(item.category) && _appliesToPlatform(item),
    )) {
      if (file.extract) {
        final stamp = File(_stampPathOf(file));
        if ((!await stamp.exists() ||
                (await stamp.readAsString()).trim() != file.sha256) &&
            !_hasUsableRuntime()) {
          corrupt.add(file);
        }
        continue;
      }
      final local = File(destPathOf(file));
      if (!await local.exists() ||
          await local.length() != file.size ||
          await _sha256(local) != file.sha256) {
        corrupt.add(file);
      }
    }
    return corrupt;
  }

  Future<void> uninstall() async {
    final dir = Directory(installDir);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Uri _resolveFileUri(ManifestFile file, Uri baseUri) {
    final explicit = file.url;
    if (explicit != null && explicit.isNotEmpty) {
      return Uri.parse(explicit);
    }
    return baseUri.resolve(file.path);
  }

  Future<void> _downloadOne(
    ManifestFile file,
    Uri baseUri,
    _ProgressState state,
    void Function(InstallProgress)? onProgress,
  ) async {
    final uri = _resolveFileUri(file, baseUri);
    final finalFile = File(destPathOf(file));
    final partial = File('${finalFile.path}.partial');
    await finalFile.parent.create(recursive: true);

    Object? lastErr;
    for (var attempt = 1; attempt <= _maxRetries; attempt++) {
      final client = _httpClientFactory();
      try {
        var existingBytes = 0;
        if (await partial.exists()) {
          existingBytes = await partial.length();
          if (existingBytes > file.size) {
            await partial.delete();
            existingBytes = 0;
          }
        }

        if (existingBytes < file.size) {
          final req = await client.getUrl(uri);
          req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
          if (existingBytes > 0) {
            req.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
          }

          final resp = await req.close().timeout(const Duration(seconds: 30));
          final isPartial = resp.statusCode == HttpStatus.partialContent &&
              existingBytes > 0;
          final isFullOk = resp.statusCode == HttpStatus.ok;

          if (!isPartial && !isFullOk) {
            if (resp.statusCode == HttpStatus.requestedRangeNotSatisfiable &&
                await partial.exists()) {
              await partial.delete();
            }
            throw InstallException(
              'HTTP ${resp.statusCode} downloading ${file.path}',
            );
          }

          if (isFullOk && existingBytes > 0) {
            existingBytes = 0;
          }

          final mode = isPartial ? FileMode.append : FileMode.write;
          final sink = partial.openWrite(mode: mode);
          final stopwatch = Stopwatch()..start();
          var sessionBytes = 0;
          state.currentBytes = existingBytes;
          onProgress?.call(state.snapshot());

          try {
            await for (final chunk
                in resp.timeout(const Duration(seconds: 60))) {
              sink.add(chunk);
              sessionBytes += chunk.length;
              final elapsed = stopwatch.elapsedMilliseconds;
              state.currentBytes = existingBytes + sessionBytes;
              state.currentBps =
                  elapsed > 0 ? sessionBytes * 1000 ~/ elapsed : 0;
              onProgress?.call(state.snapshot());
            }
          } finally {
            await sink.close();
          }
        }

        final actualSize = await partial.length();
        if (actualSize != file.size) {
          if (actualSize > file.size) await partial.delete();
          throw InstallException(
            'Size mismatch on ${file.path} ($actualSize != ${file.size})',
          );
        }

        if (await _sha256(partial) != file.sha256) {
          await partial.delete();
          throw InstallException('SHA-256 mismatch on ${file.path}');
        }

        if (await finalFile.exists()) await finalFile.delete();
        await partial.rename(finalFile.path);

        if (file.extract) {
          state.phase = 'extract';
          state.currentBps = 0;
          onProgress?.call(state.snapshot());
          await _extractArchive(file, finalFile);
          state.phase = 'download';
        }
        return;
      } catch (e) {
        lastErr = e;
        if (attempt < _maxRetries) {
          final delayMs = 800 * (1 << (attempt - 1));
          await Future<void>.delayed(Duration(milliseconds: delayMs));
        }
      } finally {
        client.close(force: false);
      }
    }

    throw lastErr is InstallException
        ? lastErr
        : InstallException('Failed to download ${file.path}: $lastErr');
  }

  Future<void> _copyOne(
    ManifestFile file,
    String sourceDir,
    _ProgressState state,
    void Function(InstallProgress)? onProgress,
  ) async {
    final source = File(p.join(sourceDir, file.path));
    if (!await source.exists()) {
      throw InstallException('Offline package is missing ${file.path}');
    }
    final finalFile = File(destPathOf(file));
    final partial = File('${finalFile.path}.partial');
    await finalFile.parent.create(recursive: true);
    final stopwatch = Stopwatch()..start();
    final sink = partial.openWrite();
    var copied = 0;
    try {
      await for (final chunk in source.openRead()) {
        sink.add(chunk);
        copied += chunk.length;
        final elapsed = stopwatch.elapsedMilliseconds;
        state.currentBytes = copied;
        state.currentBps = elapsed > 0 ? copied * 1000 ~/ elapsed : 0;
        onProgress?.call(state.snapshot());
      }
    } finally {
      await sink.close();
    }

    if (copied != file.size) {
      await partial.delete();
      throw InstallException('Size mismatch on ${file.path}');
    }
    if (await _sha256(partial) != file.sha256) {
      await partial.delete();
      throw InstallException('SHA-256 mismatch on ${file.path}');
    }
    if (await finalFile.exists()) await finalFile.delete();
    await partial.rename(finalFile.path);

    if (file.extract) {
      state.phase = 'extract';
      onProgress?.call(state.snapshot());
      await _extractArchive(file, finalFile);
      state.phase = 'copy';
    }
  }

  Future<String> _sha256(File file) async {
    final digest = await sha256.bind(file.openRead()).single;
    return digest.toString();
  }

  Future<void> _extractArchive(ManifestFile file, File archive) async {
    final root = file.installRoot == 'aekou' ? aekouRoot : installDir;
    final oldRuntime = Directory(p.join(root, 'runtime'));
    if (await oldRuntime.exists()) await oldRuntime.delete(recursive: true);
    final result =
        await Process.run('tar', ['-xzf', archive.path, '-C', root]);
    if (result.exitCode != 0) {
      throw InstallException(
        'Extract failed for ${file.path}: ${result.stderr}',
      );
    }
    await File('${archive.path}.stamp').writeAsString(file.sha256);
    await archive.delete();
  }
}

class InstallException implements Exception {
  final String message;
  InstallException(this.message);

  @override
  String toString() => 'InstallException: $message';
}

class _ProgressState {
  final int filesTotal;
  final int bytesTotal;
  int filesDone = 0;
  int bytesDone = 0;
  ManifestFile? currentFile;
  int currentBytes = 0;
  int currentBps = 0;
  String phase;

  _ProgressState({
    required this.filesTotal,
    required this.bytesTotal,
    this.phase = 'download',
  });

  InstallProgress snapshot() => InstallProgress(
        filesDone: filesDone,
        filesTotal: filesTotal,
        bytesDone: bytesDone + currentBytes,
        bytesTotal: bytesTotal,
        currentFile: currentFile,
        currentBytesPerSec: currentBps,
        phase: phase,
      );
}
