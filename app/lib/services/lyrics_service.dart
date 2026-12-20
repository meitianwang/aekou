import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'inference_api.dart';

/// A single timestamped lyric line.
class LyricLine {
  final String text;
  final Duration startTime;
  final Duration endTime;

  const LyricLine({
    required this.text,
    required this.startTime,
    required this.endTime,
  });
}

enum LyricsSource { none, lrc, whisper, edited }

class ParsedLyrics {
  final List<LyricLine> lines;
  final LyricsSource source;
  final bool isInstrumental;

  const ParsedLyrics({
    required this.lines,
    this.source = LyricsSource.none,
    this.isInstrumental = false,
  });
}

/// Returns the index of the currently active lyric line for [position],
/// or -1 when playback is before the first line or [lines] is empty.
int activeLyricIndex(List<LyricLine> lines, Duration position) {
  if (lines.isEmpty) return -1;
  final posMs = position.inMilliseconds;
  if (posMs < lines.first.startTime.inMilliseconds) return -1;

  var lo = 0;
  var hi = lines.length - 1;
  var best = -1;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    if (lines[mid].startTime.inMilliseconds <= posMs) {
      best = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return best;
}

/// Formats [duration] as standard LRC timestamp content (`mm:ss.xx`).
String formatLrcTimestamp(Duration duration) {
  final totalMs = duration.inMilliseconds.clamp(0, 359999999);
  final minutes = (totalMs ~/ 60000).toString().padLeft(2, '0');
  final seconds = ((totalMs % 60000) ~/ 1000).toString().padLeft(2, '0');
  final centis = ((totalMs % 1000) ~/ 10).toString().padLeft(2, '0');
  return '$minutes:$seconds.$centis';
}

/// Normalizes a list of lyric lines by filtering blank text, sorting by
/// [LyricLine.startTime], and filling monotonic [LyricLine.endTime] values.
List<LyricLine> normalizeLyricLines(List<LyricLine> rawLines) {
  final cleaned = rawLines
      .map(
        (l) => (
          startMs: l.startTime.inMilliseconds < 0
              ? 0
              : l.startTime.inMilliseconds,
          text: l.text.trim(),
        ),
      )
      .where((e) => e.text.isNotEmpty)
      .toList();
  if (cleaned.isEmpty) return const [];

  cleaned.sort((a, b) => a.startMs.compareTo(b.startMs));
  final result = <LyricLine>[];
  for (var i = 0; i < cleaned.length; i++) {
    final startMs = cleaned[i].startMs;
    final endMs = (i + 1 < cleaned.length)
        ? (cleaned[i + 1].startMs > startMs
              ? cleaned[i + 1].startMs
              : startMs + 500)
        : startMs + 4000;
    result.add(
      LyricLine(
        text: cleaned[i].text,
        startTime: Duration(milliseconds: startMs),
        endTime: Duration(milliseconds: endMs),
      ),
    );
  }
  return result;
}

/// Parser and formatter for standard `.lrc` lyric files.
class LrcCodec {
  static const _instrumentalMarker = '# aekou:instrumental';
  static const _sourceWhisperMarker = '# aekou:source=whisper';
  static const _sourceLrcMarker = '# aekou:source=lrc';
  static const _sourceEditedMarker = '# aekou:source=edited';

  static final RegExp _timestampPattern = RegExp(
    r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]',
  );
  static final RegExp _offsetPattern = RegExp(
    r'^\[offset:\s*([+-]?\d+)\s*\]$',
    caseSensitive: false,
  );
  static final RegExp _metaTagPattern = RegExp(r'^\[[a-zA-Z]+:.*\]$');

  static ParsedLyrics parse(
    String raw, {
    LyricsSource defaultSource = LyricsSource.lrc,
  }) {
    var source = defaultSource;
    var isInstrumental = false;
    var offsetMs = 0;
    final entries = <({int startMs, String text})>[];

    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line == _instrumentalMarker) {
        isInstrumental = true;
        continue;
      }
      if (line == _sourceWhisperMarker) {
        source = LyricsSource.whisper;
        continue;
      }
      if (line == _sourceLrcMarker) {
        source = LyricsSource.lrc;
        continue;
      }
      if (line == _sourceEditedMarker) {
        source = LyricsSource.edited;
        continue;
      }
      if (line.startsWith('#')) continue;

      final offsetMatch = _offsetPattern.firstMatch(line);
      if (offsetMatch != null) {
        offsetMs = int.tryParse(offsetMatch.group(1)!) ?? 0;
        continue;
      }

      final matches = _timestampPattern.allMatches(line).toList();
      if (matches.isEmpty) {
        // Ignore pure metadata tags like [ti:...] [ar:...] [al:...].
        if (_metaTagPattern.hasMatch(line)) continue;
        continue;
      }

      final text = line.replaceAll(_timestampPattern, '').trim();
      if (text.isEmpty) continue;

      for (final m in matches) {
        final min = int.tryParse(m.group(1)!) ?? 0;
        final sec = int.tryParse(m.group(2)!) ?? 0;
        final fracStr = m.group(3) ?? '';
        var ms = 0;
        if (fracStr.isNotEmpty) {
          if (fracStr.length == 1) {
            ms = int.parse(fracStr) * 100;
          } else if (fracStr.length == 2) {
            ms = int.parse(fracStr) * 10;
          } else {
            ms = int.parse(fracStr.substring(0, 3));
          }
        }
        final startMs = (min * 60 + sec) * 1000 + ms + offsetMs;
        entries.add((startMs: startMs < 0 ? 0 : startMs, text: text));
      }
    }

    if (entries.isEmpty) {
      return ParsedLyrics(
        lines: const [],
        source: source,
        isInstrumental: isInstrumental,
      );
    }

    entries.sort((a, b) => a.startMs.compareTo(b.startMs));
    final lines = <LyricLine>[];
    for (var i = 0; i < entries.length; i++) {
      final startMs = entries[i].startMs;
      final endMs = (i + 1 < entries.length)
          ? (entries[i + 1].startMs > startMs
                ? entries[i + 1].startMs
                : startMs + 1000)
          : startMs + 4000;
      lines.add(
        LyricLine(
          text: entries[i].text,
          startTime: Duration(milliseconds: startMs),
          endTime: Duration(milliseconds: endMs),
        ),
      );
    }
    return ParsedLyrics(lines: lines, source: source, isInstrumental: false);
  }

  static String format(
    List<LyricLine> lines, {
    LyricsSource source = LyricsSource.whisper,
    bool isInstrumental = false,
  }) {
    final buf = StringBuffer();
    if (source == LyricsSource.whisper) {
      buf.writeln(_sourceWhisperMarker);
    } else if (source == LyricsSource.lrc) {
      buf.writeln(_sourceLrcMarker);
    } else if (source == LyricsSource.edited) {
      buf.writeln(_sourceEditedMarker);
    }
    if (isInstrumental || lines.isEmpty) {
      buf.writeln(_instrumentalMarker);
      return buf.toString();
    }
    for (final line in lines) {
      buf.writeln('[${formatLrcTimestamp(line.startTime)}]${line.text.trim()}');
    }
    return buf.toString();
  }
}

