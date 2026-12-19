import 'dart:collection';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Extracts real amplitude waveform envelopes from local audio files.
///
/// - WAV files (8/16/24/32-bit PCM & 32/64-bit IEEE Float, mono/stereo/multi):
///   parsed directly via [RandomAccessFile] window sampling (<250 KB read, ~2ms).
/// - Compressed formats (.mp3, .m4a, .flac, .aac):
///   delegated to native macOS `AVAudioFile` via `aekou/media_center`, with a
///   deterministic fallback if unavailable.
class WaveformExtractor {
  static const MethodChannel _mediaChannel = MethodChannel('aekou/media_center');
  static const int _maxCacheEntries = 64;
  static const double _minBarHeight = 0.12;

  static final LinkedHashMap<String, List<double>> _cache =
      LinkedHashMap<String, List<double>>();

  static void clearCache() => _cache.clear();

  /// Extract a normalized [barCount]-bar waveform envelope for [primaryPath],
  /// optionally blending an active [secondaryPath] (e.g. separate instrumental stem).
  static Future<List<double>> extractCombined({
    required String primaryPath,
    String? secondaryPath,
    int barCount = 96,
  }) async {
    final primary = await extract(primaryPath, barCount: barCount);
    if (secondaryPath == null ||
        secondaryPath.isEmpty ||
        secondaryPath == primaryPath) {
      return primary;
    }
    final secondary = await extract(secondaryPath, barCount: barCount);
    if (secondary.length != primary.length) return primary;

    final raw = List<double>.generate(
      primary.length,
      (i) => max(primary[i], secondary[i] * 0.85),
    );
    return _normalizeBars(raw);
  }

  static Future<List<double>> extract(
    String filePath, {
    int barCount = 96,
  }) async {
    if (barCount <= 0) return const [];
    final cacheKey = '$filePath|$barCount';
    final cached = _cache.remove(cacheKey);
    if (cached != null) {
      _cache[cacheKey] = cached; // refresh LRU
      return cached;
    }

    List<double>? bars;
    try {
      final file = File(filePath);
      if (await file.exists()) {
        bars = await _tryExtractWav(file, barCount);
        if (bars == null && Platform.isMacOS) {
          bars = await _tryExtractViaNativeMacOS(filePath, barCount);
        }
      }
    } catch (_) {
      bars = null;
    }

    final resolved = bars ?? _fallbackDeterministicBars(filePath, barCount);
    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[cacheKey] = resolved;
    return resolved;
  }

  static Future<List<double>?> _tryExtractViaNativeMacOS(
    String filePath,
    int barCount,
  ) async {
    try {
      final raw = await _mediaChannel.invokeMethod<List<dynamic>>(
        'extractWaveform',
        {'path': filePath, 'barCount': barCount},
      );
      if (raw == null || raw.isEmpty) return null;
      final values = raw.map((e) => (e as num).toDouble()).toList();
      return _normalizeBars(values);
    } catch (_) {
      return null;
    }
  }

