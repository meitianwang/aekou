import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'model_installer.dart';

/// 用 runtime 自带的 ffmpeg 把翻唱人声和目标伴奏合成一版。
class AudioMixer {
  static String buildFilterComplex({double speed = 1.0}) {
    const amix =
        'amix=inputs=2:duration=first:dropout_transition=0:normalize=0';
    if (speed <= 0 || !speed.isFinite || (speed - 1.0).abs() < 1e-4) {
      return amix;
    }
    final chain = <String>[];
    var remaining = speed;
    while (remaining > 2.0) {
      chain.add('atempo=2.0');
      remaining /= 2.0;
    }
    while (remaining < 0.5) {
      chain.add('atempo=0.5');
      remaining /= 0.5;
    }
    chain.add('atempo=${remaining.toStringAsFixed(6)}');
    return '[1:a]${chain.join(',')}[inst];[0:a][inst]$amix';
  }

  static Future<String> mix({
    required String vocalsPath,
    required String instrumentalPath,
    double speed = 1.0,
    Directory? outputDirectory,
  }) async {
    final ffmpeg = _ffmpegPath();
    final Directory outputDir;
    if (outputDirectory != null) {
      outputDir = outputDirectory;
    } else {
      final docs = await getApplicationDocumentsDirectory();
      outputDir = Directory(p.join(docs.path, 'aekou_outputs'));
    }
    await outputDir.create(recursive: true);
    final outputPath = p.join(
      outputDir.path,
      'aekou_mix_${DateTime.now().millisecondsSinceEpoch}.wav',
    );

    final result = await Process.run(ffmpeg, [
      '-y',
      '-hide_banner',
      '-loglevel',
      'error',
      '-i',
      vocalsPath,
      '-i',
      instrumentalPath,
      '-filter_complex',
      buildFilterComplex(speed: speed),
      '-ac',
      '2',
      '-ar',
      '44100',
      outputPath,
    ]);
    if (result.exitCode != 0) {
      throw Exception('Audio mix failed: ${result.stderr}');
    }
    return outputPath;
  }

  static String _ffmpegPath() {
    final root = p.dirname(ModelInstaller.defaultInstallDir());
    final bundled = p.join(
      root,
      'runtime',
      'bin',
      Platform.isWindows ? 'ffmpeg.exe' : 'ffmpeg',
    );
    return File(bundled).existsSync() ? bundled : 'ffmpeg';
  }
}
