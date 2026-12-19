import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../config/l10n.dart';
import '../models/engine_install_notifier.dart';
import '../models/manifest.dart';

String formatInstallBytes(int bytes) {
  if (bytes >= 1000 * 1000 * 1000) {
    return '${(bytes / (1000 * 1000 * 1000)).toStringAsFixed(2)} GB';
  }
  if (bytes >= 1000 * 1000) {
    return '${(bytes / (1000 * 1000)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1000) {
    return '${(bytes / 1000).toStringAsFixed(0)} KB';
  }
  return '$bytes B';
}

String formatInstallPhase(BuildContext context, InstallProgress? progress) {
  if (progress == null || progress.filesTotal == 0) {
    return context.l10n.enginePhasePreparing;
  }
  if (progress.phase == 'extract') {
    return context.l10n.enginePhaseExtract;
  }
  if (progress.phase == 'copy') {
    return context.l10n.enginePhaseCopy(
      progress.filesDone + 1 > progress.filesTotal
          ? progress.filesTotal
          : progress.filesDone + 1,
      progress.filesTotal,
    );
  }
  final name = progress.currentFile != null
      ? p.basename(progress.currentFile!.path)
      : '';
  final speed = progress.currentBytesPerSec > 0
      ? ' · ${formatInstallBytes(progress.currentBytesPerSec)}/s'
      : '';
  return '${formatInstallBytes(progress.bytesDone)} / ${formatInstallBytes(progress.bytesTotal)}$speed'
      '${name.isNotEmpty ? '  ($name)' : ''}';
}

/// 首次启动自动下载运行时与模型的进度引导卡片（支持切到后台继续下载、断网重试与本地离线包兜底）。
class EngineSetupOverlay extends ConsumerWidget {
  const EngineSetupOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final install = ref.watch(engineInstallProvider);
    final show = !install.overlayDismissed &&
        (install.status == EngineInstallStatus.running ||
            install.status == EngineInstallStatus.failed);
    if (!show) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final notifier = ref.read(engineInstallProvider.notifier);
    final isFailed = install.status == EngineInstallStatus.failed;
    final progress = install.progress;
    final fraction = progress != null && progress.bytesTotal > 0
        ? progress.overallFraction
        : null;

    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.68),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Material(
              color: cs.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: cs.outlineVariant),
              ),
              elevation: 16,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: (isFailed ? cs.error : cs.primary)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isFailed
                                ? Icons.cloud_off_rounded
                                : Icons.downloading_rounded,
                            color: isFailed ? cs.error : cs.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            isFailed
                                ? context.l10n.engineSetupFailedTitle
                                : context.l10n.engineSetupTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (fraction != null && !isFailed)
                          Text(
                            '${(fraction * 100).toStringAsFixed(0)}%',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: cs.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.l10n.engineSetupSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
                    ),
                    const SizedBox(height: 18),
                    if (!isFailed) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress?.phase == 'extract' ? null : fraction,
                          minHeight: 6,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        formatInstallPhase(context, progress),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurface,
                        ),
                      ),
                    ] else ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.errorContainer.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          install.error ?? context.l10n.engineFailHint,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: isFailed
                              ? notifier.installFromLocalPackage
                              : notifier.dismissOverlay,
                          child: Text(
                            isFailed
                                ? context.l10n.engineImportOffline
                                : context.l10n.engineRunInBackground,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isFailed) ...[
                          TextButton(
                            onPressed: notifier.dismissOverlay,
                            child: Text(context.l10n.cancel),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: notifier.installOnline,
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: Text(context.l10n.retry),
                          ),
                        ] else ...[
                          OutlinedButton(
                            onPressed: notifier.installFromLocalPackage,
                            child: Text(context.l10n.engineImportOffline),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
