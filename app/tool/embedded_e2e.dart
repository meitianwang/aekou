import 'dart:convert';
import 'dart:io';

import 'package:aekou_app/services/embedded_python.dart';

Future<void> main() async {
  final out = Directory('/tmp/aekou-e2e');
  if (await out.exists()) await out.delete(recursive: true);
  await out.create(recursive: true);

  final status = await EmbeddedPython.request('status', const {});
  print('STATUS ${jsonEncode(status)}');
  if (status['error'] != null) {
    throw StateError('status failed: ${status['error']}');
  }

  final separated = await EmbeddedPython.request('separate', {
    'audio_path': '/tmp/asep-test/speech5.wav',
    'model': 'UVR-MDX-NET-Inst_HQ_3.onnx',
    'postprocess': 'both',
    'output_dir': '${out.path}/separate',
  });
  print('SEPARATE ${jsonEncode(separated)}');
  if (separated['error'] != null) {
    throw StateError('separate failed: ${separated['error']}');
  }
  final stems = (separated['events'] as List)
      .whereType<Map>()
      .where((event) => event['type'] == 'stem')
      .toList();
  if (stems.isEmpty ||
      stems.any((event) => !File(event['path'] as String).existsSync())) {
    throw StateError('separation did not produce local stem paths');
  }

  final converted = await EmbeddedPython.request('convert', {
    'source_path': '/tmp/aekou-convert-source.wav',
    'target_path': '/tmp/aekou-convert-target.wav',
    'diffusion_steps': 10,
    'length_adjust': 1.0,
    'inference_cfg_rate': 0.7,
    'auto_f0_adjust': false,
    'pitch_shift': 0,
    'output_dir': '${out.path}/convert',
  });
  print('CONVERT ${jsonEncode(converted)}');
  if (converted['error'] != null) {
    throw StateError('convert failed: ${converted['error']}');
  }
  final done = (converted['events'] as List)
      .whereType<Map>()
      .where((event) => event['type'] == 'done')
      .toList();
  if (done.isEmpty || !File(done.single['path'] as String).existsSync()) {
    throw StateError('conversion did not produce a local output file');
  }

  await File('${out.path}/evidence.json').writeAsString(jsonEncode({
    'status': status,
    'separation': separated,
    'conversion': converted,
  }));
  print('E2E_OK ${out.path}/evidence.json');
}
