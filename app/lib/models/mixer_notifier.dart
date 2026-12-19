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
  StreamSubscription? _positionSub;
  StreamSubscription? _stateSub;
  String? _masterTrackId;

  MixerNotifier() : super(const MixerState());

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
    Duration longestDuration = Duration.zero;
    for (final entry in tracks.entries) {
      final player = AudioPlayer();
      _players[entry.key] = player;
      final path = entry.value.filePath;
      if (path != null) {
        final d = await player.setFilePath(path);
        if (d != null && d > longestDuration) {
          longestDuration = d;
          _masterTrackId = entry.key;
        }
      }
    }

    // Listen to master player for position
    if (_masterTrackId != null) {
      final master = _players[_masterTrackId]!;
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

    state = MixerState(
      tracks: tracks,
      duration: longestDuration,
      abSource: PlaybackSource.ai,
      title: title,
    );

    // Apply default A/B: mute original vocals, show AI vocals
    _applyABSource(PlaybackSource.ai);
  }

  /// Load a single audio file for preview playback (e.g. Explore page).
  Future<void> loadSingleFile(String filePath, {String label = ''}) async {
    await _disposeAll();

    const trackId = 'preview';
    final player = AudioPlayer();
    _players[trackId] = player;
    final d = await player.setFilePath(filePath);
    _masterTrackId = trackId;

    _positionSub = player.positionStream.listen((pos) {
      if (mounted) state = state.copyWith(position: pos);
    });
    _stateSub = player.playerStateStream.listen((ps) {
      if (mounted) {
        state = state.copyWith(isPlaying: ps.playing);
        if (ps.processingState == ProcessingState.completed) {
          _seekAll(Duration.zero);
          _pauseAll();
        }
      }
    });

    state = MixerState(
      tracks: {
        trackId: TrackState(trackId: trackId, label: label, filePath: filePath),
      },
      duration: d ?? Duration.zero,
      title: label.isEmpty ? null : label,
    );

    await player.play();
  }

  void setVolume(String trackId, double volume) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(volume: volume);
    state = state.copyWith(tracks: updated);

    _players[trackId]?.setVolume(_effectiveVolume(updated[trackId]!));
  }

  void toggleMute(String trackId) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(isMuted: !track.isMuted);
    state = state.copyWith(tracks: updated);

    _applyVolumes(updated);
  }

  void toggleSolo(String trackId) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(isSolo: !track.isSolo);
    state = state.copyWith(tracks: updated);

    _applyVolumes(updated);
  }

  void setABSource(PlaybackSource source) {
    state = state.copyWith(abSource: source);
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

    state = state.copyWith(tracks: updated);
    _applyVolumes(updated);
  }

  double _effectiveVolume(TrackState track) {
    if (track.isMuted) return 0.0;

    // If any track is soloed, only soloed tracks play
    final hasSolo = state.tracks.values.any((t) => t.isSolo);
    if (hasSolo && !track.isSolo) return 0.0;

    return track.volume;
  }

  void _applyVolumes(Map<String, TrackState> tracks) {
    for (final entry in tracks.entries) {
      _players[entry.key]?.setVolume(_effectiveVolume(entry.value));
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
    for (final p in _players.values) {
      await p.dispose();
    }
    _players.clear();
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
