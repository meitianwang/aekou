import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class HistoryItem {
  final String id;
  final int timestamp;
  final String sourceName;
  final String targetName;
  final int diffusionSteps;
  final int pitchShift;
  final double lengthAdjust;
  final double inferenceCfgRate;
  final String? instrumentalPath;
  final String? publishedWorkId;

  HistoryItem({
    required this.id,
    required this.timestamp,
    required this.sourceName,
    required this.targetName,
    required this.diffusionSteps,
    required this.pitchShift,
    required this.lengthAdjust,
    required this.inferenceCfgRate,
    this.instrumentalPath,
    this.publishedWorkId,
  });

  HistoryItem copyWith({
    String? instrumentalPath,
    String? publishedWorkId,
  }) {
    return HistoryItem(
      id: id,
      timestamp: timestamp,
      sourceName: sourceName,
      targetName: targetName,
      diffusionSteps: diffusionSteps,
      pitchShift: pitchShift,
      lengthAdjust: lengthAdjust,
      inferenceCfgRate: inferenceCfgRate,
      instrumentalPath: instrumentalPath ?? this.instrumentalPath,
      publishedWorkId: publishedWorkId ?? this.publishedWorkId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp,
        'sourceName': sourceName,
        'targetName': targetName,
        'diffusionSteps': diffusionSteps,
        'pitchShift': pitchShift,
        'lengthAdjust': lengthAdjust,
        'inferenceCfgRate': inferenceCfgRate,
        if (instrumentalPath != null) 'instrumentalPath': instrumentalPath,
        if (publishedWorkId != null) 'publishedWorkId': publishedWorkId,
      };

  factory HistoryItem.fromJson(Map<String, dynamic> json) => HistoryItem(
        id: json['id'] as String,
        timestamp: json['timestamp'] as int,
        sourceName: json['sourceName'] as String,
        targetName: json['targetName'] as String,
        diffusionSteps: json['diffusionSteps'] as int? ?? 40,
        pitchShift: json['pitchShift'] as int? ?? 0,
        lengthAdjust: (json['lengthAdjust'] as num?)?.toDouble() ?? 1.0,
        inferenceCfgRate: (json['inferenceCfgRate'] as num?)?.toDouble() ?? 0.7,
        instrumentalPath: json['instrumentalPath'] as String?,
        publishedWorkId: json['publishedWorkId'] as String?,
      );
}

class HistoryDB {
  static HistoryDB? _instance;
  static HistoryDB get instance => _instance ??= HistoryDB._();
  HistoryDB._();
  HistoryDB.forTesting(Directory dir) : _dir = dir;

  Directory? _dir;

  // Serializes read-modify-write operations on history.json to avoid lost updates.
  Future<void> _writeQueue = Future.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _writeQueue.then((_) => action());
    _writeQueue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Directory> _getDir() async {
    if (_dir != null) {
      await _dir!.create(recursive: true);
      return _dir!;
    }
    final docs = await getApplicationDocumentsDirectory();
    _dir = Directory(p.join(docs.path, 'aekou_history'));
    await _dir!.create(recursive: true);
    return _dir!;
  }

  File _metaFile(Directory dir) => File(p.join(dir.path, 'history.json'));
  File _wavFile(Directory dir, String id) => File(p.join(dir.path, '$id.wav'));
  File _instrumentalFile(Directory dir, String id) =>
      File(p.join(dir.path, '${id}_instrumental.wav'));

  Future<List<HistoryItem>> loadHistory() async {
    final dir = await _getDir();
    final file = _metaFile(dir);
    if (!await file.exists()) return [];
    try {
      final json = jsonDecode(await file.readAsString());
      return (json as List).map((e) => HistoryItem.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      debugPrint('[HistoryDB] Failed to load history: $e');
      return [];
    }
  }

  Future<void> _saveHistory(List<HistoryItem> items) async {
    final dir = await _getDir();
    final file = _metaFile(dir);
    await file.writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  Future<void> addItem(HistoryItem item, List<int> wavBytes) {
    return _serialized(() async {
      final dir = await _getDir();
      // Save WAV
      await _wavFile(dir, item.id).writeAsBytes(wavBytes);
      // Prepend to metadata
      final items = await loadHistory();
      items.insert(0, item);
      await _saveHistory(items);
    });
  }

  /// 从已落盘的 WAV 文件入库（协议 v3 路径交付链路），避免读回内存。
  Future<void> addItemFromFile(HistoryItem item, String wavPath) {
    return _serialized(() async {
      final dir = await _getDir();
      await File(wavPath).copy(_wavFile(dir, item.id).path);
      final items = await loadHistory();
      items.insert(0, item);
      await _saveHistory(items);
    });
  }

  Future<String?> getWavPath(String id) async {
    final dir = await _getDir();
    final file = _wavFile(dir, id);
    if (await file.exists()) return file.path;
    return null;
  }

  Future<void> deleteItem(String id) {
    return _serialized(() async {
      final dir = await _getDir();
      final wav = _wavFile(dir, id);
      if (await wav.exists()) await wav.delete();
      final inst = _instrumentalFile(dir, id);
      if (await inst.exists()) await inst.delete();
      final items = await loadHistory();
      items.removeWhere((e) => e.id == id);
      await _saveHistory(items);
    });
  }

  /// Copy an instrumental file into the history directory, returning the new path.
  Future<String?> saveInstrumental(String histId, String sourcePath) async {
    final dir = await _getDir();
    final dest = _instrumentalFile(dir, histId);
    try {
      await File(sourcePath).copy(dest.path);
      return dest.path;
    } catch (e) {
      debugPrint('[HistoryDB] Failed to save instrumental: $e');
      return null;
    }
  }

  /// Get the instrumental file path for a history item.
  Future<String?> getInstrumentalPath(String id) async {
    final dir = await _getDir();
    final file = _instrumentalFile(dir, id);
    if (await file.exists()) return file.path;
    return null;
  }

  /// Update a history item in-place (e.g. to set publishedWorkId).
  Future<void> updateItem(HistoryItem updated) {
    return _serialized(() async {
      final items = await loadHistory();
      final idx = items.indexWhere((e) => e.id == updated.id);
      if (idx < 0) return;
      items[idx] = updated;
      await _saveHistory(items);
    });
  }

  Future<void> clearAll() {
    return _serialized(() async {
      final dir = await _getDir();
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        await dir.create(recursive: true);
      }
    });
  }
}
