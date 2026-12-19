import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import '../../config/l10n.dart';
import '../../models/convert_notifier.dart';
import '../../models/target_library_notifier.dart';
import '../../services/providers.dart';
import '../../services/target_db.dart';
import '../../services/model_installer.dart';

class TargetUploadRequest {
  final String name;
  final String filePath;
  final bool separate;
  final String separationModel;
  final String postprocess;

  const TargetUploadRequest({
    required this.name,
    required this.filePath,
    required this.separate,
    required this.separationModel,
    required this.postprocess,
  });
}

class TargetLibraryScreen extends ConsumerWidget {
  const TargetLibraryScreen({super.key});

  Future<void> _addTarget(BuildContext context, WidgetRef ref) async {
    final request = await showDialog<TargetUploadRequest>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const TargetUploadDialog(),
    );
    if (request == null) return;

    final item = await ref
        .read(targetLibraryProvider.notifier)
        .addFromFile(
          request.filePath,
          request.name,
          separate: request.separate,
          separationModel: request.separationModel,
          postprocess: request.postprocess,
        );
    if (!context.mounted) return;
    // 分离任务完成后由全局处理队列监听统一弹 Toast，避免重复提示且支持切走后后台提示。
    if (item != null && !request.separate) {
      ref.read(appToastProvider.notifier).state = (
        title: context.l10n.targetAdded,
        subtitle: item.name,
        isSuccess: true,
      );
    }
  }

  Future<void> _useTarget(
    BuildContext context,
    WidgetRef ref,
    TargetItem item,
  ) async {
    final path = await ref.read(targetDbProvider).getVocalsPath(item);
    final instrumentalPath = await ref
        .read(targetDbProvider)
        .getInstrumentalPath(item);
    if (!context.mounted) return;
    final notifier = ref.read(convertProvider.notifier);
    notifier.setMelody(
      path,
      item.name,
      instrumentalPath: instrumentalPath,
    );
    notifier.updateSepSettings(
      ref.read(convertProvider).sepSettings.copyWith(targetEnabled: false),
    );
    context.go('/studio');
  }

  Future<void> _deleteTarget(
    BuildContext context,
    WidgetRef ref,
    TargetItem item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.deleteTarget),
        content: Text(ctx.l10n.deleteTargetMsg(item.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(ctx.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: Text(ctx.l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(targetLibraryProvider.notifier).remove(item.id);
    }
  }

  Future<void> _renameTarget(
    BuildContext context,
    WidgetRef ref,
    TargetItem item,
  ) async {
    final controller = TextEditingController(text: item.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.rename),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: ctx.l10n.targetName,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(ctx.l10n.save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    await ref.read(targetLibraryProvider.notifier).rename(item.id, name);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(targetLibraryProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.targetLibrary,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.targetLibraryHint,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: state.isProcessing
                      ? null
                      : () => _addTarget(context, ref),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.l10n.addTarget),
                ),
              ],
            ),
          ),
          if (state.isProcessing)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.processingName ?? context.l10n.targetUpload,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                      const SizedBox(height: 6),
                      Text(
                        state.progressMessage ?? context.l10n.targetProcessing,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (state.errorMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Material(
                color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    state.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: state.isLoading && state.items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : state.items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.queue_music_rounded,
                            size: 48,
                            color: theme.colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            context.l10n.noTargets,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            context.l10n.noTargetsHint,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    itemCount: state.items.length,
                    itemBuilder: (context, index) {
                      final item = state.items[index];
                      return _TargetCard(
                        item: item,
                        onUse: () => _useTarget(context, ref, item),
                        onRename: () => _renameTarget(context, ref, item),
                        onDelete: () => _deleteTarget(context, ref, item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _TargetCard extends ConsumerStatefulWidget {
  final TargetItem item;
  final VoidCallback onUse;
  final VoidCallback onDelete;
  final VoidCallback onRename;

  const _TargetCard({
    required this.item,
    required this.onUse,
    required this.onDelete,
    required this.onRename,
  });

  @override
  ConsumerState<_TargetCard> createState() => _TargetCardState();
}

class _TargetCardState extends ConsumerState<_TargetCard> {
  AudioPlayer? _player;
  StreamSubscription? _playerStateSub;
  String? _loadedStem;
  String? _loadingStem;
  String? _playingStem;

  @override
  void dispose() {
    _playerStateSub?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_TargetCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      _player?.stop();
      _loadedStem = null;
      _loadingStem = null;
      _playingStem = null;
    }
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final player = _player = AudioPlayer();
    _playerStateSub = player.playerStateStream.listen((state) {
      if (!mounted) return;
      setState(() {
        _playingStem = state.playing ? _loadedStem : null;
        if (state.processingState == ProcessingState.completed) {
          _playingStem = null;
          player.seek(Duration.zero);
        }
      });
    });
    return player;
  }

  Future<void> _togglePreview(String stem) async {
    if (_loadingStem != null) return;
    final player = _player;
    if (_playingStem == stem && player != null) {
      await player.pause();
      return;
    }
    if (_loadedStem != stem) {
      setState(() => _loadingStem = stem);
      try {
        final path = stem == 'instrumental'
            ? await ref
                  .read(targetDbProvider)
                  .getInstrumentalPath(widget.item)
            : await ref.read(targetDbProvider).getVocalsPath(widget.item);
        if (path == null) {
          if (mounted) setState(() => _loadingStem = null);
          return;
        }
        final p = _ensurePlayer();
        await p.stop();
        await p.setFilePath(path);
        _loadedStem = stem;
        _playingStem = null;
      } catch (e) {
        debugPrint('[_TargetCard] Preview error: $e');
        if (mounted) setState(() => _loadingStem = null);
        return;
      }
      if (mounted) setState(() => _loadingStem = null);
    }
    await _player?.play();
  }

  Widget _stemButton({
    required String stem,
    required bool available,
    required String tooltip,
  }) {
    if (_loadingStem == stem) {
      return const SizedBox(
        width: 36,
        height: 36,
        child: Padding(
          padding: EdgeInsets.all(8),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final theme = Theme.of(context);
    final playing = _playingStem == stem;
    return IconButton(
      icon: Icon(
        playing ? Icons.pause_circle_outline : Icons.play_circle_outline,
        size: 20,
        color: available
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
      ),
      onPressed: available && _loadingStem == null
          ? () => _togglePreview(stem)
          : null,
      tooltip: tooltip,
    );
  }

  String _date(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${pad(date.month)}-${pad(date.day)} ${pad(date.hour)}:${pad(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasInstrumental = widget.item.instrumentalFile != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.queue_music_rounded,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.item.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasInstrumental
                        ? context.l10n.targetVocalsAndInstrumental
                        : context.l10n.targetVocals,
                    style: theme.textTheme.labelSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(_date(widget.item.addedAt), style: theme.textTheme.labelSmall),
                ],
              ),
            ),
            IconButton(
              tooltip: context.l10n.useTarget,
              icon: Icon(
                Icons.tune_rounded,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              onPressed: widget.onUse,
            ),
            _stemButton(
              stem: 'vocals',
              available: true,
              tooltip: context.l10n.previewVocals,
            ),
            _stemButton(
              stem: 'instrumental',
              available: hasInstrumental,
              tooltip: context.l10n.previewInstrumental,
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: widget.onRename,
              tooltip: context.l10n.rename,
            ),
            IconButton(
              tooltip: context.l10n.delete,
              icon: Icon(
                Icons.delete_outline,
                size: 18,
                color: theme.colorScheme.error,
              ),
              onPressed: widget.onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class TargetUploadDialog extends StatefulWidget {
  const TargetUploadDialog({super.key});

  @override
  State<TargetUploadDialog> createState() => _TargetUploadDialogState();
}

class _TargetUploadDialogState extends State<TargetUploadDialog> {
  final _nameController = TextEditingController();
  String? _filePath;
  String? _fileName;
  String? _error;
  bool _picking = false;
  bool _separate = false;
  String _preset = 'standard';
  bool _hasHighQuality = false;

  @override
  void initState() {
    super.initState();
    final modelDir = ModelInstaller.defaultInstallDir();
    _hasHighQuality = File(
      p.join(
        modelDir,
        'uvr5_models',
        'model_bs_roformer_ep_368_sdr_12.9628.ckpt',
      ),
    ).existsSync();
    _preset = _hasHighQuality ? 'high' : 'standard';
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg', 'wma'],
        allowMultiple: false,
      );
      final file = result?.files.single;
      if (file?.path == null) return;
      setState(() {
        _filePath = file!.path;
        _fileName = file.name;
        _error = null;
        if (_nameController.text.trim().isEmpty) {
          _nameController.text = p.basenameWithoutExtension(file.name);
        }
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty || _filePath == null) {
      setState(() => _error = context.l10n.targetUploadRequired);
      return;
    }
    final (model, postprocess) = switch (_preset) {
      'high' => ('model_bs_roformer_ep_368_sdr_12.9628.ckpt', ''),
      'raw' => ('UVR-MDX-NET-Inst_HQ_3.onnx', ''),
      _ => ('UVR-MDX-NET-Inst_HQ_3.onnx', 'both'),
    };
    Navigator.of(context).pop(
      TargetUploadRequest(
        name: name,
        filePath: _filePath!,
        separate: _separate,
        separationModel: model,
        postprocess: postprocess,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l10n.addTarget,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.3,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      color: theme.colorScheme.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.l10n.targetUploadTip,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: context.l10n.targetName,
                  hintText: context.l10n.targetNameHint,
                ),
                enabled: !_picking,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _picking ? null : _pickFile,
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: Text(
                  _fileName == null
                      ? context.l10n.targetUpload
                      : context.l10n.fileSelected(_fileName!),
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _separate,
                onChanged: _picking
                    ? null
                    : (value) => setState(() => _separate = value ?? false),
                title: Text(context.l10n.targetSeparate),
                subtitle: Text(
                  context.l10n.targetSeparateHint,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (_separate) ...[
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  initialValue: _preset,
                  decoration: InputDecoration(
                    labelText: context.l10n.separationMode,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'standard',
                      child: Text(context.l10n.separationStandard),
                    ),
                    if (_hasHighQuality)
                      DropdownMenuItem(
                        value: 'high',
                        child: Text(context.l10n.separationHighQuality),
                      ),
                    DropdownMenuItem(
                      value: 'raw',
                      child: Text(context.l10n.separationRaw),
                    ),
                  ],
                  onChanged: _picking
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _preset = value);
                          }
                        },
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.l10n.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _save,
                    child: Text(context.l10n.save),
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
