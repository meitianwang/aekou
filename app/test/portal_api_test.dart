import 'dart:io';

import 'package:aekou_app/services/portal_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('publishes, reads and deletes works using only local files', () async {
    final root = Directory(
      '/tmp/aekou-local-works-${DateTime.now().millisecondsSinceEpoch}',
    );
    await root.create(recursive: true);
    final source = File('${root.path}/source.wav');
    await source.writeAsBytes([1, 2, 3, 4]);
    final api = PortalApi(
      directory: Directory('${root.path}/works'),
      durationReader: (_) async => 42,
    );

    final result = await api.publishWork(
      title: 'Offline work',
      sourceName: 'source',
      targetName: 'target',
      vocalsFilePath: source.path,
    );
    final id = result['work']!['id'] as String;
    expect((await api.fetchWorks()).single['duration_seconds'], 42);
    expect((await api.fetchWorks()).single['title'], 'Offline work');
    expect(await api.downloadAudio(result['work']!['vocals_url'] as String), [
      1,
      2,
      3,
      4,
    ]);

    await api.deleteWork(id);
    expect(await api.fetchWorks(), isEmpty);
    await root.delete(recursive: true);
  });
}
