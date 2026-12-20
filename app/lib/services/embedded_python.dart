import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import 'model_installer.dart';

class EngineUnavailableException implements Exception {
  final String message;
  const EngineUnavailableException(this.message);

  @override
  String toString() => message;
}

/// 在当前 Dart 进程的后台 isolate 中运行 CPython。
class EmbeddedPython {
  static Future<_Worker>? _workerFuture;
  static _Worker? _activeWorker;

  /// True while a request is actively running inside the embedded Python worker.
  static bool get isBusy => _activeWorker?.isBusy ?? false;

  /// 将内置于 App bundle 的 `assets/engine/engine.tar.gz` 按 sha256 同步到
  /// `<Aekou>/engine`，使轻量安装包自带最新推理源码，无需等 CDN 下载几十个小文件。
  static Future<void> ensureBundledEngineExtracted({String? aekouDir}) async {
    final root = aekouDir ?? p.dirname(ModelInstaller.defaultInstallDir());
    final engineDir = Directory(p.join(root, 'engine'));
    final stampFile = File(p.join(engineDir.path, '.bundled_sha256'));
    final entryFile = File(p.join(engineDir.path, 'embedded_engine.py'));

    String bundledSha;
    try {
      bundledSha =
          (await rootBundle.loadString('assets/engine/engine.sha256')).trim();
    } catch (_) {
      return;
    }
    if (bundledSha.isEmpty) return;

    if (await entryFile.exists() &&
        await stampFile.exists() &&
        (await stampFile.readAsString()).trim() == bundledSha) {
      return;
    }

    final data = await rootBundle.load('assets/engine/engine.tar.gz');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );

    final tmpDir = await Directory.systemTemp.createTemp('aekou-bundled-eng-');
    try {
      final archive = File(p.join(tmpDir.path, 'engine.tar.gz'));
      await archive.writeAsBytes(bytes, flush: true);

      if (await engineDir.exists()) {
        await engineDir.delete(recursive: true);
      }
      await engineDir.create(recursive: true);

      final result =
          await Process.run('tar', ['-xzf', archive.path, '-C', engineDir.path]);
      if (result.exitCode != 0) {
        throw StateError('Failed to extract bundled engine: ${result.stderr}');
      }
      await stampFile.writeAsString(bundledSha);
    } finally {
      if (await tmpDir.exists()) {
        await tmpDir.delete(recursive: true);
      }
    }
  }

  static Future<Map<String, dynamic>> request(
    String op,
    Map<String, dynamic> args,
  ) async {
    final worker = await _ensureWorker();
    return worker.request(op, args);
  }

  /// 在应用退出前杀掉后台 isolate，否则 Flutter 引擎会一直等它结束，
  /// 导致鼠标指针转圈、app 无法退出。
  static Future<void> shutdown() async {
    final future = _workerFuture;
    if (future == null) return;
    _workerFuture = null;
    _activeWorker = null;
    try {
      final worker = await future;
      if (worker.isBusy) {
        // Python 正在同步执行（加载模型/推理），收不到 shutdown 消息。
        // 此时杀 isolate 会把 GIL 留在死线程上，libtorch 的 C++ 析构
        // 随后会在 exit() 里等 GIL 死锁。直接结束进程，绕开这条死锁路径。
        _hardExit();
      }
      await worker.shutdown();
    } catch (_) {
      // 进程即将退出，清理失败也无所谓。
    }
  }

  static Future<_Worker> _ensureWorker() async {
    final existing = _workerFuture;
    if (existing != null) return existing;

    final starting = _Worker.start();
    _workerFuture = starting;
    try {
      final worker = await starting;
      _activeWorker = worker;
      return worker;
    } catch (_) {
      // A failed runtime lookup must not poison a later retry after the
      // user installs the offline runtime in Settings.
      _workerFuture = null;
      _activeWorker = null;
      rethrow;
    }
  }
}

class _Worker {
  final ReceivePort _port = ReceivePort();
  final Completer<void> _ready = Completer<void>();
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  Completer<void>? _shutdownCompleter;
  late final String _engineDir;
  late final String _modelDir;
  SendPort? _toWorker;
  Isolate? _isolate;
  int _nextId = 0;

