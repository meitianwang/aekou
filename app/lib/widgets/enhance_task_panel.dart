import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/l10n.dart';
import '../models/engine_install_notifier.dart';
import '../models/enhance_task_state.dart';
import '../models/enhance_task_notifier.dart';

class EnhanceTaskPanel extends ConsumerWidget {
  final VoidCallback onClose;
  const EnhanceTaskPanel({super.key, required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(enhanceTaskQueueProvider);
    final theme = Theme.of(context);

    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(12),
      color: theme.colorScheme.surfaceContainerHigh,
      child: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Icon(Icons.queue_music_rounded, size: 18,
                      color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(context.l10n.taskQueue,
                        style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600)),
                  ),
                  if (state.tasks.any((t) =>
                      t.status == EnhanceTaskStatus.done ||
                      t.status == EnhanceTaskStatus.failed))
                    TextButton(
                      onPressed: () => ref
                          .read(enhanceTaskQueueProvider.notifier)
                          .dismissCompleted(),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        textStyle: theme.textTheme.labelSmall,
                      ),
                      child: Text(context.l10n.clearCompleted),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: onClose,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // Task list
            if (state.tasks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(context.l10n.noTasks,
                      style: const TextStyle(color: Colors.grey)),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: state.tasks.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) => _TaskRow(
                    task: state.tasks[i],
                    onNavigated: onClose,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TaskRow extends ConsumerWidget {
  final EnhanceTask task;
  final VoidCallback onNavigated;
  const _TaskRow({required this.task, required this.onNavigated});

  VoidCallback? _resolveTapAction(BuildContext context, WidgetRef ref) {
    return switch (task.kind) {
      EnhanceTaskKind.voiceEnhance => () {
          onNavigated();
          context.go('/library');
        },
      EnhanceTaskKind.targetSeparate => () {
          onNavigated();
          context.go('/targets');
        },
      EnhanceTaskKind.voiceConvert => () {
          onNavigated();
          context.go(
            task.status == EnhanceTaskStatus.done ? '/works' : '/studio',
          );
        },
      EnhanceTaskKind.engineInstall => () {
          onNavigated();
          if (task.status == EnhanceTaskStatus.running ||
              task.status == EnhanceTaskStatus.failed) {
            ref.read(engineInstallProvider.notifier).showOverlay();
          } else {
            context.go('/settings');
          }
        },
      EnhanceTaskKind.mediaExtract => null,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final (icon, color) = switch (task.status) {
      EnhanceTaskStatus.pending => (
          Icons.schedule_rounded,
          theme.colorScheme.onSurfaceVariant,
        ),
      EnhanceTaskStatus.running => (
          Icons.hourglass_top_rounded,
          theme.colorScheme.primary,
        ),
      EnhanceTaskStatus.done => (Icons.check_circle_rounded, Colors.green),
      EnhanceTaskStatus.failed => (
          Icons.error_rounded,
          theme.colorScheme.error,
        ),
    };
    final kindLabel = switch (task.kind) {
      EnhanceTaskKind.voiceEnhance => l10n.taskKindEnhance,
      EnhanceTaskKind.targetSeparate => l10n.taskKindTarget,
      EnhanceTaskKind.voiceConvert => l10n.taskKindConvert,
      EnhanceTaskKind.mediaExtract => l10n.taskKindExtract,
      EnhanceTaskKind.engineInstall => l10n.taskKindEngine,
    };
    final statusLabel = switch (task.status) {
      EnhanceTaskStatus.pending => l10n.taskPending,
      EnhanceTaskStatus.running =>
        (task.progressMessage != null && task.progressMessage!.isNotEmpty)
            ? task.progressMessage!
            : l10n.taskRunning,
      EnhanceTaskStatus.done => l10n.taskDone,
      EnhanceTaskStatus.failed =>
        task.fallbackSaved ? l10n.taskFailed : l10n.taskFailedGeneral,
    };
    final onTap = _resolveTapAction(context, ref);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            task.status == EnhanceTaskStatus.running
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: color,
                    ),
                  )
                : Icon(icon, size: 18, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.name,
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$kindLabel · $statusLabel',
                    style: theme.textTheme.bodySmall?.copyWith(color: color),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (task.errorMessage != null &&
                      task.errorMessage!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        task.errorMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontSize: 10,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
