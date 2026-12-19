import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/providers.dart';
import '../services/timbre_db.dart';
import 'timbre_library_state.dart';

/// 类型化异常：文案由 UI 层按 locale 渲染（见 library_screen）。
class AudioFileMissingException implements Exception {
  final String path;
  AudioFileMissingException(this.path);

  @override
  String toString() => 'Audio file not found: $path';
}

class TimbreLibraryNotifier extends StateNotifier<TimbreLibraryState> {
  final TimbreDB _db;

  TimbreLibraryNotifier(this._db) : super(const TimbreLibraryState()) {
    load();
  }

  Future<void> load() async {
    state = state.copyWith(isLoading: true);
    final items = await _db.loadAll();
    state = state.copyWith(items: items, isLoading: false);
  }

  /// Adds a voice from file (non-enhance path only).
  Future<void> addFromFile(
    String audioPath,
    String name, {
    List<String> tags = const [],
    bool isPureVocal = false,
  }) async {
    debugPrint('[TimbreLibrary] addFromFile: path=$audioPath, name=$name, isPureVocal=$isPureVocal');
    state = state.copyWith(isLoading: true);
    try {
      final sourceFile = File(audioPath);
      if (!await sourceFile.exists()) {
        throw AudioFileMissingException(audioPath);
      }
      await _db.addTimbre(name, audioPath, tags: tags, isPureVocal: isPureVocal);
    } catch (e, st) {
      debugPrint('[TimbreLibrary] Error: $e\n$st');
      rethrow;
    } finally {
      await load();
    }
  }

  Future<void> remove(String id) async {
    await _db.removeTimbre(id);
    await load();
  }

  Future<void> rename(String id, String newName) async {
    await _db.renameTimbre(id, newName);
    await load();
  }
}

final timbreLibraryProvider =
    StateNotifierProvider<TimbreLibraryNotifier, TimbreLibraryState>((ref) {
  return TimbreLibraryNotifier(ref.read(timbreDbProvider));
});
