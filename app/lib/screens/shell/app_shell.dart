// ═══════════════════════════════════════
// App Shell
//
// /player → full-screen immersive, no shell chrome (retains global toast, shortcuts & media keys)
// other   → left sidebar + content + bottom interactive mini-player bar

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/l10n.dart';
import '../../models/enhance_task_notifier.dart';
import '../../models/enhance_task_state.dart';
import '../../models/engine_install_notifier.dart';
import '../../models/mixer_notifier.dart';
import '../../models/mixer_state.dart';
import '../../models/works_notifier.dart';
import '../../services/engine_process.dart';
import '../../services/macos_media_center.dart';
import '../../services/providers.dart';
import '../../widgets/enhance_task_panel.dart';
import '../../widgets/engine_setup_overlay.dart';
import '../../widgets/works_list_panel.dart';

class AppShell extends ConsumerStatefulWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _panelOpen = false;
  final MacosMediaCenter _mediaCenter = MacosMediaCenter();

  // Toast notification state
  final Set<String> _notifiedIds = {};
  bool _installPrompted = false;
  bool _toastVisible = false;
  ({String title, String subtitle, bool isSuccess})? _toast;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
    // 引擎随 App 静默拉起，同时预加载作品队列与 macOS 系统媒体中心桥接。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoStartEngine();
      _bootstrapPlayerAndMediaCenter();
    });
  }

  Future<void> _autoStartEngine() async {
    if (!mounted) return;
    await ref.read(engineProcessProvider).start();
  }

  Future<void> _bootstrapPlayerAndMediaCenter() async {
    if (!mounted) return;
    final notifier = ref.read(mixerProvider.notifier);
    _mediaCenter.attach(notifier);
    await ref.read(worksProvider.notifier).loadWorks();
    if (!mounted) return;
    _mediaCenter.syncState(
      ref.read(mixerProvider),
      fallbackArtist: context.l10n.aiSinging,
    );
  }

  bool _isEditableTextFocused() {
    final primaryFocus = FocusManager.instance.primaryFocus;
    final focusContext = primaryFocus?.context;
    if (focusContext == null) return false;
    if (focusContext.widget is EditableText) return true;
    if (focusContext.findAncestorWidgetOfExactType<EditableText>() != null) {
      return true;
    }
    if (focusContext.findAncestorStateOfType<EditableTextState>() != null) {
      return true;
    }
    return false;
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (!mounted) return false;
    if (_isEditableTextFocused()) return false;

    final isDown = event is KeyDownEvent;
    final isRepeat = event is KeyRepeatEvent;
    if (!isDown && !isRepeat) return false;

    final kb = HardwareKeyboard.instance;
    final hasCmdOrCtrl = kb.isMetaPressed || kb.isControlPressed;
    final hasAlt = kb.isAltPressed;
    final hasShift = kb.isShiftPressed;

    final mixer = ref.read(mixerProvider);
    final notifier = ref.read(mixerProvider.notifier);
    final key = event.logicalKey;

    // Space → Play / Pause
    if (key == LogicalKeyboardKey.space &&
        isDown &&
        !hasCmdOrCtrl &&
        !hasAlt &&
        !hasShift) {
      if (mixer.hasContent || mixer.queue.isNotEmpty) {
        unawaited(notifier.togglePlayPause());
        return true;
      }
      return false;
    }

    // M → Mute / Unmute
    if (key == LogicalKeyboardKey.keyM &&
        isDown &&
        !hasCmdOrCtrl &&
        !hasAlt &&
        !hasShift) {
      notifier.toggleMasterMute();
      return true;
    }

    // Cmd/Ctrl + Left/Right → Previous / Next Track
    if (key == LogicalKeyboardKey.arrowLeft &&
        isDown &&
        hasCmdOrCtrl &&
        !hasAlt &&
        !hasShift) {
      if (mixer.hasContent || mixer.queue.isNotEmpty) {
        unawaited(notifier.skipToPrevious());
        return true;
      }
      return false;
    }
    if (key == LogicalKeyboardKey.arrowRight &&
        isDown &&
        hasCmdOrCtrl &&
        !hasAlt &&
        !hasShift) {
      if (mixer.hasContent || mixer.queue.isNotEmpty) {
        unawaited(notifier.skipToNext());
        return true;
      }
      return false;
    }

    // Left / Right → Seek -5s / +5s
    if (key == LogicalKeyboardKey.arrowLeft &&
        !hasCmdOrCtrl &&
        !hasAlt &&
        !hasShift) {
      if (mixer.hasContent) {
        unawaited(notifier.seekRelative(const Duration(seconds: -5)));
        return true;
      }
      return false;
    }
    if (key == LogicalKeyboardKey.arrowRight &&
        !hasCmdOrCtrl &&
        !hasAlt &&
        !hasShift) {
      if (mixer.hasContent) {
        unawaited(notifier.seekRelative(const Duration(seconds: 5)));
        return true;
      }
      return false;
    }

    // Up / Down (or Cmd/Ctrl + Up / Down) → Master Volume +/- 5%
    if (key == LogicalKeyboardKey.arrowUp && !hasAlt && !hasShift) {
      final base = mixer.isMasterMuted ? 0.0 : mixer.masterVolume;
      notifier.setMasterVolume((base + 0.05).clamp(0.0, 1.0));
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown && !hasAlt && !hasShift) {
      final base = mixer.isMasterMuted ? 0.0 : mixer.masterVolume;
      notifier.setMasterVolume((base - 0.05).clamp(0.0, 1.0));
      return true;
    }

    return false;
  }

  void _togglePanel() => setState(() => _panelOpen = !_panelOpen);

  void _showToast({
    required String title,
    required String subtitle,
    required bool isSuccess,
  }) {
    _toastTimer?.cancel();
    setState(() {
      _toast = (title: title, subtitle: subtitle, isSuccess: isSuccess);
      _toastVisible = true;
    });
    _toastTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _toastVisible = false);
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _mediaCenter.detach();
    _toastTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final isPlayer = location == '/player';

    // Sync macOS Control Center / Now Playing card whenever playback state changes
    ref.listen<MixerState>(mixerProvider, (_, next) {
      _mediaCenter.syncState(
        next,
        fallbackArtist: next.abSource == PlaybackSource.ai
            ? context.l10n.aiSinging
            : context.l10n.originalSinging,
      );
    });

    // Listen for task queue changes: auto-open panel on new task, show toast on completion
    ref.listen<EnhanceTaskQueueState>(enhanceTaskQueueProvider, (prev, next) {
      for (final task in next.tasks) {
        final prevTask = prev?.tasks.where((t) => t.id == task.id).firstOrNull;

        // New task just started running → auto-open the panel when requested
        if (task.autoOpenPanel &&
            task.status == EnhanceTaskStatus.running &&
            (prevTask == null ||
                prevTask.status == EnhanceTaskStatus.pending)) {
          if (!_panelOpen) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_panelOpen) setState(() => _panelOpen = true);
            });
          }
        }

        // Task completed → show toast (via the single appToastProvider channel)
        if (_notifiedIds.contains(task.id)) continue;
        if ((task.status == EnhanceTaskStatus.done ||
                task.status == EnhanceTaskStatus.failed) &&
            prevTask?.status == EnhanceTaskStatus.running) {
          _notifiedIds.add(task.id);
          // 弹窗内提取音频与引擎下载已有各自专属完成反馈，不在此重复弹 Toast。
          if (task.kind == EnhanceTaskKind.mediaExtract ||
              task.kind == EnhanceTaskKind.engineInstall) {
            continue;
          }
          final success = task.status == EnhanceTaskStatus.done;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              final l10n = context.l10n;
              final title = switch (task.kind) {
                EnhanceTaskKind.voiceEnhance =>
                  success ? l10n.enhanceDone : l10n.enhanceFailed,
                EnhanceTaskKind.targetSeparate =>
                  success ? l10n.targetAdded : l10n.errSeparationFailed,
                EnhanceTaskKind.voiceConvert =>
                  success ? l10n.conversionDone : l10n.conversionFailed,
                EnhanceTaskKind.mediaExtract ||
                EnhanceTaskKind.engineInstall => '',
              };
              if (title.isEmpty) return;
              ref.read(appToastProvider.notifier).state = (
                title: title,
                subtitle: task.name,
                isSuccess: success,
              );
            }
          });
        }
      }
    });

    // Generic app-level toasts (e.g. "已添加", 循环模式切换)
    ref.listen<AppToast?>(appToastProvider, (_, toast) {
      if (toast == null) return;
      _showToast(
        title: toast.title,
        subtitle: toast.subtitle,
        isSuccess: toast.isSuccess,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(appToastProvider.notifier).state = null;
      });
    });

    // 引擎版本握手：启动探测完成后，若本地引擎协议过旧则提示一次。
    ref.listen<AsyncValue<EngineStatus>>(engineStatusProvider, (prev, next) {
      if (next.valueOrNull == EngineStatus.outdated &&
          prev?.valueOrNull != EngineStatus.outdated) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref.read(appToastProvider.notifier).state = (
              title: context.l10n.engineOutdatedTitle,
              subtitle: context.l10n.engineOutdatedSubtitle,
              isSuccess: false,
            );
          }
        });
      }
    });

    // 托管引擎就绪/接管外部引擎后，重新跑一次版本握手。
    // 启动失败时静默自愈：引擎缺失→弹离线包选择器完成安装；其余原因一次性提示。
    ref.listen<EngineProcessManager>(engineProcessProvider, (prev, next) {
      final becameReady =
          next.state == EngineProcessState.running ||
          next.state == EngineProcessState.external;
      final wasReady =
          prev?.state == EngineProcessState.running ||
          prev?.state == EngineProcessState.external;
      if (becameReady && !wasReady) {
        ref.invalidate(engineStatusProvider);
      }

      final becameFailed =
          next.state == EngineProcessState.failed &&
          prev?.state != EngineProcessState.failed;
      if (!becameFailed) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (next.failureReason == EngineFailureReason.notInstalled) {
          if (!_installPrompted) {
            _installPrompted = true;
            ref.read(engineInstallProvider.notifier).installOnline();
          }
          return;
        }
        final text = switch (next.failureReason) {
          EngineFailureReason.spawnError => context.l10n.engineFailSpawn,
          EngineFailureReason.readyTimeout => context.l10n.engineFailTimeout,
          EngineFailureReason.crashed ||
          EngineFailureReason.notInstalled ||
          null => context.l10n.engineFailCrashed,
        };
        ref.read(appToastProvider.notifier).state = (
          title: text,
          subtitle: context.l10n.engineFailHint,
          isSuccess: false,
        );
      });
    });

    // 仅当用户在后台下载时才弹 toast；若进度浮层在前台展示则由浮层本身呈现错误与重试按钮。
    ref.listen<EngineInstallState>(engineInstallProvider, (prev, next) {
      if (next.status == EngineInstallStatus.done &&
          prev?.status == EngineInstallStatus.running) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref.read(appToastProvider.notifier).state = (
              title: context.l10n.installDoneMsg,
              subtitle: '',
              isSuccess: true,
            );
          }
        });
      } else if (next.status == EngineInstallStatus.failed &&
          prev?.status != EngineInstallStatus.failed &&
          next.overlayDismissed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ref.read(appToastProvider.notifier).state = (
              title: context.l10n.installFailedMsg(next.error ?? ''),
              subtitle: context.l10n.engineFailHint,
              isSuccess: false,
            );
          }
        });
      }
    });

    if (isPlayer) {
      return Stack(
        children: [
          widget.child,
          if (_toast != null)
            Positioned(
              right: 24,
              bottom: 112,
              child: IgnorePointer(
                ignoring: !_toastVisible,
                child: AnimatedSlide(
                  offset: _toastVisible ? Offset.zero : const Offset(0, 0.3),
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  child: AnimatedOpacity(
                    opacity: _toastVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 250),
                    child: _ToastBanner(
                      title: _toast!.title,
                      subtitle: _toast!.subtitle,
                      isSuccess: _toast!.isSuccess,
                      onDismiss: () {
                        _toastTimer?.cancel();
                        setState(() => _toastVisible = false);
                      },
                    ),
                  ),
                ),
              ),
            ),
          const EngineSetupOverlay(),
        ],
      );
    }

    final mixer = ref.watch(mixerProvider);
    final notifier = ref.read(mixerProvider.notifier);
    final theme = Theme.of(context);

    return Stack(
      children: [
        Material(
          color: theme.scaffoldBackgroundColor,
          child: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    _Sidebar(
                      currentPath: location,
                      onTaskTap: _togglePanel,
                      panelOpen: _panelOpen,
                    ),
                    VerticalDivider(
                      width: 1,
                      color: theme.colorScheme.outlineVariant,
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          const _ShellTopBar(),
                          Expanded(child: widget.child),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _MiniPlayerBar(mixer: mixer, notifier: notifier),
            ],
          ),
        ),
        Positioned(
          left: 8,
          bottom: 68,
          child: IgnorePointer(
            ignoring: !_panelOpen,
            child: AnimatedSlide(
              offset: _panelOpen ? Offset.zero : const Offset(-0.05, 0.05),
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              child: AnimatedOpacity(
                opacity: _panelOpen ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: EnhanceTaskPanel(onClose: _togglePanel),
              ),
            ),
          ),
        ),
        // In-app toast notification
        if (_toast != null)
          Positioned(
            right: 24,
            bottom: 80,
            child: IgnorePointer(
              ignoring: !_toastVisible,
              child: AnimatedSlide(
                offset: _toastVisible ? Offset.zero : const Offset(0, 0.3),
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                child: AnimatedOpacity(
                  opacity: _toastVisible ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 250),
                  child: _ToastBanner(
                    title: _toast!.title,
                    subtitle: _toast!.subtitle,
                    isSuccess: _toast!.isSuccess,
                    onDismiss: () {
                      _toastTimer?.cancel();
                      setState(() => _toastVisible = false);
                    },
                  ),
                ),
              ),
            ),
          ),
        const EngineSetupOverlay(),
      ],
    );
  }
}