/// Manages local `.lrc` sidecar files and offline Whisper lyric transcription.
class LyricsService {
  final InferenceApi _inferenceApi;
  final Map<String, Future<ParsedLyrics>> _inFlight = {};

  LyricsService({InferenceApi? inferenceApi})
    : _inferenceApi = inferenceApi ?? InferenceApi();

  /// Derives the canonical sidecar `.lrc` path next to [audioPath].
  /// For stems named `<id>_vocals.wav`, maps to `<id>.lrc`.
  static String sidecarPathFor(String audioPath) {
    final dir = p.dirname(audioPath);
    var base = p.basenameWithoutExtension(audioPath);
    if (base.endsWith('_vocals')) {
      base = base.substring(0, base.length - '_vocals'.length);
    } else if (base.endsWith('_instrumental')) {
      base = base.substring(0, base.length - '_instrumental'.length);
    }
    return p.join(dir, '$base.lrc');
  }

  Future<ParsedLyrics?> loadCached(String audioPath) async {
    final candidates = <String>[
      sidecarPathFor(audioPath),
      p.join(
        p.dirname(audioPath),
        '${p.basenameWithoutExtension(audioPath)}.lrc',
      ),
    ];
    final seen = <String>{};
    for (final path in candidates) {
      if (!seen.add(path)) continue;
      final file = File(path);
      if (await file.exists()) {
        try {
          final raw = await file.readAsString();
          final parsed = LrcCodec.parse(raw);
          if (parsed.lines.isNotEmpty || parsed.isInstrumental) {
            return parsed;
          }
        } catch (_) {
          // Ignore unreadable sidecar and allow re-transcription.
        }
      }
    }
    return null;
  }

