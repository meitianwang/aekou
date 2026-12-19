import 'dart:io';

import 'package:aekou_app/services/target_db.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stores and removes separated target templates locally', () async {
    final root = await Directory.systemTemp.createTemp('aekou-target-db');
    final source = File('${root.path}/source.wav');
    final vocals = File('${root.path}/vocals.wav');
    final instrumental = File('${root.path}/instrumental.wav');
    await source.writeAsBytes([1, 2, 3]);
    await vocals.writeAsBytes([4, 5, 6]);
    await instrumental.writeAsBytes([7, 8, 9]);

    final db = TargetDB.forTesting(root);
    final item = await db.addTarget(
      name: 'Fixture song',
      vocalsPath: vocals.path,
      instrumentalPath: instrumental.path,
      originalPath: source.path,
    );
    final loaded = await db.loadAll();

    expect(loaded.single.name, 'Fixture song');
    expect(await File(await db.getVocalsPath(item)).readAsBytes(), [4, 5, 6]);
    expect(
      await File((await db.getInstrumentalPath(item))!).readAsBytes(),
      [7, 8, 9],
    );

    await db.removeTarget(item.id);
    expect(await db.loadAll(), isEmpty);
    expect(await File(await db.getVocalsPath(item)).exists(), isFalse);
    expect(
      await File((await db.getInstrumentalPath(item))!).exists(),
      isFalse,
    );
    await root.delete(recursive: true);
  });
}
