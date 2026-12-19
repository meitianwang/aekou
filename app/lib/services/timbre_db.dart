import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class TimbreItem {
  final String id;
  final String name;
  final String fileName;
  final int durationMs;
  final int addedAt;
  final List<String> tags;
  final bool isPureVocal;

  TimbreItem({
    required this.id,
    required this.name,
    required this.fileName,
    this.durationMs = 0,
    required this.addedAt,
    this.tags = const [],
    this.isPureVocal = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'fileName': fileName,
    'durationMs': durationMs,
    'addedAt': addedAt,
    'tags': tags,
    'isPureVocal': isPureVocal,
  };

  factory TimbreItem.fromJson(Map<String, dynamic> json) => TimbreItem(
    id: json['id'] as String,
    name: json['name'] as String,
    fileName: json['fileName'] as String,
    durationMs: json['durationMs'] as int? ?? 0,
    addedAt: json['addedAt'] as int? ?? 0,
    tags:
        (json['tags'] as List<dynamic>?)?.map((e) => e as String).toList() ??
        [],
    isPureVocal: json['isPureVocal'] as bool? ?? false,
  );
}

class TimbreDB {
  static TimbreDB? _instance;
  static TimbreDB get instance => _instance ??= TimbreDB._();
  TimbreDB._();
  TimbreDB.forTesting(Directory directory) : _dir = directory;

  Directory? _dir;

  // Serializes read-modify-write operations on timbres.json to avoid lost updates.
  Future<void> _writeQueue = Future.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _writeQueue.then((_) => action());
    _writeQueue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Directory> _getDir() async {
    if (_dir != null) return _dir!;
    final docs = await getApplicationDocumentsDirectory();
    _dir = Directory(p.join(docs.path, 'aekou_timbres'));
    await _dir!.create(recursive: true);
    return _dir!;
  }

  File _metaFile(Directory dir) => File(p.join(dir.path, 'timbres.json'));

  Future<List<TimbreItem>> loadAll() async {
    final dir = await _getDir();
    final file = _metaFile(dir);
    if (!await file.exists()) return [];
    try {
      final json = jsonDecode(await file.readAsString());
      return (json as List)
          .map((e) => TimbreItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<TimbreItem> items) async {
    final dir = await _getDir();
    final file = _metaFile(dir);
    await file.writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  /// Copy audio from [sourceAudioPath] into timbres directory and add metadata.
  Future<TimbreItem> addTimbre(
    String name,
    String sourceAudioPath, {
    List<String> tags = const [],
    bool isPureVocal = false,
  }) {
    return _serialized(() async {
      final dir = await _getDir();
      final id = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
      final ext = p.extension(sourceAudioPath).isNotEmpty
          ? p.extension(sourceAudioPath)
          : '.wav';
      final fileName = '$id$ext';
      final destPath = p.join(dir.path, fileName);

      await File(sourceAudioPath).copy(destPath);

      final item = TimbreItem(
        id: id,
        name: name,
        fileName: fileName,
        addedAt: DateTime.now().millisecondsSinceEpoch,
        tags: tags,
        isPureVocal: isPureVocal,
      );

      final items = await loadAll();
      items.insert(0, item);
      await _save(items);

      return item;
    });
  }

  Future<void> removeTimbre(String id) {
    return _serialized(() async {
      final dir = await _getDir();
      final items = await loadAll();
      final item = items.firstWhere(
        (e) => e.id == id,
        orElse: () => throw Exception('Not found'),
      );
      final audioFile = File(p.join(dir.path, item.fileName));
      if (await audioFile.exists()) await audioFile.delete();
      items.removeWhere((e) => e.id == id);
      await _save(items);
    });
  }

  Future<void> renameTimbre(String id, String newName) {
    return _serialized(() async {
      final items = await loadAll();
      final index = items.indexWhere((e) => e.id == id);
      if (index < 0) return;
      items[index] = TimbreItem(
        id: items[index].id,
        name: newName,
        fileName: items[index].fileName,
        durationMs: items[index].durationMs,
        addedAt: items[index].addedAt,
        tags: items[index].tags,
        isPureVocal: items[index].isPureVocal,
      );
      await _save(items);
    });
  }

  /// Get the full file path for a timbre item.
  Future<String> getFilePath(TimbreItem item) async {
    final dir = await _getDir();
    return p.join(dir.path, item.fileName);
  }
}
