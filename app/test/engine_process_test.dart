import 'package:aekou_app/services/engine_process.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('missing embedded runtime reports notInstalled', () async {
    final manager = EngineProcessManager(probe: () async => false);
    await manager.start();
    expect(manager.state, EngineProcessState.failed);
    expect(manager.failureReason, EngineFailureReason.notInstalled);
    manager.dispose();
  });

  test('ready embedded runtime enters running and is idempotent', () async {
    final manager = EngineProcessManager(probe: () async => true);
    await manager.start();
    expect(manager.state, EngineProcessState.running);
    await manager.start();
    expect(manager.state, EngineProcessState.running);
    await manager.stop();
    expect(manager.state, EngineProcessState.stopped);
    manager.dispose();
  });
}
