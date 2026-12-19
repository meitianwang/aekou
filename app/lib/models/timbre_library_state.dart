import '../services/timbre_db.dart';

class TimbreLibraryState {
  final List<TimbreItem> items;
  final bool isLoading;

  const TimbreLibraryState({
    this.items = const [],
    this.isLoading = false,
  });

  TimbreLibraryState copyWith({
    List<TimbreItem>? items,
    bool? isLoading,
  }) {
    return TimbreLibraryState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}
