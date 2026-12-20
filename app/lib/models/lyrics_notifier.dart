import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/embedded_python.dart';
import '../services/lyrics_service.dart';

enum LyricsStatus {
  idle,
  loading,
  transcribing,
  ready,
  instrumental,
  error,
}

class LyricsState {
  final String? audioPath;
  final String? transcribePath;
  final List<LyricLine> lines;
  final LyricsStatus status;
  final LyricsSource source;
  final String? errorMessage;

  const LyricsState({
    this.audioPath,
    this.transcribePath,
    this.lines = const [],
    this.status = LyricsStatus.idle,
    this.source = LyricsSource.none,
    this.errorMessage,
  });

  LyricsState copyWith({
    String? audioPath,
    String? transcribePath,
    List<LyricLine>? lines,
    LyricsStatus? status,
    LyricsSource? source,
    String? errorMessage,
    bool clearError = false,
  }) {
    return LyricsState(
      audioPath: audioPath ?? this.audioPath,
      transcribePath: transcribePath ?? this.transcribePath,
      lines: lines ?? this.lines,
      status: status ?? this.status,
      source: source ?? this.source,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final lyricsServiceProvider = Provider<LyricsService>((ref) => LyricsService());

class LyricsNotifier extends StateNotifier<LyricsState> {
  final LyricsService _service;
  final bool _autoTranscribeEnabled;
  final bool Function() _isEngineBusy;

  int _requestToken = 0;

  LyricsNotifier(
    this._service, {
    bool autoTranscribeEnabled = true,
    bool Function()? isEngineBusy,
  }) : _autoTranscribeEnabled = autoTranscribeEnabled,
       _isEngineBusy = isEngineBusy ?? (() => EmbeddedPython.isBusy),
       super(const LyricsState());

  Future<void> syncTrack({
    required String? audioPath,
    String? transcribePath,
  }) async {
    final normalizedPath = (audioPath != null && audioPath.isNotEmpty)
        ? audioPath
        : null;
    final normalizedTranscribe =
        (transcribePath != null && transcribePath.isNotEmpty)
        ? transcribePath
        : normalizedPath;

    if (normalizedPath == state.audioPath &&
        state.status != LyricsStatus.idle) {
      return;
    }

    final token = ++_requestToken;
    if (normalizedPath == null) {
      state = const LyricsState();
      return;
    }

    state = LyricsState(
      audioPath: normalizedPath,
      transcribePath: normalizedTranscribe,
      status: LyricsStatus.loading,
    );

    final cached = await _service.loadCached(normalizedPath);
    if (!mounted || token != _requestToken) return;

    if (cached != null) {
      if (cached.lines.isNotEmpty) {
        state = LyricsState(
          audioPath: normalizedPath,
          transcribePath: normalizedTranscribe,
          lines: cached.lines,
          status: LyricsStatus.ready,
          source: cached.source,
        );
      } else {
        state = LyricsState(
          audioPath: normalizedPath,
          transcribePath: normalizedTranscribe,
          status: LyricsStatus.instrumental,
          source: cached.source,
        );
      }
      return;
    }

    if (!_autoTranscribeEnabled || normalizedTranscribe == null) {
      state = LyricsState(
        audioPath: normalizedPath,
        transcribePath: normalizedTranscribe,
        status: LyricsStatus.idle,
      );
      return;
    }

    if (!await File(normalizedTranscribe).exists()) {
      if (!mounted || token != _requestToken) return;
      state = LyricsState(
        audioPath: normalizedPath,
        transcribePath: normalizedTranscribe,
        status: LyricsStatus.idle,
      );
      return;
    }

    // Do not stall playback UI behind an active convert/separate task.
    if (_isEngineBusy()) {
      state = LyricsState(
        audioPath: normalizedPath,
        transcribePath: normalizedTranscribe,
        status: LyricsStatus.idle,
      );
      return;
    }

    await _runTranscribe(
      token: token,
      audioPath: normalizedPath,
      transcribePath: normalizedTranscribe,
    );
  }

  Future<void> transcribeCurrent() async {
    final audioPath = state.audioPath;
    final transcribePath = state.transcribePath ?? audioPath;
    if (audioPath == null || transcribePath == null) return;
    if (state.status == LyricsStatus.transcribing) return;

    final token = ++_requestToken;
    await _runTranscribe(
      token: token,
      audioPath: audioPath,
      transcribePath: transcribePath,
    );
  }

  Future<void> _runTranscribe({
    required int token,
    required String audioPath,
    required String transcribePath,
  }) async {
    final savePath = LyricsService.sidecarPathFor(audioPath);
    state = LyricsState(
      audioPath: audioPath,
      transcribePath: transcribePath,
      lines: state.audioPath == audioPath ? state.lines : const [],
      status: LyricsStatus.transcribing,
      source: state.audioPath == audioPath ? state.source : LyricsSource.none,
    );

    try {
      final parsed = await _service.transcribeAndCache(transcribePath, savePath);
      if (!mounted || token != _requestToken) return;

      if (parsed.lines.isNotEmpty) {
        state = LyricsState(
          audioPath: audioPath,
          transcribePath: transcribePath,
          lines: parsed.lines,
          status: LyricsStatus.ready,
          source: LyricsSource.whisper,
        );
      } else {
        state = LyricsState(
          audioPath: audioPath,
          transcribePath: transcribePath,
          status: LyricsStatus.instrumental,
          source: LyricsSource.whisper,
        );
      }
    } catch (e) {
      debugPrint('[Lyrics] Transcribe failed for $audioPath: $e');
      if (!mounted || token != _requestToken) return;
      state = LyricsState(
        audioPath: audioPath,
        transcribePath: transcribePath,
        status: LyricsStatus.error,
        errorMessage: e.toString(),
      );
    }
  }

  Future<bool> importLrc(String sourceLrcPath) async {
    final audioPath = state.audioPath;
    if (audioPath == null) return false;
    final savePath = LyricsService.sidecarPathFor(audioPath);
    final token = ++_requestToken;

    try {
      final parsed = await _service.importFromFile(sourceLrcPath, savePath);
      if (!mounted || token != _requestToken) return true;
      state = LyricsState(
        audioPath: audioPath,
        transcribePath: state.transcribePath,
        lines: parsed.lines,
        status: LyricsStatus.ready,
        source: LyricsSource.lrc,
      );
      return true;
    } catch (e) {
      debugPrint('[Lyrics] Import failed: $e');
      if (!mounted || token != _requestToken) return false;
      state = state.copyWith(errorMessage: e.toString());
      return false;
    }
  }

  Future<void> saveEditedLines(List<LyricLine> rawLines) async {
    final audioPath = state.audioPath;
    if (audioPath == null) return;
    ++_requestToken;
    final normalized = normalizeLyricLines(rawLines);
    if (normalized.isEmpty) {
      await _service.deleteCached(audioPath);
      if (!mounted) return;
      state = LyricsState(
        audioPath: audioPath,
        transcribePath: state.transcribePath,
        status: LyricsStatus.idle,
      );
      return;
    }

    final savePath = LyricsService.sidecarPathFor(audioPath);
    await _service.saveSidecar(
      savePath,
      normalized,
      source: LyricsSource.edited,
    );
    if (!mounted) return;
    state = LyricsState(
      audioPath: audioPath,
      transcribePath: state.transcribePath,
      lines: normalized,
      status: LyricsStatus.ready,
      source: LyricsSource.edited,
    );
  }

  Future<void> clearLyrics() async {
    final audioPath = state.audioPath;
    if (audioPath == null) return;
    ++_requestToken;
    await _service.deleteCached(audioPath);
    if (!mounted) return;
    state = LyricsState(
      audioPath: audioPath,
      transcribePath: state.transcribePath,
      status: LyricsStatus.idle,
    );
  }
}

final lyricsProvider = StateNotifierProvider<LyricsNotifier, LyricsState>((
  ref,
) {
  return LyricsNotifier(ref.read(lyricsServiceProvider));
});
