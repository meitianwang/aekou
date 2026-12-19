enum EnhanceTaskStatus { pending, running, done, failed }

enum EnhanceTaskKind {
  voiceEnhance,
  targetSeparate,
  voiceConvert,
  mediaExtract,
  engineInstall,
}

class EnhanceTask {
  final String id;
  final String name;
  final EnhanceTaskKind kind;
  final String? audioPath;
  final List<String> tags;
  final EnhanceTaskStatus status;
  final String? progressMessage;
  final String? errorMessage;
  final bool fallbackSaved;
  final bool autoOpenPanel;

  const EnhanceTask({
    required this.id,
    required this.name,
    this.kind = EnhanceTaskKind.voiceEnhance,
    this.audioPath,
    this.tags = const [],
    this.status = EnhanceTaskStatus.pending,
    this.progressMessage,
    this.errorMessage,
    this.fallbackSaved = false,
    this.autoOpenPanel = false,
  });

  EnhanceTask copyWith({
    EnhanceTaskStatus? status,
    String? progressMessage,
    bool clearProgress = false,
    String? errorMessage,
    bool clearError = false,
    bool? fallbackSaved,
  }) {
    return EnhanceTask(
      id: id,
      name: name,
      kind: kind,
      audioPath: audioPath,
      tags: tags,
      status: status ?? this.status,
      progressMessage: clearProgress
          ? null
          : (progressMessage ?? this.progressMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      fallbackSaved: fallbackSaved ?? this.fallbackSaved,
      autoOpenPanel: autoOpenPanel,
    );
  }
}

class EnhanceTaskQueueState {
  final List<EnhanceTask> tasks;

  const EnhanceTaskQueueState({this.tasks = const []});

  int get activeCount => tasks
      .where((t) =>
          t.status == EnhanceTaskStatus.pending ||
          t.status == EnhanceTaskStatus.running)
      .length;

  EnhanceTaskQueueState copyWith({List<EnhanceTask>? tasks}) =>
      EnhanceTaskQueueState(tasks: tasks ?? this.tasks);
}