  static Future<_Worker> start() async {
    final paths = await _EnginePaths.resolve();
    final worker = _Worker();
    worker._engineDir = paths.engineDir;
    worker._modelDir = paths.modelDir;
    worker._port.listen(worker._onMessage);
    worker._isolate = await Isolate.spawn(_workerMain, {
      'sendPort': worker._port.sendPort,
      'lib': paths.libpython,
      'pythonBin': paths.pythonBin,
      'home': paths.runtimeDir,
      'engine': paths.engineDir,
    });
    await worker._ready.future;
    return worker;
  }

  Future<void> shutdown() async {
    final worker = _toWorker;
    if (worker == null) {
      _isolate?.kill(priority: Isolate.immediate);
      return;
    }
    final completer = Completer<void>();
    _shutdownCompleter = completer;
    worker.send({'type': 'shutdown'});
    await completer.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        _isolate?.kill(priority: Isolate.immediate);
        _hardExit();
      },
    );
  }

  bool get isBusy => _pending.isNotEmpty;

  void _onMessage(Object? message) {
    if (message is! Map) return;
    final map = Map<String, dynamic>.from(message);
    switch (map['type']) {
      case 'port':
        _toWorker = map['port'] as SendPort;
      case 'ready':
        if (!_ready.isCompleted) _ready.complete();
      case 'error':
        final error = StateError(map['error'] as String? ?? 'embedded engine failed');
        if (!_ready.isCompleted) _ready.completeError(error);
        for (final pending in _pending.values) {
          if (!pending.isCompleted) pending.completeError(error);
        }
        _pending.clear();
      case 'done':
        final id = map['id'] as int;
        final pending = _pending.remove(id);
        if (pending != null && !pending.isCompleted) pending.complete(map);
      case 'shutdown_done':
        final completer = _shutdownCompleter;
        if (completer != null && !completer.isCompleted) completer.complete();
    }
  }

  Future<Map<String, dynamic>> request(
    String op,
    Map<String, dynamic> args,
  ) async {
    final worker = _toWorker;
    if (worker == null) throw const EngineUnavailableException('engine not initialized');

    final dir = await Directory.systemTemp.createTemp('aekou-engine-');
    final requestFile = File(p.join(dir.path, 'request.json'));
    final resultFile = File(p.join(dir.path, 'result.json'));
    await requestFile.writeAsString(jsonEncode({
      'op': op,
      'engine_dir': _engineDir,
      'model_dir': _modelDir,
      'args': args,
    }));

    final id = _nextId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    worker.send({
      'id': id,
      'requestPath': requestFile.path,
      'resultPath': resultFile.path,
    });

    try {
      final message = await completer.future;
      if (message['error'] != null) {
        throw StateError(message['error'] as String);
      }
      final raw = await File(message['resultPath'] as String).readAsString();
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } finally {
      await dir.delete(recursive: true);
    }
  }
}

class _EnginePaths {
  final String libpython;
  final String? pythonBin;
  final String runtimeDir;
  final String engineDir;
  final String modelDir;

  const _EnginePaths({
    required this.libpython,
    this.pythonBin,
    required this.runtimeDir,
    required this.engineDir,
    required this.modelDir,
  });