  static Future<List<double>?> _tryExtractWav(File file, int barCount) async {
    final raf = await file.open(mode: FileMode.read);
    try {
      final fileLen = await raf.length();
      if (fileLen < 44) return null;

      final headerPrefix = await raf.read(12);
      if (headerPrefix.length < 12) return null;
      final riff = String.fromCharCodes(headerPrefix.sublist(0, 4));
      final wave = String.fromCharCodes(headerPrefix.sublist(8, 12));
      if (riff != 'RIFF' || wave != 'WAVE') return null;

      int audioFormat = 0;
      int channels = 0;
      int blockAlign = 0;
      int bitsPerSample = 0;
      int dataOffset = -1;
      int dataSize = 0;

      var offset = 12;
      final chunkHeaderBuf = Uint8List(8);

      while (offset + 8 <= fileLen) {
        await raf.setPosition(offset);
        final readCount = await raf.readInto(chunkHeaderBuf);
        if (readCount < 8) break;

        final chunkId = String.fromCharCodes(chunkHeaderBuf.sublist(0, 4));
        final headerView = ByteData.sublistView(chunkHeaderBuf);
        final chunkSize = headerView.getUint32(4, Endian.little);
        final payloadOffset = offset + 8;

        if (chunkId == 'fmt ' && chunkSize >= 16) {
          final fmtLen = min(chunkSize, 40);
          final fmtBytes = await raf.read(fmtLen);
          if (fmtBytes.length >= 16) {
            final fmtView = ByteData.sublistView(fmtBytes);
            audioFormat = fmtView.getUint16(0, Endian.little);
            channels = fmtView.getUint16(2, Endian.little);
            blockAlign = fmtView.getUint16(12, Endian.little);
            bitsPerSample = fmtView.getUint16(14, Endian.little);
            // WAVE_FORMAT_EXTENSIBLE (0xFFFE) stores subformat code at byte 24
            if (audioFormat == 0xFFFE && fmtBytes.length >= 26) {
              audioFormat = fmtView.getUint16(24, Endian.little);
            }
          }
        } else if (chunkId == 'data') {
          dataOffset = payloadOffset;
          final remaining = fileLen - payloadOffset;
          dataSize = chunkSize > remaining ? remaining : chunkSize;
          break;
        }

        final paddedSize = chunkSize + (chunkSize.isOdd ? 1 : 0);
        if (paddedSize < 0) break;
        offset = payloadOffset + paddedSize;
      }

      if (dataOffset < 0 ||
          dataSize <= 0 ||
          channels <= 0 ||
          bitsPerSample <= 0) {
        return null;
      }
      if (audioFormat != 1 && audioFormat != 3) {
        return null;
      }

      final bytesPerSample = bitsPerSample ~/ 8;
      if (bytesPerSample <= 0) return null;
      final effectiveBlockAlign = blockAlign > 0
          ? blockAlign
          : channels * bytesPerSample;
      final totalFrames = dataSize ~/ effectiveBlockAlign;
      if (totalFrames <= 0) {
        return List<double>.filled(barCount, _minBarHeight);
      }

      final energies = List<double>.filled(barCount, 0.0);
      const maxWindowFrames = 512;

      for (var i = 0; i < barCount; i++) {
        final bucketStart = (i * totalFrames) ~/ barCount;
        final bucketEnd = max(
          bucketStart + 1,
          ((i + 1) * totalFrames) ~/ barCount,
        );
        final bucketSpan = bucketEnd - bucketStart;
        final sampleFrames = min(maxWindowFrames, bucketSpan);
        final windowStart = bucketStart + ((bucketSpan - sampleFrames) ~/ 2);

        final bytePos = dataOffset + windowStart * effectiveBlockAlign;
        final byteCount = sampleFrames * effectiveBlockAlign;
        if (bytePos + byteCount > dataOffset + dataSize) continue;

        await raf.setPosition(bytePos);
        final buf = await raf.read(byteCount);
        if (buf.length < effectiveBlockAlign) continue;

        final view = ByteData.sublistView(buf);
        final framesRead = buf.length ~/ effectiveBlockAlign;
        double sumSq = 0.0;
        double peak = 0.0;

        for (var f = 0; f < framesRead; f++) {
          final frameBase = f * effectiveBlockAlign;
          double frameAmp = 0.0;
          for (var c = 0; c < channels; c++) {
            final sampleOffset = frameBase + c * bytesPerSample;
            if (sampleOffset + bytesPerSample > buf.length) break;
            final s = _decodeSample(
              view,
              buf,
              sampleOffset,
              audioFormat: audioFormat,
              bitsPerSample: bitsPerSample,
            ).abs();
            frameAmp += s;
          }
          frameAmp /= channels;
          sumSq += frameAmp * frameAmp;
          if (frameAmp > peak) peak = frameAmp;
        }

        final rms = framesRead > 0 ? sqrt(sumSq / framesRead) : 0.0;
        energies[i] = 0.62 * rms + 0.38 * peak;
      }

      return _normalizeBars(energies);
    } finally {
      await raf.close();
    }
  }

  static double _decodeSample(
    ByteData view,
    Uint8List raw,
    int offset, {
    required int audioFormat,
    required int bitsPerSample,
  }) {
    if (audioFormat == 3) {
      if (bitsPerSample == 32) {
        final v = view.getFloat32(offset, Endian.little);
        return v.isFinite ? v.clamp(-1.0, 1.0) : 0.0;
      }
      if (bitsPerSample == 64) {
        final v = view.getFloat64(offset, Endian.little);
        return v.isFinite ? v.clamp(-1.0, 1.0) : 0.0;
      }
      return 0.0;
    }

    // PCM integer formats (audioFormat == 1)
    switch (bitsPerSample) {
      case 8:
        return (raw[offset] - 128) / 128.0;
      case 16:
        return view.getInt16(offset, Endian.little) / 32768.0;
      case 24:
        final b0 = raw[offset];
        final b1 = raw[offset + 1];
        final b2 = raw[offset + 2];
        var val = b0 | (b1 << 8) | (b2 << 16);
        if ((val & 0x800000) != 0) {
          val |= ~0xFFFFFF;
        }
        return val / 8388608.0;
      case 32:
        return view.getInt32(offset, Endian.little) / 2147483648.0;
      default:
        return 0.0;
    }
  }

  static List<double> _normalizeBars(List<double> energies) {
    if (energies.isEmpty) return const [];
    double maxEnergy = 0.0;
    for (final e in energies) {
      if (e.isFinite && e > maxEnergy) maxEnergy = e;
    }
    if (maxEnergy <= 1e-6) {
      return List<double>.filled(energies.length, _minBarHeight);
    }

    return List<double>.generate(energies.length, (i) {
      final norm = (energies[i].isFinite ? energies[i] : 0.0) / maxEnergy;
      final curved = pow(norm.clamp(0.0, 1.0), 0.62).toDouble();
      return (_minBarHeight + (1.0 - _minBarHeight) * curved).clamp(
        _minBarHeight,
        1.0,
      );
    });
  }

  static List<double> _fallbackDeterministicBars(String seedStr, int count) {
    var seed = 1337;
    for (final c in seedStr.codeUnits) {
      seed = ((seed * 31) + c) & 0x7fffffff;
    }
    final rng = Random(seed);
    return List<double>.generate(count, (i) {
      final env = sin((i / max(1, count - 1)) * pi);
      final base = 0.22 + 0.55 * env + 0.23 * rng.nextDouble();
      return base.clamp(_minBarHeight, 1.0);
    });
  }
}
