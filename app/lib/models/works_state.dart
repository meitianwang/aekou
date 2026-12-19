class WorkItem {
  final String id;
  final String title;
  final String sourceName;
  final String targetName;
  final int durationSeconds;
  final String coverColor;
  final DateTime createdAt;
  final bool withInstrumental;

  const WorkItem({
    required this.id,
    required this.title,
    required this.sourceName,
    required this.targetName,
    required this.durationSeconds,
    required this.coverColor,
    required this.createdAt,
    this.withInstrumental = false,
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
  );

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
