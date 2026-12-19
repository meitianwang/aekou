import 'dart:async';
import 'dart:ui' show AppExitResponse;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'config/l10n.dart';
import 'config/router.dart';
import 'config/theme.dart';
import 'services/embedded_python.dart';

class AekouApp extends ConsumerStatefulWidget {
  const AekouApp({super.key});

  @override
  ConsumerState<AekouApp> createState() => _AekouAppState();
}

class _AekouAppState extends ConsumerState<AekouApp>
    with WidgetsBindingObserver {
  static const _quitChannel = MethodChannel('aekou/quit');
  bool _exitRequested = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached && !_exitRequested) {
      _exitRequested = true;
      EmbeddedPython.shutdown();
    }
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    if (_exitRequested) return AppExitResponse.exit;
    _exitRequested = true;
    // 先取消本次退出，避免 Flutter 在我们 finalize Python 时提前拆 Dart VM。
    // 清理完成后再通过原生通道触发第二次退出；第二次直接返回 exit。
    unawaited(_shutdownThenQuit());
    return AppExitResponse.cancel;
  }

  Future<void> _shutdownThenQuit() async {
    await EmbeddedPython.shutdown();
    await _quitChannel.invokeMethod('quit');
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Aekou',
      debugShowCheckedModeBanner: false,
      theme: AekouTheme.light,
      darkTheme: AekouTheme.dark,
      themeMode: ThemeMode.dark,
      locale: ref.watch(appLocaleProvider),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    );
  }
}
