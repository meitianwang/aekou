import 'package:aekou_app/services/model_installer.dart';

Future<void> main(List<String> args) async {
  final manifestPath = args.isNotEmpty
      ? args.first
      : '/tmp/aekou-offline-package/manifest.json';
  final installer = ModelInstaller(installDir: ModelInstaller.defaultInstallDir());
  final manifest = await installer.fetchManifest(manifestPath: manifestPath);
  final plan = await installer.plan(
    manifest,
    categories: const {'convert', 'separate', 'engine', 'env'},
  );
  print(
    'plan: ${plan.toDownload.length} files, '
    '${plan.totalBytesToDownload} bytes, ${plan.toSkip.length} skipped',
  );
  await installer.install(plan, onProgress: (progress) {
    if (progress.filesDone == progress.filesTotal) {
      print('install: complete');
    }
  });
  print('install: ${installer.installDir}');
}
