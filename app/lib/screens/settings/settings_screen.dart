import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/l10n.dart';
import '../../models/engine_install_notifier.dart';
import '../../models/user_profile_notifier.dart';
import '../../services/engine_process.dart';
import '../../services/providers.dart';
import '../../widgets/engine_setup_overlay.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () {
                  if (GoRouter.of(context).canPop()) {
                    GoRouter.of(context).pop();
                  } else {
                    context.go('/works');
                  }
                },
              ),
              const SizedBox(width: 4),
              Text(
                context.l10n.settings,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(context.l10n.language, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'zh', label: Text(context.l10n.chinese)),
                ButtonSegment(value: 'en', label: Text(context.l10n.english)),
              ],
              selected: {ref.watch(appLocaleProvider).languageCode},
              onSelectionChanged: (selection) => ref
                  .read(appLocaleProvider.notifier)
                  .state = Locale(selection.first),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            context.l10n.tunerNameSectionTitle,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.tunerNameSectionDesc,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          const _TunerNameCard(),
          const SizedBox(height: 32),
          Text(
            context.l10n.engineSectionTitle,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.engineSectionDesc,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          const _EngineResourceCard(),
        ],
      ),
    );
  }
}

class _TunerNameCard extends ConsumerStatefulWidget {
  const _TunerNameCard();

  @override
  ConsumerState<_TunerNameCard> createState() => _TunerNameCardState();
}

class _TunerNameCardState extends ConsumerState<_TunerNameCard> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(tunerNameProvider));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref.read(tunerNameProvider.notifier).setName(_controller.text);
    if (!mounted) return;
    _controller.text = ref.read(tunerNameProvider);
    ref.read(appToastProvider.notifier).state = (
      title: context.l10n.tunerNameSaved,
      subtitle: '',
      isSuccess: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ref.listen<String>(tunerNameProvider, (prev, next) {
      if (_controller.text.trim() != next && !_focusNode.hasFocus) {
        _controller.text = next;
      }
    });

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    hintText: context.l10n.tunerNameHint,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _save,
                child: Text(context.l10n.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EngineResourceCard extends ConsumerWidget {
  const _EngineResourceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final mgr = ref.watch(engineProcessProvider);
    final install = ref.watch(engineInstallProvider);
    final notifier = ref.read(engineInstallProvider.notifier);

    final installing = install.status == EngineInstallStatus.running;
    final starting = mgr.state == EngineProcessState.starting;
    final ready = mgr.state == EngineProcessState.running ||
        mgr.state == EngineProcessState.external;

    final (IconData icon, Color color, String label) = installing
        ? (
            Icons.downloading_rounded,
            cs.primary,
            formatInstallPhase(context, install.progress),
          )
        : starting
            ? (
                Icons.hourglass_top_rounded,
                cs.tertiary,
                context.l10n.engineStateStarting,
              )
            : ready
                ? (
                    Icons.check_circle_rounded,
                    cs.primary,
                    context.l10n.engineStateReady,
                  )
                : (
                    Icons.warning_amber_rounded,
                    cs.error,
                    context.l10n.engineStateMissing,
                  );

    final progress = install.progress;
    final fraction = progress != null && progress.bytesTotal > 0
        ? progress.overallFraction
        : null;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: ready ? cs.onSurface : color,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (installing && fraction != null)
                    Text(
                      '${(fraction * 100).toStringAsFixed(0)}%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              if (installing) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress?.phase == 'extract' ? null : fraction,
                    minHeight: 5,
                  ),
                ),
              ],
              if (!installing &&
                  install.status == EngineInstallStatus.failed &&
                  install.error != null) ...[
                const SizedBox(height: 8),
                Text(
                  install.error!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: (installing || starting)
                        ? null
                        : notifier.installOnline,
                    icon: const Icon(Icons.cloud_download_outlined, size: 16),
                    label: Text(context.l10n.engineDownloadOnline),
                  ),
                  OutlinedButton.icon(
                    onPressed: (installing || starting)
                        ? null
                        : notifier.installFromLocalPackage,
                    icon: const Icon(Icons.folder_open_rounded, size: 16),
                    label: Text(context.l10n.engineImportOffline),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
