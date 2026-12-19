/// 本地引擎清单（同时兼容 CDN 在线分发与本机离线包导入）。
class Manifest {
  final String schemaVersion;
  final String generatedAt;
  final List<ManifestFile> files;

  const Manifest({
    required this.schemaVersion,
    required this.generatedAt,
    required this.files,
  });

  factory Manifest.fromJson(Map<String, dynamic> json) {
    final version = json['schema_version'] as String;
    if (version != '1.0' && version != '2.0' && version != '3.0') {
      throw FormatException('unsupported manifest schema_version: $version');
    }
    return Manifest(
      schemaVersion: version,
      generatedAt: json['generated_at'] as String? ?? '',
      files: (json['files'] as List)
          .map((e) => ManifestFile.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
    );
  }
}

class ManifestFile {
  final String path;
  final String? url;
  final int size;
  final String sha256;
  final String category;
  final bool optional;
  final String installRoot;
  final String? platform;
  final bool extract;

  const ManifestFile({
    required this.path,
    this.url,
    required this.size,
    required this.sha256,
    required this.category,
    this.optional = false,
    this.installRoot = 'models',
    this.platform,
    this.extract = false,
  });

  factory ManifestFile.fromJson(Map<String, dynamic> json) => ManifestFile(
        path: json['path'] as String,
        url: json['url'] as String?,
        size: json['size'] as int,
        sha256: json['sha256'] as String,
        category: json['category'] as String,
        optional: (json['optional'] as bool?) ?? false,
        installRoot: (json['install_root'] as String?) ?? 'models',
        platform: json['platform'] as String?,
        extract: (json['extract'] as bool?) ?? false,
      );
}

class InstallPlan {
  final List<ManifestFile> toDownload;
  final List<ManifestFile> toSkip;
  final int totalBytesToDownload;

  const InstallPlan({
    required this.toDownload,
    required this.toSkip,
    required this.totalBytesToDownload,
  });

  bool get isEmpty => toDownload.isEmpty;
}

class InstallProgress {
  final int filesDone;
  final int filesTotal;
  final int bytesDone;
  final int bytesTotal;
  final ManifestFile? currentFile;
  final int currentBytesPerSec;

  /// 'download' / 'copy' / 'extract'
  final String phase;
  final String? error;

  const InstallProgress({
    required this.filesDone,
    required this.filesTotal,
    required this.bytesDone,
    required this.bytesTotal,
    this.currentFile,
    this.currentBytesPerSec = 0,
    this.phase = 'download',
    this.error,
  });

  double get overallFraction =>
      bytesTotal == 0 ? 1.0 : (bytesDone / bytesTotal).clamp(0.0, 1.0);
}