  static Future<_EnginePaths> resolve() async {
    final aekouDir = p.dirname(ModelInstaller.defaultInstallDir());
    await EmbeddedPython.ensureBundledEngineExtracted(aekouDir: aekouDir);
    final runtimeDir = p.join(aekouDir, 'runtime');
    final engineDir = p.join(aekouDir, 'engine');
    final modelDir = p.join(aekouDir, 'models');

    if (!await Directory(engineDir).exists() ||
        !await File(p.join(engineDir, 'embedded_engine.py')).exists()) {
      throw const EngineUnavailableException(
        'Embedded engine source is not installed.',
      );
    }

    String? libpython;
    String? pythonBin;

    if (Platform.isWindows) {
      final rootDir = Directory(runtimeDir);
      if (await rootDir.exists()) {
        final dlls = await rootDir
            .list()
            .where((entry) =>
                entry is File &&
                RegExp(r'^python3\d+\.dll$', caseSensitive: false)
                    .hasMatch(p.basename(entry.path)))
            .cast<File>()
            .toList();
        if (dlls.isNotEmpty) {
          dlls.sort((a, b) => a.path.compareTo(b.path));
          libpython = dlls.last.path;
        }
        final exe = File(p.join(runtimeDir, 'python.exe'));
        if (await exe.exists()) pythonBin = exe.path;
      }
    } else {
      final libDir = Directory(p.join(runtimeDir, 'lib'));
      if (await libDir.exists()) {
        final ext = Platform.isMacOS ? '.dylib' : '.so';
        final candidates = await libDir
            .list()
            .where((entry) =>
                entry is File &&
                p.basename(entry.path).startsWith('libpython3.') &&
                p.basename(entry.path).contains(ext))
            .cast<File>()
            .toList();
        if (candidates.isNotEmpty) {
          candidates.sort((a, b) => a.path.compareTo(b.path));
          libpython = candidates.last.path;
        }
      }
      final binDir = Directory(p.join(runtimeDir, 'bin'));
      for (final name in ['python3', 'python3.11', 'python3.10', 'python']) {
        final f = File(p.join(binDir.path, name));
        if (await f.exists()) {
          pythonBin = f.path;
          break;
        }
      }
    }

    if (libpython == null) {
      throw const EngineUnavailableException(
        'Embedded Python runtime is not installed.',
      );
    }

    // 核心模型哨兵检查：缺权重时直接报未安装，触发自动下载引导，避免先启动 Python 再抛长栈报错。
    const requiredModelSentinels = [
      'seed-vc/DiT_seed_v2_uvit_whisper_base_f0_44k_bigvgan_pruned_ft_ema_v2.pth',
      'campplus/campplus_cn_common.bin',
      'rmvpe/rmvpe.pt',
      'bigvgan/bigvgan_generator.pt',
      'whisper-small/config.json',
      'uvr5_models/UVR-MDX-NET-Inst_HQ_3.onnx',
    ];
    for (final rel in requiredModelSentinels) {
      if (!await File(p.join(modelDir, rel)).exists()) {
        throw EngineUnavailableException('Required model is missing: $rel');
      }
    }

    return _EnginePaths(
      libpython: libpython,
      pythonBin: pythonBin,
      runtimeDir: runtimeDir,
      engineDir: engineDir,
      modelDir: modelDir,
    );
  }
}

typedef _PyInitializeNative = Void Function();
typedef _PyInitializeDart = void Function();
typedef _PyRunNative = Int32 Function(Pointer<Uint8>);
typedef _PyRunDart = int Function(Pointer<Uint8>);
typedef _PyFinalizeExNative = Int32 Function();
typedef _PyFinalizeExDart = int Function();
typedef _ExitNative = Void Function(Int32);
typedef _ExitDart = void Function(int);
typedef _SetenvNative = Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Int32);
typedef _SetenvDart = int Function(Pointer<Utf8>, Pointer<Utf8>, int);
typedef _PutenvNative = Int32 Function(Pointer<Utf8>);
typedef _PutenvDart = int Function(Pointer<Utf8>);

void _setNativeEnv(DynamicLibrary libc, String key, String value) {
  if (Platform.isWindows) {
    final putenv = libc.lookupFunction<_PutenvNative, _PutenvDart>('_putenv');
    final pair = '$key=$value'.toNativeUtf8();
    try {
      putenv(pair);
    } finally {
      malloc.free(pair);
    }
    return;
  }
  final setenv = libc.lookupFunction<_SetenvNative, _SetenvDart>('setenv');
  final kPtr = key.toNativeUtf8();
  final vPtr = value.toNativeUtf8();
  try {
    setenv(kPtr, vPtr, 1);
  } finally {
    malloc.free(kPtr);
    malloc.free(vPtr);
  }
}

void _hardExit() {
  final libc = DynamicLibrary.process();
  final exit = libc.lookupFunction<_ExitNative, _ExitDart>('_exit');
  exit(0);
}

