import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/l10n.dart';
import '../../models/convert_state.dart';
import '../../models/convert_notifier.dart';
import '../../models/timbre_library_notifier.dart';
import '../../models/target_library_notifier.dart';
import '../../services/providers.dart';
import '../../services/timbre_db.dart';
import '../../services/target_db.dart';
import '../../widgets/audio_picker_card.dart';
import '../../widgets/douyin_link_dialog.dart';
import '../../widgets/parameter_panel.dart';

class InputSection extends ConsumerWidget {
  const InputSection({super.key});

  Future<void> _pickFromLibrary(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<TimbreItem>(
      context: context,
      builder: (ctx) => const _TimbrePickerDialog(),
    );
    if (result == null) return;
    final path = await ref.read(timbreDbProvider).getFilePath(result);
    if (!context.mounted) return;
    ref.read(convertProvider.notifier).setOriginalTrack(path, result.name);
  }

  Future<void> _pickFromDouyin(BuildContext context, WidgetRef ref) async {
    final result = await DouyinLinkDialog.show(context);
    if (result == null) return;
    if (!context.mounted) return;
    ref
        .read(convertProvider.notifier)
        .setMelody(result.filePath, result.displayName);
  }

  Future<void> _pickFromTargets(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<TargetItem>(
      context: context,
      builder: (_) => const _TargetPickerDialog(),
    );
    if (result == null) return;
    final path = await ref.read(targetDbProvider).getVocalsPath(result);
    final instrumentalPath = await ref
        .read(targetDbProvider)
        .getInstrumentalPath(result);
    if (!context.mounted) return;
    final notifier = ref.read(convertProvider.notifier);
    notifier.setMelody(
      path,
      result.name,
      instrumentalPath: instrumentalPath,
    );
    notifier.updateSepSettings(
      ref.read(convertProvider).sepSettings.copyWith(targetEnabled: false),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(convertProvider);
    final notifier = ref.read(convertProvider.notifier);
    final isBusy =
        state.status == ConvertStatus.converting ||
        state.status == ConvertStatus.separating;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: AudioPickerCard(
                label: context.l10n.originalTrack,
                description: context.l10n.originalTrackDesc,
                selectedFileName: state.originalTrackName,
                onFilePicked: (file) {
                  if (file.path != null) {
                    notifier.setOriginalTrack(file.path!, file.name);
                  }
                },
                onClear: () => notifier.clearOriginalTrack(),
                onFromLibrary: isBusy
                    ? null
                    : () => _pickFromLibrary(context, ref),
                enhancementEnabled: state.sepSettings.sourceEnabled,
                onEnhancementChanged: !isBusy
                    ? (v) => notifier.updateSepSettings(
                        state.sepSettings.copyWith(sourceEnabled: v),
                      )
                    : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AudioPickerCard(
                label: context.l10n.targetMelody,
                description: context.l10n.targetMelodyDesc,
                selectedFileName: state.melodyName,
                onFilePicked: (file) {
                  if (file.path != null) {
                    notifier.setMelody(file.path!, file.name);
                  }
                },
                onClear: () => notifier.clearMelody(),
                onFromTargets: isBusy
                    ? null
                    : () => _pickFromTargets(context, ref),
                onFromDouyin: isBusy
                    ? null
                    : () => _pickFromDouyin(context, ref),
                enhancementEnabled: state.sepSettings.targetEnabled,
                onEnhancementChanged: !isBusy
                    ? (v) => notifier.updateSepSettings(
                        state.sepSettings.copyWith(targetEnabled: v),
                      )
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        ParameterPanel(
          params: state.params,
          onChanged: notifier.updateParams,
          enabled: !isBusy,
        ),
        if (state.targetInstrumentalPath != null ||
            state.sepSettings.targetEnabled) ...[
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: state.mergeWithInstrumental,
            onChanged: isBusy
                ? null
                : (value) => notifier.setMergeInstrumental(value ?? false),
            title: Text(context.l10n.mergeInstrumental),
            subtitle: Text(
              context.l10n.mergeInstrumentalHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}

class _TargetPickerDialog extends ConsumerWidget {
  const _TargetPickerDialog();

  String _formatDate(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${pad(date.month)}-${pad(date.day)} ${pad(date.hour)}:${pad(date.minute)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(targetLibraryProvider);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(context.l10n.chooseFromTargets),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: SizedBox(
        width: 360,
        height: 320,
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : state.items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    context.l10n.noTargetsHint,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              )
            : ListView.builder(
                itemCount: state.items.length,
                itemBuilder: (ctx, index) {
                  final item = state.items[index];
                  return ListTile(
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.queue_music_rounded,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    title: Text(item.name, style: theme.textTheme.bodyMedium),
                    subtitle: Text(
                      [
                        item.instrumentalFile == null
                            ? context.l10n.targetVocals
                            : context.l10n.targetVocalsAndInstrumental,
                        _formatDate(item.addedAt),
                      ].join(' · '),
                      style: theme.textTheme.labelSmall,
                    ),
                    onTap: () => Navigator.of(ctx).pop(item),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
      ],
    );
  }
}

class _TimbrePickerDialog extends ConsumerWidget {
  const _TimbrePickerDialog();

  String _formatDate(int timestamp) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libraryState = ref.watch(timbreLibraryProvider);
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(context.l10n.chooseVoice),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: SizedBox(
        width: 360,
        height: 300,
        child: libraryState.isLoading
            ? const Center(child: CircularProgressIndicator())
            : libraryState.items.isEmpty
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.library_music_outlined,
                    size: 40,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.l10n.noSavedVoices,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              )
            : ListView.builder(
                itemCount: libraryState.items.length,
                itemBuilder: (ctx, index) {
                  final item = libraryState.items[index];
                  return ListTile(
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.record_voice_over,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    title: Text(item.name, style: theme.textTheme.bodyMedium),
                    subtitle: Text(
                      [
                        if (item.tags.isNotEmpty) item.tags.join(' · '),
                        _formatDate(item.addedAt),
                      ].join('  '),
                      style: theme.textTheme.labelSmall,
                    ),
                    onTap: () => Navigator.of(ctx).pop(item),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
      ],
    );
  }
}
