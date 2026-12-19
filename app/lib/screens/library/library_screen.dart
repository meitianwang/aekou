import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/l10n.dart';
import 'add_voice_dialog.dart';
import '../../models/timbre_library_notifier.dart';
import '../../models/enhance_task_notifier.dart';
import '../../models/convert_notifier.dart';
import '../../services/providers.dart';
import '../../services/timbre_db.dart';
import '../../widgets/timbre_card.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  Future<void> _addVoice(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AddVoiceDialog(),
    );
    if (result == null) return;

    final name = result['name'] as String;
    final path = result['path'] as String;
    final enhance = result['enhance'] as bool;
    final tags = (result['tags'] as List).cast<String>();

    if (enhance) {
      ref
          .read(enhanceTaskQueueProvider.notifier)
          .enqueue(name: name, audioPath: path, tags: tags);
      return;
    }

    // Non-enhance: ask user whether the audio is pure vocal
    bool isPureVocal = false;
    if (context.mounted) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.l10n.audioTypeConfirmTitle),
          content: Text(ctx.l10n.audioTypeConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(ctx.l10n.hasAccompaniment),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(ctx.l10n.isPureVocalChoice),
            ),
          ],
        ),
      );
      isPureVocal = confirmed ?? false;
    }

    try {
      await ref
          .read(timbreLibraryProvider.notifier)
          .addFromFile(path, name, tags: tags, isPureVocal: isPureVocal);
      ref.read(appToastProvider.notifier).state = (
        title: context.mounted ? context.l10n.voiceAdded : '',
        subtitle: name,
        isSuccess: true,
      );
    } catch (e, st) {
      debugPrint('[Library] Error adding voice: $e\n$st');
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(ctx.l10n.error),
            content: Text(
              e is AudioFileMissingException
                  ? ctx.l10n.audioFileMissing(e.path)
                  : ctx.l10n.addVoiceFailed(e.toString()),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(ctx.l10n.ok),
              ),
            ],
          ),
        );
      }
    }
  }

  Future<String?> _showNameDialog(BuildContext context, String defaultName) {
    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _NameVoiceDialog(defaultName: defaultName),
    );
  }

  void _selectTimbre(
    BuildContext context,
    WidgetRef ref,
    TimbreItem item,
  ) async {
    final filePath = await ref.read(timbreDbProvider).getFilePath(item);
    if (!context.mounted) return;
    final notifier = ref.read(convertProvider.notifier);
    notifier.setOriginalTrack(filePath, item.name);
    // Pure vocal → no need to extract vocals before converting
    final currentSep = ref.read(convertProvider).sepSettings;
    notifier.updateSepSettings(
      currentSep.copyWith(sourceEnabled: !item.isPureVocal),
    );
    context.go('/studio');
  }

  Future<void> _deleteTimbre(
    BuildContext context,
    WidgetRef ref,
    TimbreItem item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.deleteVoice),
        content: Text(context.l10n.deleteVoiceMsg(item.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(timbreLibraryProvider.notifier).remove(item.id);
    }
  }

  Future<void> _renameTimbre(
    BuildContext context,
    WidgetRef ref,
    TimbreItem item,
  ) async {
    final newName = await _showNameDialog(context, item.name);
    if (newName == null ||
        newName.trim().isEmpty ||
        newName.trim() == item.name) {
      return;
    }
    await ref
        .read(timbreLibraryProvider.notifier)
        .rename(item.id, newName.trim());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(timbreLibraryProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Text(
              context.l10n.library,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: state.isLoading
                ? const Center(child: CircularProgressIndicator())
                : state.items.isEmpty
                ? _EmptyState(
                    theme: theme,
                    onAddVoice: () => _addVoice(context, ref),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: state.items.length,
                    itemBuilder: (context, index) {
                      final item = state.items[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TimbreCard(
                          item: item,
                          onTap: () => _selectTimbre(context, ref, item),
                          onDelete: () => _deleteTimbre(context, ref, item),
                          onRename: () => _renameTimbre(context, ref, item),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addVoice(context, ref),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _NameVoiceDialog extends StatefulWidget {
  final String defaultName;

  const _NameVoiceDialog({required this.defaultName});

  @override
  State<_NameVoiceDialog> createState() => _NameVoiceDialogState();
}

class _NameVoiceDialogState extends State<_NameVoiceDialog> {
  late final TextEditingController _controller;
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.defaultName);
    // macOS: 对话框弹出后需要手动请求焦点，否则 TextField 不响应键盘。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_focusNode.hasFocus) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.nameVoice),
      content: TextField(
        controller: _controller,
        focusNode: _focusNode,
        autofocus: true,
        decoration: InputDecoration(hintText: context.l10n.voiceName),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(context.l10n.save)),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final ThemeData theme;
  final VoidCallback onAddVoice;
  const _EmptyState({required this.theme, required this.onAddVoice});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.library_music_outlined,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Text(context.l10n.noSavedVoices, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(context.l10n.addVoiceHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onAddVoice,
            icon: const Icon(Icons.add),
            label: Text(context.l10n.addVoice),
          ),
        ],
      ),
    );
  }
}
