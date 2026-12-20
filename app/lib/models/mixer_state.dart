enum PlaybackSource { original, ai }

enum PlayMode {
  repeatAll,
  repeatOne,
  shuffle,
  sequential;

  PlayMode get next => switch (this) {
    PlayMode.repeatAll => PlayMode.repeatOne,
    PlayMode.repeatOne => PlayMode.shuffle,
    PlayMode.shuffle => PlayMode.sequential,
    PlayMode.sequential => PlayMode.repeatAll,
  };
}

final RegExp _mediaExtPattern = RegExp(
  r'\.(mp3|wav|flac|m4a|aac|ogg|opus|wma|mp4|mov|mkv|webm)(?=$|\s|[\)）\]】→\-])',
  caseSensitive: false,
);

final RegExp _instrumentalSuffixPattern = RegExp(
  r'\s*[·•]\s*(含伴奏|With instrumental)\s*$',
  caseSensitive: false,
);

/// Strips trailing media file extensions (e.g. "呆头鸟-翻唱.mp3" → "呆头鸟-翻唱")
/// and auto-appended "· 含伴奏" suffixes while preserving version numbers or
/// user filename tags like "(含伴奏)".
String cleanAudioTitle(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return trimmed
      .replaceAll(_instrumentalSuffixPattern, '')
      .replaceAll(_mediaExtPattern, '')
      .trim();
}

const String _defaultPlaceholderCoverHex = '#607D8B';

const List<String> kQishuiJewelPalette = [
  '#00D4B6', // Emerald Cyan
  '#7C5CFF', // Electric Violet
  '#FF5E7E', // Rose Coral
  '#3B82F6', // Ocean Sapphire
  '#F59E0B', // Warm Amber
  '#EC4899', // Neon Magenta
  '#10B981', // Jade Mint
  '#8B5CF6', // Amethyst Glow
];

/// Resolves a vibrant jewel-tone hex color for a song/work.
/// Honors custom user colors and deterministically hashes generic defaults.
String resolveCoverHex({String? coverColor, required String seed}) {
  final normalized = coverColor?.trim().toUpperCase() ?? '';
  if (normalized.isNotEmpty &&
      normalized != _defaultPlaceholderCoverHex &&
      RegExp(r'^#[0-9A-F]{6}$').hasMatch(normalized)) {
    return normalized;
  }
  if (seed.isEmpty) return kQishuiJewelPalette.first;
  var hash = 2166136261;
  for (final code in seed.codeUnits) {
    hash ^= code;
    hash = (hash * 16777619) & 0x7fffffff;
  }
  return kQishuiJewelPalette[hash % kQishuiJewelPalette.length];
}

class PlayQueueItem {
  final String id;
  final String title;
  final String sourceName;
  final String targetName;
  final String vocalsPath;
  final String? instrumentalPath;
  final String? originalVocalsPath;
  final String? coverColor;
  final int durationSeconds;
  final bool withInstrumental;

  const PlayQueueItem({
    required this.id,
    required this.title,
    this.sourceName = '',
    this.targetName = '',
    required this.vocalsPath,
    this.instrumentalPath,
    this.originalVocalsPath,
    this.coverColor,
    this.durationSeconds = 0,
    this.withInstrumental = false,
  });

  bool get _isAutoConcatenatedTitle {
    final t = title.trim();
    if (t.isEmpty) return true;
    final s = sourceName.trim();
    final target = targetName.trim();
    if (s.isEmpty || target.isEmpty) return false;
    return t == '$s → $target' ||
        t == '$s - $target' ||
        cleanAudioTitle(t) == '${cleanAudioTitle(s)} → ${cleanAudioTitle(target)}';
  }

  /// Primary song title shown in player and queue (cleaned of file extensions).
  String get displayTitle {
    final target = cleanAudioTitle(targetName);
    if (_isAutoConcatenatedTitle && target.isNotEmpty) {
      return target;
    }
    final cleanedTitle = cleanAudioTitle(title);
    if (cleanedTitle.isNotEmpty) return cleanedTitle;
    if (target.isNotEmpty) return target;
    return cleanAudioTitle(sourceName);
  }

