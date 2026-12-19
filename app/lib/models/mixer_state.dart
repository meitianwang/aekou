enum PlaybackSource { original, ai }

class TrackState {
  final String trackId;

  /// 动态标题（如预听曲目名）。固定混音轨道为 null，渲染时按 trackId 本地化。
  final String? label;
  final String? filePath;
  final double volume;
  final bool isMuted;
  final bool isSolo;

  const TrackState({
    required this.trackId,
    this.label,
    this.filePath,
    this.volume = 1.0,
    this.isMuted = false,
    this.isSolo = false,
  });

  TrackState copyWith({
    String? filePath,
    double? volume,
    bool? isMuted,
    bool? isSolo,
  }) {
    return TrackState(
      trackId: trackId,
      label: label,
      filePath: filePath ?? this.filePath,
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      isSolo: isSolo ?? this.isSolo,
    );
  }
}

class MixerState {
  final Map<String, TrackState> tracks;
  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final PlaybackSource abSource;
  final String? title;

  const MixerState({
    this.tracks = const {},
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isPlaying = false,
    this.abSource = PlaybackSource.ai,
    this.title,
  });

  bool get hasContent => tracks.isNotEmpty;

  MixerState copyWith({
    Map<String, TrackState>? tracks,
    Duration? position,
    Duration? duration,
    bool? isPlaying,
    PlaybackSource? abSource,
    String? title,
  }) {
    return MixerState(
      tracks: tracks ?? this.tracks,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isPlaying: isPlaying ?? this.isPlaying,
      abSource: abSource ?? this.abSource,
      title: title ?? this.title,
    );
  }
}