  Future<void> saveSidecar(
    String savePath,
    List<LyricLine> lines, {
    required LyricsSource source,
    bool isInstrumental = false,
  }) async {
    final file = File(savePath);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      LrcCodec.format(lines, source: source, isInstrumental: isInstrumental),
    );
  }

  Future<ParsedLyrics> importFromFile(
    String sourceLrcPath,
    String savePath,
  ) async {
    final raw = await File(sourceLrcPath).readAsString();
    final parsed = LrcCodec.parse(raw, defaultSource: LyricsSource.lrc);
    if (parsed.lines.isEmpty) {
      throw const FormatException('No timestamped lyrics found in LRC file.');
    }
    await saveSidecar(savePath, parsed.lines, source: LyricsSource.lrc);
    return parsed;
  }

  Future<void> deleteCached(String audioPath) async {
    final candidates = <String>{
      sidecarPathFor(audioPath),
      p.join(
        p.dirname(audioPath),
        '${p.basenameWithoutExtension(audioPath)}.lrc',
      ),
    };
    for (final path in candidates) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  Future<ParsedLyrics> transcribeAndCache(
    String audioPath,
    String savePath, {
    String? language,
  }) {
    final existing = _inFlight[savePath];
    if (existing != null) return existing;

    final future = _doTranscribe(audioPath, savePath, language: language);
    _inFlight[savePath] = future;
    future.whenComplete(() {
      if (identical(_inFlight[savePath], future)) {
        _inFlight.remove(savePath);
      }
    });
    return future;
  }

  Future<ParsedLyrics> _doTranscribe(
    String audioPath,
    String savePath, {
    String? language,
  }) async {
    final res = await _inferenceApi.transcribeLyrics(
      audioPath: audioPath,
      language: language,
    );
    final lines = <LyricLine>[];
    for (final seg in res.segments) {
      final text = (seg['text'] as String? ?? '').trim();
      if (text.isEmpty) continue;
      final startMs = (seg['start_ms'] as num?)?.toInt() ?? 0;
      final endMs = (seg['end_ms'] as num?)?.toInt() ?? (startMs + 2500);
      lines.add(
        LyricLine(
          text: text,
          startTime: Duration(milliseconds: startMs < 0 ? 0 : startMs),
          endTime: Duration(
            milliseconds: endMs > startMs ? endMs : startMs + 500,
          ),
        ),
      );
    }

    final isInstrumental = lines.isEmpty;
    await saveSidecar(
      savePath,
      lines,
      source: LyricsSource.whisper,
      isInstrumental: isInstrumental,
    );
    return ParsedLyrics(
      lines: lines,
      source: LyricsSource.whisper,
      isInstrumental: isInstrumental,
    );
  }
}
