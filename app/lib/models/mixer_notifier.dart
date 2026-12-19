import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'mixer_state.dart';

/// Track IDs used consistently across the mixer.
class TrackIds {
  static const originalVocals = 'original_vocals';
  static const instrumental = 'instrumental';
  static const aiVocals = 'ai_vocals';
}

class MixerNotifier extends StateNotifier<MixerState> {
  final Map<String, AudioPlayer> _players = {};
  final Map<String, Duration> _durations = {};
  StreamSubscription? _positionSub;
  StreamSubscription? _stateSub;
  String? _masterTrackId;

  MixerNotifier() : super(const MixerState());

  /// Compute active playback duration and master track ID from [tracks] and [durations].
  /// Only audible (unmuted / solo-passing) tracks determine playback duration,
  /// so a muted longer stem never pads trailing silence at the end of playback.
  static ({String? masterTrackId, Duration duration}) resolveActiveMaster(
    Map<String, TrackState> tracks,
    Map<String, Duration> durations,
  ) {
    if (tracks.isEmpty) {
      return (masterTrackId: null, duration: Duration.zero);
    }

    final hasSolo = tracks.values.any((t) => t.isSolo);
    bool isAudible(TrackState t) {
      if (t.isMuted || t.volume <= 0) return false;
      if (hasSolo && !t.isSolo) return false;
      return true;
    }

    String? bestId;
    Duration bestDuration = Duration.zero;
    for (final entry in tracks.entries) {
      if (!isAudible(entry.value)) continue;
      final d = durations[entry.key] ?? Duration.zero;
      if (bestId == null || d > bestDuration) {
        bestId = entry.key;
        bestDuration = d;
      }
    }

    // Fallback when user manually muted all tracks.
    if (bestId == null) {
      for (final entry in tracks.entries) {
        final d = durations[entry.key] ?? Duration.zero;
        if (bestId == null || d > bestDuration) {
          bestId = entry.key;
          bestDuration = d;
        }
      }
    }

    return (masterTrackId: bestId, duration: bestDuration);
  }

  /// Load tracks from conversion results.
  /// [originalStems]: e.g. {"Vocals": "/path.wav", "Instrumental": "/path.wav"}
  /// [aiVocalsPath]: path to converted AI vocals WAV.
  Future<void> loadTracks({
    required Map<String, String> originalStems,
    required String aiVocalsPath,
    String? title,
  }) async {
    await _disposeAll();

    final tracks = <String, TrackState>{};

    // Find vocals and instrumental from separation stems
    String? vocalsPath;
    String? instrumentalPath;
    for (final entry in originalStems.entries) {
      final name = entry.key.toLowerCase();
      if (name.contains('vocal')) {
        vocalsPath = entry.value;
      } else {
        instrumentalPath = entry.value;
      }
    }

    if (vocalsPath != null) {
      tracks[TrackIds.originalVocals] = TrackState(
        trackId: TrackIds.originalVocals,
        filePath: vocalsPath,
        isMuted: true,
      );
    }

    if (instrumentalPath != null) {
      tracks[TrackIds.instrumental] = TrackState(
        trackId: TrackIds.instrumental,
        filePath: instrumentalPath,
      );
    }

    tracks[TrackIds.aiVocals] = TrackState(
      trackId: TrackIds.aiVocals,
      filePath: aiVocalsPath,
    );

    // Create players
    for (final entry in tracks.entries) {
      final player = AudioPlayer();
      _players[entry.key] = player;
      final path = entry.value.filePath;
      if (path != null) {
        final d = await player.setFilePath(path);
        if (d != null) {
          _durations[entry.key] = d;
        }
      }
    }

    final resolved = resolveActiveMaster(tracks, _durations);
    _bindMaster(resolved.masterTrackId);

    state = MixerState(
      tracks: tracks,
      duration: resolved.duration,
      abSource: PlaybackSource.ai,
      title: title,
    );

    _applyVolumes(tracks);
  }

  /// Load a single audio file for preview playback (e.g. Explore page).
  Future<void> loadSingleFile(String filePath, {String label = ''}) async {
    await _disposeAll();

    const trackId = 'preview';
    final player = AudioPlayer();
    _players[trackId] = player;
    final d = await player.setFilePath(filePath);
    if (d != null) {
      _durations[trackId] = d;
    }
    _bindMaster(trackId);

    state = MixerState(
      tracks: {
        trackId: TrackState(trackId: trackId, label: label, filePath: filePath),
      },
      duration: d ?? Duration.zero,
      title: label.isEmpty ? null : label,
    );

    await player.play();
  }