  /// Voice timbre / artist name (cleaned of file extensions).
  String get displayArtist => cleanAudioTitle(sourceName);

  String get effectiveCoverHex => resolveCoverHex(
    coverColor: coverColor,
    seed: sourceName.trim().isNotEmpty
        ? '${cleanAudioTitle(sourceName)}|${cleanAudioTitle(targetName)}'
        : '$displayTitle|$id',
  );
}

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
  static const List<double> speedPresets = [0.75, 0.85, 1.0, 1.15, 1.25, 1.5];

  final Map<String, TrackState> tracks;
  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final PlaybackSource abSource;
  final String? title;
  final String? subtitle;
  final String? coverColor;
  final List<PlayQueueItem> queue;
  final int currentIndex;
  final PlayMode playMode;
  final double masterVolume;
  final bool isMasterMuted;
  final double playbackSpeed;

  const MixerState({
    this.tracks = const {},
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isPlaying = false,
    this.abSource = PlaybackSource.ai,
    this.title,
    this.subtitle,
    this.coverColor,
    this.queue = const [],
    this.currentIndex = -1,
    this.playMode = PlayMode.repeatAll,
    this.masterVolume = 1.0,
    this.isMasterMuted = false,
    this.playbackSpeed = 1.0,
  });

  bool get hasContent => tracks.isNotEmpty;

  PlayQueueItem? get currentQueueItem =>
      (currentIndex >= 0 && currentIndex < queue.length)
      ? queue[currentIndex]
      : null;

  double get effectiveMasterVolume => isMasterMuted ? 0.0 : masterVolume;

  String get cleanTitle {
    final qTitle = currentQueueItem?.displayTitle ?? '';
    if (qTitle.isNotEmpty) return qTitle;
    return cleanAudioTitle(title ?? '');
  }

  String get cleanArtist {
    final qArtist = currentQueueItem?.displayArtist ?? '';
    if (qArtist.isNotEmpty) return qArtist;
    return cleanAudioTitle(subtitle ?? '');
  }

  String get effectiveCoverHex {
    final qItem = currentQueueItem;
    if (qItem != null) return qItem.effectiveCoverHex;
    return resolveCoverHex(coverColor: coverColor, seed: cleanTitle);
  }

  /// Primary audio file path for waveform visualization.
  String? get primaryAudioPath {
    final activeId = abSource == PlaybackSource.original &&
            tracks.containsKey('original_vocals')
        ? 'original_vocals'
        : 'ai_vocals';
    return tracks[activeId]?.filePath ??
        (tracks.isNotEmpty ? tracks.values.first.filePath : null);
  }

  /// Optional secondary stem (e.g. instrumental) for combined waveform envelope.
  String? get secondaryAudioPath {
    final inst = tracks['instrumental'];
    if (inst != null && !inst.isMuted) return inst.filePath;
    return null;
  }

  MixerState copyWith({
    Map<String, TrackState>? tracks,
    Duration? position,
    Duration? duration,
    bool? isPlaying,
    PlaybackSource? abSource,
    String? title,
    bool clearTitle = false,
    String? subtitle,
    bool clearSubtitle = false,
    String? coverColor,
    bool clearCoverColor = false,
    List<PlayQueueItem>? queue,
    int? currentIndex,
    PlayMode? playMode,
    double? masterVolume,
    bool? isMasterMuted,
    double? playbackSpeed,
  }) {
    return MixerState(
      tracks: tracks ?? this.tracks,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isPlaying: isPlaying ?? this.isPlaying,
      abSource: abSource ?? this.abSource,
      title: clearTitle ? null : (title ?? this.title),
      subtitle: clearSubtitle ? null : (subtitle ?? this.subtitle),
      coverColor: clearCoverColor ? null : (coverColor ?? this.coverColor),
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      playMode: playMode ?? this.playMode,
      masterVolume: masterVolume ?? this.masterVolume,
      isMasterMuted: isMasterMuted ?? this.isMasterMuted,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
    );
  }
}
