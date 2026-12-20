import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class TargetItem {
  final String id;
  final String name;
  final String vocalsFile;
  final String? instrumentalFile;
  final String? originalFile;
  final int addedAt;

  const TargetItem({
    required this.id,
    required this.name,
    required this.vocalsFile,
    this.instrumentalFile,
    this.originalFile,
    required this.addedAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'vocalsFile': vocalsFile,
    if (instrumentalFile != null) 'instrumentalFile': instrumentalFile,
    if (originalFile != null) 'originalFile': originalFile,
    'addedAt': addedAt,
  };

  factory TargetItem.fromJson(Map<String, dynamic> json) => TargetItem(
    id: json['id'] as String,
    name: json['name'] as String,
    vocalsFile: json['vocalsFile'] as String,
    instrumentalFile: json['instrumentalFile'] as String?,
    originalFile: json['originalFile'] as String?,
    addedAt: json['addedAt'] as int? ?? 0,
  );
}

/// 目标曲库：保存已预处理的人声与伴奏模板，所有文件只在本机。
class TargetDB {
  static TargetDB? _instance;
  static TargetDB get instance => _instance ??= TargetDB._();
  TargetDB._();
  TargetDB.forTesting(Directory directory) : _dir = directory;

  Directory? _dir;
  Future<void> _writeQueue = Future.value();
  int _seq = 0;

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _writeQueue.then((_) => action());
    _writeQueue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Directory> _getDir() async {
    final existing = _dir;
    if (existing != null) {
      await existing.create(recursive: true);
      return existing;
    }
    final docs = await getApplicationDocumentsDirectory();
    _dir = Directory(p.join(docs.path, 'aekou_targets'));
    await _dir!.create(recursive: true);
    return _dir!;
  }

  File _metaFile(Directory dir) => File(p.join(dir.path, 'targets.json'));

  Future<List<TargetItem>> loadAll() async {
    final dir = await _getDir();
    final file = _metaFile(dir);
    if (!await file.exists()) return [];
    try {
      final json = jsonDecode(await file.readAsString());
      return (json as List)
          .map((e) => TargetItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<TargetItem> items) async {
    final dir = await _getDir();
    await _metaFile(
      dir,
    ).writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  Future<TargetItem> addTarget({
    required String name,
    required String vocalsPath,
    String? instrumentalPath,
    String? originalPath,
  }) {
    return _serialized(() async {
      final dir = await _getDir();
      final items = await loadAll();
      final existingIds = items.map((e) => e.id).toSet();
      var id = '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${_seq++}';
      while (existingIds.contains(id)) {
        id = '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${_seq++}';
      }
      final vocalsFile = '${id}_vocals${_extension(vocalsPath)}';
      final instrumentalFile = instrumentalPath == null
          ? null
          : '${id}_instrumental${_extension(instrumentalPath)}';
      final originalFile = originalPath == null
          ? null
          : '${id}_original${_extension(originalPath)}';
      final copied = <File>[];
      try {
        final vocals = File(p.join(dir.path, vocalsFile));
        await File(vocalsPath).copy(vocals.path);
        copied.add(vocals);
        File? instrumental;
        if (instrumentalFile != null) {
          instrumental = File(p.join(dir.path, instrumentalFile));
          await File(instrumentalPath!).copy(instrumental.path);
          copied.add(instrumental);
        }
        if (originalFile != null) {
          final original = File(p.join(dir.path, originalFile));
          await File(originalPath!).copy(original.path);
          copied.add(original);
        }

        final item = TargetItem(
          id: id,
          name: name,
          vocalsFile: vocalsFile,
          instrumentalFile: instrumentalFile,
          originalFile: originalFile,
          addedAt: DateTime.now().millisecondsSinceEpoch,
        );
        final items = await loadAll();
        items.insert(0, item);
        await _save(items);
        return item;
      } catch (_) {
        for (final file in copied) {
          if (await file.exists()) await file.delete();
        }
        rethrow;
      }
    });
  }

  Future<void> renameTarget(String id, String name) {
    return _serialized(() async {
      final items = await loadAll();
      final index = items.indexWhere((item) => item.id == id);
      if (index < 0) return;
      final item = items[index];
      items[index] = TargetItem(
        id: item.id,
        name: name,
        vocalsFile: item.vocalsFile,
        instrumentalFile: item.instrumentalFile,
        originalFile: item.originalFile,
        addedAt: item.addedAt,
      );
      await _save(items);
    });
  }

  Future<void> removeTarget(String id) {
    return _serialized(() async {
      final dir = await _getDir();
      final items = await loadAll();
      final index = items.indexWhere((item) => item.id == id);
      if (index < 0) return;
      final item = items.removeAt(index);
      for (final name in [
        item.vocalsFile,
        if (item.instrumentalFile != null) item.instrumentalFile!,
        if (item.originalFile != null) item.originalFile!,
      ]) {
        final file = File(p.join(dir.path, name));
        if (await file.exists()) await file.delete();
      }
      await _save(items);
    });
  }

  Future<String> getVocalsPath(TargetItem item) async {
    return p.join((await _getDir()).path, item.vocalsFile);
  }

  Future<String?> getInstrumentalPath(TargetItem item) async {
    final file = item.instrumentalFile;
    return file == null ? null : p.join((await _getDir()).path, file);
  }

  String _extension(String path) {
    final ext = p.extension(path);
    return ext.isEmpty ? '.wav' : ext;
  }
}