  void _bindMaster(String? nextMasterId) {
    if (_masterTrackId == nextMasterId &&
        _positionSub != null &&
        _stateSub != null) {
      return;
    }
    _positionSub?.cancel();
    _stateSub?.cancel();
    _positionSub = null;
    _stateSub = null;
    _masterTrackId = nextMasterId;

    if (nextMasterId == null) return;
    final master = _players[nextMasterId];
    if (master == null) return;

    _positionSub = master.positionStream.listen((pos) {
      if (mounted) {
        state = state.copyWith(position: pos);
      }
    });
    _stateSub = master.playerStateStream.listen((ps) {
      if (mounted) {
        state = state.copyWith(isPlaying: ps.playing);
        if (ps.processingState == ProcessingState.completed) {
          _seekAll(Duration.zero);
          _pauseAll();
        }
      }
    });
  }

  void _syncActiveMaster(Map<String, TrackState> updatedTracks, {PlaybackSource? abSource}) {
    final resolved = resolveActiveMaster(updatedTracks, _durations);
    _bindMaster(resolved.masterTrackId);
    final clampedPosition =
        (resolved.duration > Duration.zero && state.position > resolved.duration)
            ? resolved.duration
            : state.position;
    state = state.copyWith(
      tracks: updatedTracks,
      duration: resolved.duration,
      position: clampedPosition,
      abSource: abSource,
    );
    _applyVolumes(updatedTracks);
  }

  void setVolume(String trackId, double volume) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(volume: volume);
    _syncActiveMaster(updated);
  }

  void toggleMute(String trackId) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(isMuted: !track.isMuted);
    _syncActiveMaster(updated);
  }

  void toggleSolo(String trackId) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(isSolo: !track.isSolo);
    _syncActiveMaster(updated);
  }

  void setABSource(PlaybackSource source) {
    if (source == PlaybackSource.original &&
        !state.tracks.containsKey(TrackIds.originalVocals)) {
      return;
    }
    _applyABSource(source);
  }

  Future<void> play() async {
    _applyVolumes(state.tracks);
    final futures = _players.values.map((p) => p.play());
    await Future.wait(futures);
  }

  Future<void> pause() async {
    await _pauseAll();
  }

  Future<void> seek(Duration position) async {
    await _seekAll(position);
  }

  void _applyABSource(PlaybackSource source) {
    final updated = Map<String, TrackState>.from(state.tracks);

    // A/B toggle controls which vocals track is muted
    if (updated.containsKey(TrackIds.originalVocals)) {
      updated[TrackIds.originalVocals] = updated[TrackIds.originalVocals]!
          .copyWith(isMuted: source == PlaybackSource.ai);
    }
    if (updated.containsKey(TrackIds.aiVocals)) {
      updated[TrackIds.aiVocals] = updated[TrackIds.aiVocals]!
          .copyWith(isMuted: source == PlaybackSource.original);
    }

    _syncActiveMaster(updated, abSource: source);
  }

  double _effectiveVolume(TrackState track, Map<String, TrackState> tracks) {
    if (track.isMuted) return 0.0;

    // If any track is soloed, only soloed tracks play
    final hasSolo = tracks.values.any((t) => t.isSolo);
    if (hasSolo && !track.isSolo) return 0.0;

    return track.volume;
  }

  void _applyVolumes(Map<String, TrackState> tracks) {
    for (final entry in tracks.entries) {
      _players[entry.key]?.setVolume(_effectiveVolume(entry.value, tracks));
    }
  }

  Future<void> _pauseAll() async {
    final futures = _players.values.map((p) => p.pause());
    await Future.wait(futures);
  }

  Future<void> _seekAll(Duration position) async {
    final futures = _players.values.map((p) => p.seek(position));
    await Future.wait(futures);
  }

  Future<void> _disposeAll() async {
    _positionSub?.cancel();
    _stateSub?.cancel();
    _positionSub = null;
    _stateSub = null;
    for (final p in _players.values) {
      await p.dispose();
    }
    _players.clear();
    _durations.clear();
    _masterTrackId = null;
  }

  @override
  void dispose() {
    _disposeAll();
    super.dispose();
  }
}

final mixerProvider = StateNotifierProvider<MixerNotifier, MixerState>((ref) {
  return MixerNotifier();
});
