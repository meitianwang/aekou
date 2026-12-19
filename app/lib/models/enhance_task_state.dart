enum EnhanceTaskStatus { pending, running, done, failed }

class EnhanceTask {
  final String id;
  final String name;
  final String audioPath;
  final List<String> tags;
  final EnhanceTaskStatus status;
  final String? errorMessage;

  const EnhanceTask({
    required this.id,
    required this.name,
    required this.audioPath,
    this.tags = const [],
    this.status = EnhanceTaskStatus.pending,
    this.errorMessage,
  });

  EnhanceTask copyWith({
    EnhanceTaskStatus? status,
    String? errorMessage,
    bool clearError = false,
  }) {
    return EnhanceTask(
      id: id,
      name: name,
      audioPath: audioPath,
      tags: tags,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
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