// ═══════════════════════════════════════
// Left Sidebar — navigation for browse pages
// ═══════════════════════════════════════

class _Sidebar extends ConsumerWidget {
  final String currentPath;
  final VoidCallback onTaskTap;
  final bool panelOpen;
  const _Sidebar({
    required this.currentPath,
    required this.onTaskTap,
    required this.panelOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final activeCount = ref.watch(
      enhanceTaskQueueProvider.select((s) => s.activeCount),
    );

    // Leave space for macOS traffic lights
    final topInset = MediaQuery.paddingOf(context).top;
    final safePadTop = topInset > 0 ? topInset : 28.0;

    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SizedBox(
        width: 180,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Brand — below macOS traffic lights
            Padding(
              padding: EdgeInsets.fromLTRB(16, safePadTop + 12, 16, 24),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/images/logo.png',
                      width: 28,
                      height: 28,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Aekou',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            // Nav items
            _SidebarItem(
              icon: Icons.library_music_rounded,
              label: context.l10n.library,
              isActive: currentPath == '/library',
              onTap: () => context.go('/library'),
            ),
            _SidebarItem(
              icon: Icons.queue_music_rounded,
              label: context.l10n.targetLibrary,
              isActive: currentPath == '/targets',
              onTap: () => context.go('/targets'),
            ),
            _SidebarItem(
              icon: Icons.tune_rounded,
              label: context.l10n.tuning,
              isActive: currentPath == '/studio',
              onTap: () => context.go('/studio'),
            ),
            _SidebarItem(
              icon: Icons.auto_awesome_mosaic_rounded,
              label: context.l10n.myWorks,
              isActive: currentPath == '/works',
              onTap: () => context.go('/works'),
            ),
            const Spacer(),
            // Task queue button with badge
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              child: Material(
                color: panelOpen
                    ? theme.colorScheme.primary.withValues(alpha: 0.1)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  onTap: onTaskTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.queue_rounded,
                          size: 18,
                          color: panelOpen
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            context.l10n.taskQueue,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: panelOpen
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: panelOpen
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (activeCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$activeCount',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onPrimary,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isActive
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: isActive
            ? theme.colorScheme.primary.withValues(alpha: 0.1)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════
// Mini Player Bar — persistent bottom bar on browse pages
// Click song area → go to full player
// ═══════════════════════════════════════

class _MiniPlayerBar extends ConsumerWidget {
  final MixerState mixer;
  final MixerNotifier notifier;
  const _MiniPlayerBar({required this.mixer, required this.notifier});

  static String _fmt(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 359999);
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final canControl = mixer.hasContent || mixer.queue.isNotEmpty;
    final isSpeedActive = (mixer.playbackSpeed - 1.0).abs() >= 0.01;
    final displayTitle = mixer.cleanTitle.isNotEmpty
        ? mixer.cleanTitle
        : mixer.title?.trim().isNotEmpty == true
        ? mixer.title!
        : mixer.tracks.isNotEmpty
        ? trackLabel(
            context,
            mixer.tracks.values.first.trackId,
            label: mixer.tracks.values.first.label,
          )
        : '';

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant, width: 0.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Thin 3px progress bar (original visual, interactive click/drag seek)
          _MiniScrubProgressBar(mixer: mixer, notifier: notifier),
          // Controls row
          SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  // Mini rotating disc → click to open player
                  GestureDetector(
                    onTap: () => context.go('/player'),
                    child: _MiniDisc(
                      isPlaying: mixer.isPlaying,
                      playbackSpeed: mixer.playbackSpeed,
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Song info → click to open player
                  Expanded(
                    child: mixer.hasContent
                        ? GestureDetector(
                            onTap: () => context.go('/player'),
                            behavior: HitTestBehavior.opaque,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayTitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                                Text(
                                  '${mixer.abSource == PlaybackSource.ai ? context.l10n.aiSinging : context.l10n.originalSinging} · ${_fmt(mixer.position)} / ${_fmt(mixer.duration)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.6),
                                    fontSize: 10,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  // Transport
                  IconButton(
                    icon: const Icon(Icons.skip_previous_rounded, size: 22),
                    tooltip: context.l10n.prevTrack,
                    onPressed: canControl
                        ? () => notifier.skipToPrevious()
                        : null,
                    color: theme.colorScheme.onSurface,
                    visualDensity: VisualDensity.compact,
                  ),
                  _MiniPlayButton(mixer: mixer, notifier: notifier),
                  IconButton(
                    icon: const Icon(Icons.skip_next_rounded, size: 22),
                    tooltip: context.l10n.nextTrack,
                    onPressed: canControl ? () => notifier.skipToNext() : null,
                    color: theme.colorScheme.onSurface,
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 4),
                  // Play mode
                  IconButton(
                    icon: Icon(playModeIcon(mixer.playMode), size: 18),
                    tooltip: playModeLabel(context, mixer.playMode),
                    color: mixer.playMode == PlayMode.repeatAll
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.primary,
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final next = notifier.cyclePlayMode();
                      ref.read(appToastProvider.notifier).state = (
                        title: playModeLabel(context, next),
                        subtitle: '',
                        isSuccess: true,
                      );
                    },
                  ),
                  // Speed
                  Builder(
                    builder: (btnCtx) => Tooltip(
                      message: context.l10n.playbackSpeed,
                      child: SizedBox(
                        height: 36,
                        child: InkWell(
                          onTap: () => showPlaybackSpeedSelector(
                            btnCtx,
                            bottomClearance: 68,
                          ),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Center(
                              child: Text(
                                formatSpeedLabel(mixer.playbackSpeed),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11,
                                  fontFamily: 'monospace',
                                  height: 1.0,
                                  fontWeight: isSpeedActive
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isSpeedActive
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Volume
                  Tooltip(
                    message: mixer.isMasterMuted
                        ? context.l10n.unmute
                        : context.l10n.mute,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: notifier.toggleMasterMute,
                        behavior: HitTestBehavior.opaque,
                        child: Icon(
                          volumeIconFor(
                            mixer.masterVolume,
                            isMuted: mixer.isMasterMuted,
                          ),
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 80,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 4,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 8,
                        ),
                        activeTrackColor: theme.colorScheme.onSurfaceVariant,
                        inactiveTrackColor: theme.colorScheme.outline
                            .withValues(alpha: 0.3),
                        thumbColor: theme.colorScheme.onSurfaceVariant,
                      ),
                      child: Slider(
                        value: mixer.effectiveMasterVolume,
                        onChanged: notifier.setMasterVolume,
                      ),
                    ),
                  ),
                  // Play queue
                  Builder(
                    builder: (btnCtx) => IconButton(
                      icon: const Icon(Icons.queue_music_rounded, size: 18),
                      tooltip: context.l10n.playQueue,
                      color: theme.colorScheme.onSurfaceVariant,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => showPlayQueueSheet(
                        btnCtx,
                        bottomClearance: 68,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniScrubProgressBar extends StatefulWidget {
  final MixerState mixer;
  final MixerNotifier notifier;

  const _MiniScrubProgressBar({
    required this.mixer,
    required this.notifier,
  });

  @override
  State<_MiniScrubProgressBar> createState() => _MiniScrubProgressBarState();
}

class _MiniScrubProgressBarState extends State<_MiniScrubProgressBar> {
  double? _dragFraction;

  void _commitSeek(double fraction) {
    final durMs = widget.mixer.duration.inMilliseconds;
    if (!widget.mixer.hasContent || durMs <= 0) return;
    final targetMs = (durMs * fraction.clamp(0.0, 1.0)).round();
    widget.notifier.seek(Duration(milliseconds: targetMs));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final durMs = widget.mixer.duration.inMilliseconds.toDouble();
    final posMs = widget.mixer.position.inMilliseconds.toDouble();
    final canScrub = widget.mixer.hasContent && durMs > 0;
    final liveProgress = canScrub ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;
    final value = (_dragFraction ?? liveProgress).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return MouseRegion(
          cursor: canScrub
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: canScrub
                ? (d) {
                    if (width <= 0) return;
                    _commitSeek((d.localPosition.dx / width).clamp(0.0, 1.0));
                  }
                : null,
            onHorizontalDragStart: canScrub
                ? (d) {
                    if (width <= 0) return;
                    setState(() {
                      _dragFraction = (d.localPosition.dx / width).clamp(
                        0.0,
                        1.0,
                      );
                    });
                  }
                : null,
            onHorizontalDragUpdate: canScrub
                ? (d) {
                    if (width <= 0) return;
                    setState(() {
                      _dragFraction = (d.localPosition.dx / width).clamp(
                        0.0,
                        1.0,
                      );
                    });
                  }
                : null,
            onHorizontalDragEnd: canScrub
                ? (_) {
                    final f = _dragFraction;
                    setState(() => _dragFraction = null);
                    if (f != null) _commitSeek(f);
                  }
                : null,
            onHorizontalDragCancel: () => setState(() => _dragFraction = null),
            child: SizedBox(
              height: 3,
              child: LinearProgressIndicator(
                value: value,
                backgroundColor: theme.colorScheme.outline.withValues(
                  alpha: 0.15,
                ),
                valueColor: AlwaysStoppedAnimation(theme.colorScheme.primary),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MiniPlayButton extends StatelessWidget {
  final MixerState mixer;
  final MixerNotifier notifier;
  const _MiniPlayButton({required this.mixer, required this.notifier});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canToggle = mixer.hasContent || mixer.queue.isNotEmpty;
    return SizedBox(
      width: 34,
      height: 34,
      child: Material(
        color: theme.colorScheme.primary,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: canToggle ? () => notifier.togglePlayPause() : null,
          customBorder: const CircleBorder(),
          child: Center(
            child: Icon(
              mixer.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 20,
              color: theme.colorScheme.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

// Small rotating disc for the mini player bar
class _MiniDisc extends StatefulWidget {
  final bool isPlaying;
  final double playbackSpeed;
  const _MiniDisc({required this.isPlaying, required this.playbackSpeed});

  @override
  State<_MiniDisc> createState() => _MiniDiscState();
}

class _MiniDiscState extends State<_MiniDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  Duration _durationFor(double speed) =>
      Duration(milliseconds: (8000 / speed.clamp(0.5, 2.0)).round());

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      duration: _durationFor(widget.playbackSpeed),
      vsync: this,
    );
    if (widget.isPlaying) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(_MiniDisc old) {
    super.didUpdateWidget(old);
    if ((widget.playbackSpeed - old.playbackSpeed).abs() > 0.01) {
      _ctrl.duration = _durationFor(widget.playbackSpeed);
      if (widget.isPlaying) _ctrl.repeat();
    }
    if (widget.isPlaying && !old.isPlaying) _ctrl.repeat();
    if (!widget.isPlaying && old.isPlaying) _ctrl.stop();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) =>
          Transform.rotate(angle: _ctrl.value * 2 * pi, child: child),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF1A1A1A),
          border: Border.all(
            color: theme.colorScheme.outline.withValues(alpha: 0.5),
            width: 0.5,
          ),
        ),
        child: Center(
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.primary.withValues(alpha: 0.4),
            ),
            child: Center(
              child: Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF0D0D0D),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════
// Shell Top Bar — universal header for browse pages
// ═══════════════════════════════════════

class _ShellTopBar extends StatelessWidget {
  const _ShellTopBar();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final paddingTop = topInset > 0 ? topInset : 16.0;

    return Container(
      padding: EdgeInsets.fromLTRB(24, paddingTop, 24, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant,
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: [
          // Left: Back/Forward Navigation
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _NavArrow(
                icon: Icons.chevron_left_rounded,
                onTap: () {
                  if (GoRouter.of(context).canPop()) {
                    GoRouter.of(context).pop();
                  }
                },
              ),
              const SizedBox(width: 4),
              _NavArrow(icon: Icons.chevron_right_rounded, onTap: () {}),
            ],
          ),
          const SizedBox(width: 24),
          // Search Bar
          Container(
            height: 32,
            width: 240,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.searchVoicesOrWorks,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          const SizedBox(width: 24),
          IconButton(
            tooltip: context.l10n.settings,
            iconSize: 20,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
            icon: Icon(
              Icons.settings_outlined,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: () => context.go('/settings'),
          ),
        ],
      ),
    );
  }
}

class _NavArrow extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _NavArrow({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.05),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════
// Toast Banner — generic in-app notification
// ═══════════════════════════════════════

class _ToastBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isSuccess;
  final VoidCallback onDismiss;
  const _ToastBanner({
    required this.title,
    required this.subtitle,
    required this.isSuccess,
    required this.onDismiss,
  });

  Widget _buildContent(ThemeData theme, Color accentColor, IconData icon) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: accentColor),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                  fontSize: 13,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: onDismiss,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              Icons.close_rounded,
              size: 14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const successColor = Color(0xFF00E5CC);
    final accentColor = isSuccess ? successColor : theme.colorScheme.error;
    final icon = isSuccess ? Icons.check_circle_rounded : Icons.error_rounded;

    // Uniform border required for borderRadius + Border to render correctly in Flutter
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 3, color: accentColor),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: _buildContent(theme, accentColor, icon),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
