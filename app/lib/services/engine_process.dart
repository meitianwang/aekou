import 'package:flutter/foundation.dart';

enum EngineProcessState {
  stopped,
  starting,
  running,
  external,
  failed,
}

enum EngineFailureReason {
  notInstalled,
  spawnError,
  readyTimeout,
  crashed,
}

/// 管理同进程内嵌引擎的就绪状态。
class EngineProcessManager extends ChangeNotifier {
  EngineProcessManager({Future<bool> Function()? probe}) : _probe = probe;

  final Future<bool> Function()? _probe;

  EngineProcessState _state = EngineProcessState.stopped;
  EngineProcessState get state => _state;
  EngineFailureReason? failureReason;
  String? lastError;
  bool _disposed = false;

  void _setState(EngineProcessState value) {
    if (_disposed || _state == value) return;
    _state = value;
    notifyListeners();
  }

  Future<void> start() async {
    if (_state == EngineProcessState.starting ||
        _state == EngineProcessState.running ||
        _state == EngineProcessState.external) {
      return;
    }
    lastError = null;
    failureReason = null;
    _setState(EngineProcessState.starting);

    final ready = await _probe?.call() ?? false;
    if (ready) {
      _setState(EngineProcessState.running);
      return;
    }

    failureReason = EngineFailureReason.notInstalled;
    lastError =
        'Embedded Python engine is unavailable. Install an offline package in Settings.';
    _setState(EngineProcessState.failed);
  }

  Future<void> stop() async {
    _setState(EngineProcessState.stopped);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
