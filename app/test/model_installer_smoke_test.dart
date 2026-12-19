import 'dart:convert';
import 'dart:io';

import 'package:aekou_app/services/model_installer.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('installs and verifies files from a local offline package', () async {
    final root = Directory(
      '/tmp/aekou-offline-installer-${DateTime.now().millisecondsSinceEpoch}',
    );
    final packageDir = Directory('${root.path}/package');
    final installDir = Directory('${root.path}/models');
    await packageDir.create(recursive: true);

    final content = utf8.encode('offline model fixture');
    final source = File('${packageDir.path}/models/fixture.bin');
    await source.create(recursive: true);
    await source.writeAsBytes(content);
    final manifest = {
      'schema_version': '3.0',
      'generated_at': '2026-11-04T00:00:00Z',
      'files': [
        {
          'path': 'models/fixture.bin',
          'size': content.length,
          'sha256': sha256.convert(content).toString(),
          'category': 'convert',
        }
      ],
    };
    final manifestFile = File('${packageDir.path}/manifest.json');
    await manifestFile.writeAsString(jsonEncode(manifest));

    final installer = ModelInstaller(installDir: installDir.path);
    final parsed =
        await installer.fetchManifest(manifestPath: manifestFile.path);
    final plan = await installer.plan(parsed, categories: {'convert'});
    expect(plan.toDownload, hasLength(1));

    await installer.install(plan);
    expect(
      await File('${installDir.path}/models/fixture.bin').readAsBytes(),
      content,
    );
    expect(await installer.verify(parsed, categories: {'convert'}), isEmpty);

    final secondPlan = await installer.plan(parsed, categories: {'convert'});
    expect(secondPlan.toSkip, hasLength(1));
    expect(secondPlan.toDownload, isEmpty);
    await root.delete(recursive: true);
  });

  test('downloads via HTTP with Range resume and SHA-256 verification',
      () async {
    final root = Directory(
      '/tmp/aekou-online-installer-${DateTime.now().millisecondsSinceEpoch}',
    );
    final installDir = Directory('${root.path}/models');
    await installDir.create(recursive: true);

    final payload = List<int>.generate(4096, (i) => i % 251);
    final digest = sha256.convert(payload).toString();
    var rangeHeaderSeen = false;

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final baseUrl = 'http://127.0.0.1:${server.port}';
    server.listen((HttpRequest req) async {
      if (req.uri.path == '/manifest.json') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'schema_version': '2.0',
          'generated_at': '2026-12-19T00:00:00Z',
          'files': [
            {
              'path': 'seed-vc/weights.bin',
              'url': '$baseUrl/seed-vc/weights.bin',
              'size': payload.length,
              'sha256': digest,
              'category': 'convert',
            }
          ],
        }));
        await req.response.close();
        return;
      }

      if (req.uri.path == '/seed-vc/weights.bin') {
        final range = req.headers.value(HttpHeaders.rangeHeader);
        if (range != null && range.startsWith('bytes=')) {
          rangeHeaderSeen = true;
          final start =
              int.parse(range.substring('bytes='.length).split('-').first);
          final slice = payload.sublist(start);
          req.response.statusCode = HttpStatus.partialContent;
          req.response.headers.contentLength = slice.length;
          req.response.add(slice);
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentLength = payload.length;
        req.response.add(payload);
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    try {
      // Pre-populate a 1024-byte .partial file to verify HTTP Range resume
      final partialFile = File('${installDir.path}/seed-vc/weights.bin.partial');
      await partialFile.parent.create(recursive: true);
      await partialFile.writeAsBytes(payload.sublist(0, 1024));

      final installer = ModelInstaller(installDir: installDir.path);
      final manifest =
          await installer.fetchManifest(url: '$baseUrl/manifest.json');
      final plan = await installer.plan(manifest, categories: {'convert'});
      expect(plan.toDownload, hasLength(1));

      var lastBytes = 0;
      await installer.install(plan, onProgress: (p) {
        lastBytes = p.bytesDone;
      });

      expect(rangeHeaderSeen, isTrue);
      expect(lastBytes, payload.length);
      expect(await partialFile.exists(), isFalse);
      expect(
        await File('${installDir.path}/seed-vc/weights.bin').readAsBytes(),
        payload,
      );
      expect(await installer.verify(manifest, categories: {'convert'}), isEmpty);
    } finally {
      await server.close(force: true);
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    }
  });
}