void _workerMain(Map<String, dynamic> init) {
  final out = init['sendPort'] as SendPort;
  final inbox = ReceivePort();
  out.send({'type': 'port', 'port': inbox.sendPort});

  _PyRunDart? run;
  _PyFinalizeExDart? finalize;
  try {
    final lib = DynamicLibrary.open(init['lib'] as String);
    final libc = Platform.isWindows
        ? DynamicLibrary.open('ucrtbase.dll')
        : DynamicLibrary.process();
    final home = init['home'] as String;
    final engine = init['engine'] as String;
    final sep = Platform.isWindows ? ';' : ':';
    final binDir = p.join(home, 'bin');
    final processPathValue = Platform.isWindows
        ? '$binDir$sep$home$sep${Platform.environment['PATH'] ?? ''}'
        : '$binDir$sep${Platform.environment['PATH'] ?? ''}';

    _setNativeEnv(libc, 'PYTHONHOME', home);
    _setNativeEnv(libc, 'PYTHONPATH', engine);
    _setNativeEnv(libc, 'PATH', processPathValue);

    final initialize =
        lib.lookupFunction<_PyInitializeNative, _PyInitializeDart>('Py_Initialize');
    run = lib.lookupFunction<_PyRunNative, _PyRunDart>('PyRun_SimpleString');
    finalize =
        lib.lookupFunction<_PyFinalizeExNative, _PyFinalizeExDart>('Py_FinalizeEx');
    initialize();
    // multiprocessing spawn 会用 sys.executable 重新拉起子进程。嵌入模式
    // 下它默认指向 Aekou 可执行文件，macOS 会把子进程当成第二个 App。
    // 指到 runtime 里的 python 可执行文件，子进程就不会再冒用 Aekou 身份。
    final pythonBin = init['pythonBin'] as String?;
    if (pythonBin != null && File(pythonBin).existsSync()) {
      final encoded = base64Encode(utf8.encode(pythonBin));
      final configure = '''
import base64, sys
_p = base64.b64decode("$encoded").decode()
sys.executable = _p
sys._base_executable = _p
''';
      final configurePtr = configure.toNativeUtf8();
      try {
        run.call(configurePtr.cast<Uint8>());
      } finally {
        malloc.free(configurePtr);
      }
    }
    out.send({'type': 'ready'});
  } catch (e) {
    out.send({'type': 'error', 'error': e.toString()});
    return;
  }

  inbox.listen((message) {
    final map = Map<String, dynamic>.from(message as Map);
    if (map['type'] == 'shutdown') {
      try {
        // CPython 3.10 的 threading._shutdown 只有在
        // _main_thread.ident == get_ident() 时才释放主线程的
        // _tstate_lock。内嵌解释器里这两个 ident 不相等，锁会留在
        // _shutdown_locks 里，finalize 的 join 循环就会等自己。
        // 这里照着同一分支把主线程锁释放并 stop 掉。
        final patch = '''
import threading
_t = threading._main_thread
_lock = getattr(_t, "_tstate_lock", None)
if _lock is not None:
    try:
        if _lock.locked():
            _lock.release()
        _t._stop()
    except Exception:
        pass
    try:
        threading._shutdown_locks.discard(_lock)
    except Exception:
        pass
'''.toNativeUtf8();
        try {
          run?.call(patch.cast<Uint8>());
        } finally {
          malloc.free(patch);
        }
        finalize?.call();
      } catch (_) {
        // 进程即将退出，清理失败也无所谓。
      }
      out.send({'type': 'shutdown_done'});
      Isolate.current.kill(priority: Isolate.immediate);
      return;
    }
    try {
      final engine = init['engine'] as String;
      final bootstrap = '''
import base64, sys
sys.path.insert(0, base64.b64decode("${base64Encode(utf8.encode(engine))}").decode())
import embedded_engine
embedded_engine.handle(
    base64.b64decode("${base64Encode(utf8.encode(map['requestPath'] as String))}").decode(),
    base64.b64decode("${base64Encode(utf8.encode(map['resultPath'] as String))}").decode(),
)
''';
      final code = bootstrap.toNativeUtf8();
      try {
        final rc = run!(code.cast<Uint8>());
        if (rc != 0) {
          out.send({
            'type': 'done',
            'id': map['id'],
            'resultPath': map['resultPath'],
            'error': 'Python bootstrap failed ($rc)',
          });
          return;
        }
      } finally {
        malloc.free(code);
      }
      out.send({
        'type': 'done',
        'id': map['id'],
        'resultPath': map['resultPath'],
      });
    } catch (e) {
      out.send({
        'type': 'done',
        'id': map['id'],
        'resultPath': map['resultPath'],
        'error': e.toString(),
      });
    }
  });
}
