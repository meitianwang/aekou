import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:aekou_app/l10n/app_localizations.dart';
import 'package:aekou_app/models/convert_notifier.dart';
import 'package:aekou_app/models/convert_state.dart';
import 'package:aekou_app/models/mixer_notifier.dart';
import 'package:aekou_app/models/mixer_state.dart';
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

  test('AudioMixer builds atempo chain, preserves stereo, and clamps duration to vocals', () async {
    expect(
      AudioMixer.buildFilterComplex(speed: 1.0),
      'amix=inputs=2:duration=first:dropout_transition=0:normalize=0',
    );
    expect(
      AudioMixer.buildFilterComplex(speed: 1.25),
      '[1:a]atempo=1.250000[inst];[0:a][inst]amix=inputs=2:duration=first:dropout_transition=0:normalize=0',
    );
    expect(
      AudioMixer.buildFilterComplex(speed: 0.8),
      '[1:a]atempo=0.800000[inst];[0:a][inst]amix=inputs=2:duration=first:dropout_transition=0:normalize=0',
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
      expect(_readWavChannels(File(mixedFastPath)), 2);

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

      // Longer instrumental must not pad trailing silence beyond converted vocals.
      final shortVocals = File('${root.path}/vocals_short.wav')
        ..writeAsBytesSync(_buildSilentWav(durationSeconds: 1.8));
      final longInst = File('${root.path}/inst_long.wav')
        ..writeAsBytesSync(_buildSilentWav(durationSeconds: 3.5));
      final clampedPath = await AudioMixer.mix(
        vocalsPath: shortVocals.path,
        instrumentalPath: longInst.path,
        speed: 1.0,
        outputDirectory: Directory('${root.path}/out'),
      );
      expect(_readWavDurationSeconds(File(clampedPath)), closeTo(1.8, 0.08));
    } finally {
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    }
  });

  test(
    'ConvertNotifier never falls back to reference timbre instrumental or stale target stems',
    () async {
      final root = await Directory.systemTemp.createTemp('aekou-silence-test-');
      try {
        final timbreFile = File('${root.path}/timbre_37s.wav')
          ..writeAsBytesSync(_buildSilentWav(durationSeconds: 3.7));
        final songA = File('${root.path}/song_a_42s.wav')
          ..writeAsBytesSync(_buildSilentWav(durationSeconds: 4.2));
        final songB = File('${root.path}/song_b_28s.wav')
          ..writeAsBytesSync(_buildSilentWav(durationSeconds: 2.8));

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

        // Song A: both source & target separation + mergeWithInstrumental enabled.
        notifier.setOriginalTrack(timbreFile.path, '爱情转移');
        notifier.setMelody(songA.path, '发如雪');
        notifier.updateSepSettings(
          const SepSettings(sourceEnabled: true, targetEnabled: true),
        );
        notifier.setMergeInstrumental(true);
        await notifier.startConvert();
        expect(notifier.state.status, ConvertStatus.done);
        expect(notifier.state.mergedFilePath, isNotNull);

        // Song B: switch melody to clean vocal clip and disable target separation.
        // Neither Song A's 4.2s instrumental nor the 3.7s reference timbre's
        // instrumental may leak into Song B.
        notifier.setMelody(songB.path, '偏偏喜欢你');
        notifier.setMergeInstrumental(true);
        notifier.updateSepSettings(
          const SepSettings(sourceEnabled: true, targetEnabled: false),
        );
        expect(notifier.state.mergeWithInstrumental, isFalse);
        expect(notifier.state.targetInstrumentalPath, isNull);
        expect(notifier.state.targetStemPaths, isNull);

        await notifier.startConvert();
        expect(notifier.state.status, ConvertStatus.done);
        expect(notifier.state.mergedFilePath, isNull);

        final history = await historyDb.loadHistory();
        expect(history.first.targetName, '偏偏喜欢你');
        expect(history.first.instrumentalPath, isNull);
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );

  test('MixerNotifier.resolveActiveMaster ignores muted longer stems', () {
    final tracks = {
      TrackIds.originalVocals: const TrackState(
        trackId: TrackIds.originalVocals,
        isMuted: true,
      ),
      TrackIds.aiVocals: const TrackState(
        trackId: TrackIds.aiVocals,
        isMuted: false,
      ),
    };
    final durations = {
      TrackIds.originalVocals: const Duration(milliseconds: 37520),
      TrackIds.aiVocals: const Duration(milliseconds: 28760),
    };

    final resolved = MixerNotifier.resolveActiveMaster(tracks, durations);
    expect(resolved.masterTrackId, TrackIds.aiVocals);
    expect(resolved.duration, const Duration(milliseconds: 28760));
  });
}

class _RecordingInferenceApi extends InferenceApi {
  final Directory root;
  final List<double> recordedLengthAdjusts = [];
  int _counter = 0;

  _RecordingInferenceApi(this.root);

  @override
  Stream<Map<String, dynamic>> separate({
    required String audioPath,
    String model = 'UVR-MDX-NET-Inst_HQ_3.onnx',
    String postprocess = '',
    String singleStem = '',
  }) async* {
    final dur = _readWavDurationSeconds(File(audioPath));
    final vocalsOut = File('${root.path}/sep_vocals_${_counter++}.wav')
      ..writeAsBytesSync(_buildSilentWav(durationSeconds: dur));
    final instOut = File('${root.path}/sep_inst_${_counter++}.wav')
      ..writeAsBytesSync(_buildSilentWav(durationSeconds: dur));
    yield {
      'type': 'stem',
      'name': 'Vocals',
      'filename': 'vocals.wav',
      'path': vocalsOut.path,
    };
    yield {
      'type': 'stem',
      'name': 'Instrumental',
      'filename': 'inst.wav',
      'path': instOut.path,
    };
    yield {'type': 'done'};
  }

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
    final melodyDur = File(melodyPath).existsSync()
        ? _readWavDurationSeconds(File(melodyPath))
        : 2.0;
    final out = File('${root.path}/delivered_${_counter++}.wav')
      ..writeAsBytesSync(
        _buildSilentWav(durationSeconds: melodyDur * lengthAdjust),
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

int _readWavChannels(File file) {
  final bytes = file.readAsBytesSync();
  final view = ByteData.sublistView(bytes);
  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    final size = view.getUint32(offset + 4, Endian.little);
    if (id == 'fmt ') {
      return view.getUint16(offset + 8 + 2, Endian.little);
    }
    offset += 8 + size + (size.isOdd ? 1 : 0);
  }
  throw StateError('Invalid WAV header in ${file.path}');
}
