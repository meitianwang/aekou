import 'dart:convert';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 本地作品仓库。所有作品都只保存在本机。
class PortalApi {
  Directory? _worksDir;
  final Future<int> Function(String path)? _durationReader;

  PortalApi({
    Directory? directory,
    Future<int> Function(String path)? durationReader,
  }) : _worksDir = directory,
       _durationReader = durationReader;

  Future<Directory> _getWorksDir() async {
    final existing = _worksDir;
    if (existing != null) {
      await existing.create(recursive: true);
      return existing;
    }
    final docs = await getApplicationDocumentsDirectory();
    _worksDir = Directory(p.join(docs.path, 'aekou_works'));
    await _worksDir!.create(recursive: true);
    return _worksDir!;
  }

  Future<File> _metadataFile() async =>
      File(p.join((await _getWorksDir()).path, 'works.json'));

  Future<List<Map<String, dynamic>>> _readWorks() async {
    final file = await _metadataFile();
    if (!await file.exists()) return [];
    try {
      return (jsonDecode(await file.readAsString()) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeWorks(List<Map<String, dynamic>> works) async {
    works.sort(
      (a, b) =>
          (b['created_at'] as String).compareTo(a['created_at'] as String),
    );
    await (await _metadataFile()).writeAsString(jsonEncode(works));
  }

  /// 从本机路径读取音频。远程 URL 会被明确拒绝。
  Future<List<int>> downloadAudio(String path) async {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      throw ArgumentError('Remote audio is not supported in offline mode');
    }
    final localPath = path.startsWith('file://')
        ? Uri.parse(path).toFilePath()
        : path;
    return File(localPath).readAsBytes();
  }

  Future<Map<String, dynamic>> publishWork({
    required String title,
    String sourceName = '',
    String targetName = '',
    String coverColor = '#607D8B',
    String? vocalsFilePath,
    String? instrumentalFilePath,
    bool withInstrumental = false,
  }) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final dir = await _getWorksDir();
    var durationSeconds = 0;
    String? vocalsPath;
    String? instrumentalPath;

    if (vocalsFilePath != null) {
      vocalsPath = p.join(dir.path, '${id}_vocals.wav');
      await File(vocalsFilePath).copy(vocalsPath);
      durationSeconds = await _durationOf(vocalsPath);
    }
    if (instrumentalFilePath != null) {
      instrumentalPath = p.join(dir.path, '${id}_instrumental.wav');
      await File(instrumentalFilePath).copy(instrumentalPath);
    }

    final work = <String, dynamic>{
      'id': id,
      'title': title,
      'source_name': sourceName,
      'target_name': targetName,
      'cover_color': coverColor,
      'duration_seconds': durationSeconds,
      'created_at': DateTime.now().toIso8601String(),
      'audio_url': ?vocalsPath,
      'vocals_url': ?vocalsPath,
      'instrumental_url': ?instrumentalPath,
      'with_instrumental': withInstrumental,
    };
    final works = await _readWorks();
    works.add(work);
    await _writeWorks(works);
    return {'work': work};
  }

  Future<int> _durationOf(String path) async {
    final reader = _durationReader;
    if (reader != null) return reader(path);
    final player = AudioPlayer();
    try {
      return (await player.setFilePath(path))?.inSeconds ?? 0;
    } finally {
      await player.dispose();
    }
  }

  Future<List<Map<String, dynamic>>> fetchWorks() => _readWorks();

  Future<void> deleteWork(String id) async {
    final dir = await _getWorksDir();
    final works = await _readWorks();
    works.removeWhere((work) => work['id'] == id);
    await _writeWorks(works);
    for (final suffix in ['vocals', 'instrumental']) {
      final file = File(p.join(dir.path, '${id}_$suffix.wav'));
      if (await file.exists()) await file.delete();
    }
  }
}
