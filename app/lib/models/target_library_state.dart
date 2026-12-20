import '../services/target_db.dart';

class TargetLibraryState {
  final List<TargetItem> items;
  final bool isLoading;
  final bool isProcessing;
  final String? processingName;
  final String? progressMessage;
  final int pendingCount;
  final String? errorMessage;

  const TargetLibraryState({
    this.items = const [],
    this.isLoading = false,
    this.isProcessing = false,
    this.processingName,
    this.progressMessage,
    this.pendingCount = 0,
    this.errorMessage,
  });

  TargetLibraryState copyWith({
    List<TargetItem>? items,
    bool? isLoading,
    bool? isProcessing,
    String? processingName,
    String? progressMessage,
    int? pendingCount,
    String? errorMessage,
    bool clearProcessing = false,
    bool clearError = false,
  }) {
    return TargetLibraryState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isProcessing: isProcessing ?? this.isProcessing,
      processingName: clearProcessing
          ? null
          : (processingName ?? this.processingName),
      progressMessage: clearProcessing
          ? null
          : (progressMessage ?? this.progressMessage),
      pendingCount: clearProcessing ? 0 : (pendingCount ?? this.pendingCount),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
