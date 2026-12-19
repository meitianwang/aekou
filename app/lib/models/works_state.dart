import 'mixer_state.dart';

class WorkItem {
  final String id;
  final String title;
  final String sourceName;
  final String targetName;
  final int durationSeconds;
  final String coverColor;
  final DateTime createdAt;
  final bool withInstrumental;
  final String? audioUrl;
  final String? vocalsUrl;
  final String? instrumentalUrl;

  const WorkItem({
    required this.id,
    required this.title,
    required this.sourceName,
    required this.targetName,
    required this.durationSeconds,
    required this.coverColor,
    required this.createdAt,
    this.withInstrumental = false,
    this.audioUrl,
    this.vocalsUrl,
    this.instrumentalUrl,
  });

  factory WorkItem.fromJson(Map<String, dynamic> json) => WorkItem(
    id: json['id'] as String,
    title: json['title'] as String,
    sourceName: json['source_name'] as String? ?? '',
    targetName: json['target_name'] as String? ?? '',
    durationSeconds: json['duration_seconds'] as int? ?? 0,
    coverColor: json['cover_color'] as String? ?? '#607D8B',
    createdAt: DateTime.parse(json['created_at'] as String),
    withInstrumental: _parseWithInstrumental(json),
    audioUrl: (json['audio_url'] ?? json['vocals_url']) as String?,
    vocalsUrl: json['vocals_url'] as String?,
    instrumentalUrl: json['instrumental_url'] as String?,
  );

  String? get playableVocalsPath => vocalsUrl ?? audioUrl;

  String get displayTitle {
    final q = toQueueItem();
    if (q != null) return q.displayTitle;
    final target = cleanAudioTitle(targetName);
    if (target.isNotEmpty &&
        (title.trim() == '$sourceName → $targetName' || title.trim().isEmpty)) {
      return target;
    }
    return cleanAudioTitle(title);
  }

  String get displayArtist => cleanAudioTitle(sourceName);

  String get effectiveCoverHex => resolveCoverHex(
    coverColor: coverColor,
    seed: sourceName.trim().isNotEmpty
        ? '${cleanAudioTitle(sourceName)}|${cleanAudioTitle(targetName)}'
        : '${cleanAudioTitle(title)}|$id',
  );

  PlayQueueItem? toQueueItem() {
    final path = playableVocalsPath;
    if (path == null || path.isEmpty) return null;
    return PlayQueueItem(
      id: id,
      title: title,
      sourceName: sourceName,
      targetName: targetName,
      vocalsPath: path,
      // When withInstrumental is true and vocalsPath is already a pre-mixed file
      // (published with instrumentalFilePath == null), instrumentalUrl is null;
      // when published as separate stems, instrumentalUrl is loaded alongside vocals!
      instrumentalPath: instrumentalUrl,
      coverColor: coverColor,
      durationSeconds: durationSeconds,
      withInstrumental: withInstrumental,
    );
  }

  static bool _parseWithInstrumental(Map<String, dynamic> json) {
    final explicit = json['with_instrumental'];
    if (explicit is bool) return explicit;
    final target = json['target_name'] as String? ?? '';
    final title = json['title'] as String? ?? '';
    return target.contains('含伴奏') ||
        target.contains('With instrumental') ||
        title.contains('含伴奏') ||
        title.contains('With instrumental');
  }
}

class WorksState {
  final List<WorkItem> works;
  final bool isLoading;
  final String? error;

  const WorksState({this.works = const [], this.isLoading = false, this.error});

  WorksState copyWith({
    List<WorkItem>? works,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return WorksState(
      works: works ?? this.works,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
