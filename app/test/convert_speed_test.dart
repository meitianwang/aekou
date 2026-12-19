import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:aekou_app/l10n/app_localizations.dart';
import 'package:aekou_app/models/convert_notifier.dart';
import 'package:aekou_app/models/convert_state.dart';
import 'package:aekou_app/services/audio_mixer.dart';
import 'package:aekou_app/services/history_db.dart';
import 'package:aekou_app/services/inference_api.dart';
import 'package:aekou_app/services/portal_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ConvertParams maps UI speed multiplier to reciprocal length_adjust', () {
    expect(const ConvertParams(lengthAdjust: 1.0).effectiveLengthAdjust, 1.0);
    expect(
      const ConvertParams(lengthAdjust: 1.25).effectiveLengthAdjust,
      closeTo(0.8, 1e-9),
    );
    expect(
      const ConvertParams(lengthAdjust: 0.8).effectiveLengthAdjust,
      closeTo(1.25, 1e-9),
    );
    expect(
      const ConvertParams(lengthAdjust: 2.0).effectiveLengthAdjust,
      closeTo(0.5, 1e-9),
    );
    expect(
      const ConvertParams(lengthAdjust: 0.5).effectiveLengthAdjust,
      closeTo(2.0, 1e-9),
    );
    expect(ConvertParams.speedToLengthAdjust(0), 1.0);
    expect(ConvertParams.speedToLengthAdjust(-1), 1.0);
  });

  test(
    'ConvertNotifier passes reciprocal length_adjust to engine while saving UI speed in history',
    () async {
      final root = await Directory.systemTemp.createTemp('aekou-speed-test-');
      try {
        final timbreFile = File('${root.path}/timbre.wav')
          ..writeAsBytesSync(_buildSilentWav(durationSeconds: 1.0));
        final melodyFile = File('${root.path}/melody.wav')
          ..writeAsBytesSync(_buildSilentWav(durationSeconds: 2.0));

        final fakeApi = _RecordingInferenceApi(root);
        final historyDb = HistoryDB.forTesting(Directory('${root.path}/hist'));
        final portalApi = PortalApi(
          directory: Directory('${root.path}/works'),
          durationReader: (_) async => 2,
        );
        final notifier = ConvertNotifier(
          fakeApi,
          historyDb,
          portalApi,
          () => lookupAppLocalizations(const Locale('zh')),
          outputsDirectory: Directory('${root.path}/outputs'),
        );

        notifier.setOriginalTrack(timbreFile.path, '爱情转移');
        notifier.setMelody(melodyFile.path, '偏偏喜欢你');
        notifier.updateParams(
          notifier.state.params.copyWith(lengthAdjust: 1.25, pitchShift: -1),
        );

        await notifier.startConvert();

        expect(notifier.state.status, ConvertStatus.done);
        expect(fakeApi.recordedLengthAdjusts, [closeTo(0.8, 1e-9)]);

        final history = await historyDb.loadHistory();
        expect(history.single.lengthAdjust, 1.25);

        // Now test slowing down (0.8x speed -> 1.25x duration length_adjust)
        notifier.updateParams(
          notifier.state.params.copyWith(lengthAdjust: 0.8),
        );
        await notifier.startConvert();

        expect(notifier.state.status, ConvertStatus.done);
        expect(
          fakeApi.recordedLengthAdjusts.last,
          closeTo(1.25, 1e-9),
        );
        final updatedHistory = await historyDb.loadHistory();
        expect(updatedHistory.first.lengthAdjust, 0.8);
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  test('AudioMixer builds atempo chain for non-unity speed and time-stretches accompaniment', () async {
    expect(
      AudioMixer.buildFilterComplex(speed: 1.0),
      'amix=inputs=2:duration=longest:dropout_transition=0:normalize=0',
    );
    expect(
      AudioMixer.buildFilterComplex(speed: 1.25),
      '[1:a]atempo=1.250000[inst];[0:a][inst]amix=inputs=2:duration=longest:dropout_transition=0:normalize=0',
    );
    expect(
      AudioMixer.buildFilterComplex(speed: 0.8),
      '[1:a]atempo=0.800000[inst];[0:a][inst]amix=inputs=2:duration=longest:dropout_transition=0:normalize=0',
    );

    final root = await Directory.systemTemp.createTemp('aekou-mixer-speed-');
    try {
      // Simulate 1.25x speed conversion on a 2.0s track:
      // vocals output from Seed-VC is 1.6s, original instrumental is 2.0s.
      final fastVocals = File('${root.path}/vocals_fast.wav')
        ..writeAsBytesSync(_buildSilentWav(durationSeconds: 1.6));
      final originalInst = File('${root.path}/inst.wav')
        ..writeAsBytesSync(_buildSilentWav(durationSeconds: 2.0));

      final mixedFastPath = await AudioMixer.mix(
        vocalsPath: fastVocals.path,
        instrumentalPath: originalInst.path,
        speed: 1.25,
        outputDirectory: Directory('${root.path}/out'),
      );
      final fastDuration = _readWavDurationSeconds(File(mixedFastPath));
      expect(fastDuration, closeTo(1.6, 0.08));

      // Simulate 0.8x speed conversion on a 2.0s track:
      // vocals output from Seed-VC is 2.5s, original instrumental is 2.0s.
      final slowVocals = File('${root.path}/vocals_slow.wav')
        ..writeAsBytesSync(_buildSilentWav(durationSeconds: 2.5));
      final mixedSlowPath = await AudioMixer.mix(
        vocalsPath: slowVocals.path,
        instrumentalPath: originalInst.path,
        speed: 0.8,
        outputDirectory: Directory('${root.path}/out'),
      );
      final slowDuration = _readWavDurationSeconds(File(mixedSlowPath));
      expect(slowDuration, closeTo(2.5, 0.08));
    } finally {
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    }
  });
}

class _RecordingInferenceApi extends InferenceApi {
  final Directory root;
  final List<double> recordedLengthAdjusts = [];
  int _counter = 0;

  _RecordingInferenceApi(this.root);

  @override
  Stream<Map<String, dynamic>> convert({
    required String originalTrackPath,
    required String melodyPath,
    int diffusionSteps = 50,
    double lengthAdjust = 1.0,
    double inferenceCfgRate = 0.7,
    bool autoF0Adjust = false,
    int pitchShift = 0,
  }) async* {
    recordedLengthAdjusts.add(lengthAdjust);
    final out = File('${root.path}/delivered_${_counter++}.wav')
      ..writeAsBytesSync(
        _buildSilentWav(durationSeconds: 2.0 * lengthAdjust),
      );
    yield {'type': 'chunk'};
    yield {'type': 'done', 'path': out.path};
  }
}

Uint8List _buildSilentWav({
  required double durationSeconds,
  int sampleRate = 44100,
}) {
  final numSamples = (durationSeconds * sampleRate).round();
  final dataSize = numSamples * 2; // 16-bit mono
  final buffer = ByteData(44 + dataSize);

  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      buffer.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  buffer.setUint32(4, 36 + dataSize, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  buffer.setUint32(16, 16, Endian.little); // PCM chunk size
  buffer.setUint16(20, 1, Endian.little); // PCM format
  buffer.setUint16(22, 1, Endian.little); // 1 channel
  buffer.setUint32(24, sampleRate, Endian.little);
  buffer.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  buffer.setUint16(32, 2, Endian.little); // block align
  buffer.setUint16(34, 16, Endian.little); // bits per sample
  writeAscii(36, 'data');
  buffer.setUint32(40, dataSize, Endian.little);

  return buffer.buffer.asUint8List();
}

double _readWavDurationSeconds(File file) {
  final bytes = file.readAsBytesSync();
  final view = ByteData.sublistView(bytes);
  var offset = 12;
  var byteRate = 0;
  var dataSize = 0;
  while (offset + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    final size = view.getUint32(offset + 4, Endian.little);
    if (id == 'fmt ') {
      byteRate = view.getUint32(offset + 8 + 8, Endian.little);
    } else if (id == 'data') {
      dataSize = size;
      break;
    }
    offset += 8 + size + (size.isOdd ? 1 : 0);
  }
  if (byteRate <= 0) {
    throw StateError('Invalid WAV header in ${file.path}');
  }
  return dataSize / byteRate;
}
