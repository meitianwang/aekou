import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'embedded_python.dart';

/// 同进程推理 API。Python 在后台 isolate 中加载，不启动 HTTP 端口。
class InferenceApi {
  static const minProtocolVersion = 2;

  Future<String> _pathOutputDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'aekou_temp'));
    await dir.create(recursive: true);
    return dir.path;
  }

  Future<Map<String, dynamic>?> fetchStatus() async {
    try {
      final result = await EmbeddedPython.request('status', const {});
      final status = result['status'];
      return status is Map
          ? Map<String, dynamic>.from(status)
          : null;
    } catch (_) {
      return null;
    }
  }

  Stream<Map<String, dynamic>> convert({
    required String originalTrackPath,
    required String melodyPath,
    int diffusionSteps = 50,
    double lengthAdjust = 1.0,
    double inferenceCfgRate = 0.7,
    bool autoF0Adjust = false,
    int pitchShift = 0,
  }) async* {
    final outputDir = await _pathOutputDir();
    final result = await EmbeddedPython.request('convert', {
      'source_path': melodyPath,
      'target_path': originalTrackPath,
      'diffusion_steps': diffusionSteps,
      'length_adjust': lengthAdjust,
      'inference_cfg_rate': inferenceCfgRate,
      'auto_f0_adjust': autoF0Adjust,
      'pitch_shift': pitchShift,
      'output_dir': outputDir,
    });
    yield* _events(result);
  }

  Stream<Map<String, dynamic>> separate({
    required String audioPath,
    String model = 'UVR-MDX-NET-Inst_HQ_3.onnx',
    String postprocess = '',
    String singleStem = '',
  }) async* {
    final outputDir = await _pathOutputDir();
    final result = await EmbeddedPython.request('separate', {
      'audio_path': audioPath,
      'model': model,
      'postprocess': postprocess,
      'single_stem': singleStem,
      'output_dir': outputDir,
    });
    yield* _events(result);
  }

  Stream<Map<String, dynamic>> extractAudio({
    required String filePath,
    required String title,
  }) async* {
    final outputDir = await _pathOutputDir();
    final result = await EmbeddedPython.request('extract', {
      'source_path': filePath,
      'title': title,
      'output_dir': outputDir,
    });
    yield* _events(result);
  }

  Future<({List<Map<String, dynamic>> segments, String language})>
      transcribeLyrics({
    required String audioPath,
    String? language,
  }) async {
    final result = await EmbeddedPython.request('transcribe', {
      'audio_path': audioPath,
      if (language != null && language.isNotEmpty) 'language': language,
    });
    final error = result['error'];
    if (error != null) throw StateError(error.toString());
    final rawSegments = result['segments'];
    final segments = rawSegments is List
        ? rawSegments
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    return (
      segments: segments,
      language: result['language'] as String? ?? '',
    );
  }

  Stream<Map<String, dynamic>> _events(Map<String, dynamic> result) async* {
    final error = result['error'];
    if (error != null) throw StateError(error.toString());
    final events = result['events'];
    if (events is! List) return;
    for (final event in events) {
      if (event is Map) {
        yield Map<String, dynamic>.from(event);
      }
    }
  }
}
