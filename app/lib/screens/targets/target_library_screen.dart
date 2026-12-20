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
  final List<TargetUploadEntry> items;
  final bool separate;
  final String separationModel;
  final String postprocess;

  const TargetUploadRequest({
    required this.items,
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
    if (request == null || request.items.isEmpty) return;

    final notifier = ref.read(targetLibraryProvider.notifier);
    if (request.separate) {
      notifier.enqueueSeparations(
        request.items,
        separationModel: request.separationModel,
        postprocess: request.postprocess,
      );
      if (!context.mounted) return;
      if (request.items.length > 1) {
        ref.read(appToastProvider.notifier).state = (
          title: context.l10n.targetQueuedMultiple(request.items.length),
          subtitle: request.items.map((e) => e.name).take(2).join('、'),
          isSuccess: true,
        );
      }
      return;
    }

    final result = await notifier.addDirectFiles(request.items);
    if (!context.mounted) return;
    final okCount = result.added.length;
    final failCount = result.failedNames.length;
    if (okCount == 1 && failCount == 0) {
      ref.read(appToastProvider.notifier).state = (
        title: context.l10n.targetAdded,
        subtitle: result.added.first.name,
        isSuccess: true,
      );
    } else if (okCount > 1 && failCount == 0) {
      ref.read(appToastProvider.notifier).state = (
        title: context.l10n.targetAddedMultiple(okCount),
        subtitle: result.added.map((e) => e.name).take(2).join('、'),
        isSuccess: true,
      );
    } else if (okCount > 0 && failCount > 0) {
      ref.read(appToastProvider.notifier).state = (
        title: context.l10n.targetPartialAddFailed(okCount, failCount),
        subtitle: result.failedNames.take(2).join('、'),
        isSuccess: false,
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
                  onPressed: () => _addTarget(context, ref),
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
                        state.pendingCount > 0
                            ? '${state.progressMessage ?? context.l10n.targetProcessing}${context.l10n.targetQueueRemaining(state.pendingCount)}'
                            : (state.progressMessage ??
                                  context.l10n.targetProcessing),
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

typedef PickedTargetFile = ({String path, String name});

class TargetUploadDialog extends StatefulWidget {
  final Future<List<PickedTargetFile>?> Function()? onPickFiles;

  const TargetUploadDialog({super.key, this.onPickFiles});

  @override
  State<TargetUploadDialog> createState() => _TargetUploadDialogState();
}

class _TargetUploadDialogState extends State<TargetUploadDialog> {
  final _nameController = TextEditingController();
  final List<PickedTargetFile> _files = [];
  String? _lastAutoName;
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

  String _defaultSongName(String fileName) {
    final base = p.basenameWithoutExtension(fileName).trim();
    return base.isEmpty ? fileName.trim() : base;
  }

  void _syncSingleNameField() {
    final current = _nameController.text.trim();
    if (_files.length == 1) {
      final defaultName = _defaultSongName(_files.single.name);
      if (current.isEmpty || current == _lastAutoName) {
        _nameController.text = defaultName;
        _lastAutoName = defaultName;
      }
    } else if (_files.isEmpty && current == _lastAutoName) {
      _nameController.clear();
      _lastAutoName = null;
    }
  }

  Future<void> _pickFile() async {
    setState(() => _picking = true);
    try {
      final List<PickedTargetFile> picked;
      if (widget.onPickFiles != null) {
        picked = await widget.onPickFiles!() ?? const [];
      } else {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg', 'wma'],
          allowMultiple: true,
        );
        picked = (result?.files ?? const [])
            .where((f) => f.path != null)
            .map((f) => (path: f.path!, name: f.name))
            .toList();
      }
      if (picked.isEmpty) return;

      final existingPaths = _files.map((f) => f.path).toSet();
      final added = <PickedTargetFile>[];
      for (final file in picked) {
        if (existingPaths.add(file.path)) {
          added.add(file);
        }
      }
      if (added.isEmpty) return;

      setState(() {
        _files.addAll(added);
        _error = null;
        _syncSingleNameField();
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _removeFileAt(int index) {
    setState(() {
      _files.removeAt(index);
      _error = null;
      _syncSingleNameField();
    });
  }

  void _clearFiles() {
    setState(() {
      _files.clear();
      _error = null;
      _syncSingleNameField();
    });
  }

  void _save() {
    if (_files.isEmpty) {
      setState(() => _error = context.l10n.targetFilesRequired);
      return;
    }

    final List<TargetUploadEntry> items;
    if (_files.length == 1) {
      final name = _nameController.text.trim();
      if (name.isEmpty) {
        setState(() => _error = context.l10n.targetUploadRequired);
        return;
      }
      items = [TargetUploadEntry(name: name, filePath: _files.single.path)];
    } else {
      items = _files
          .map(
            (f) => TargetUploadEntry(
              name: _defaultSongName(f.name),
              filePath: f.path,
            ),
          )
          .toList();
    }

    final (model, postprocess) = switch (_preset) {
      'high' => ('model_bs_roformer_ep_368_sdr_12.9628.ckpt', ''),
      'raw' => ('UVR-MDX-NET-Inst_HQ_3.onnx', ''),
      _ => ('UVR-MDX-NET-Inst_HQ_3.onnx', 'both'),
    };
    Navigator.of(context).pop(
      TargetUploadRequest(
        items: items,
        separate: _separate,
        separationModel: model,
        postprocess: postprocess,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMultiple = _files.length > 1;
    final saveLabel = isMultiple
        ? (_separate
              ? context.l10n.targetQueueCount(_files.length)
              : context.l10n.targetSaveCount(_files.length))
        : context.l10n.save;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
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
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                      if (!isMultiple) ...[
                        TextField(
                          controller: _nameController,
                          decoration: InputDecoration(
                            labelText: context.l10n.targetName,
                            hintText: context.l10n.targetNameHint,
                          ),
                          enabled: !_picking,
                        ),
                        const SizedBox(height: 16),
                      ],
                      OutlinedButton.icon(
                        onPressed: _picking ? null : _pickFile,
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: Text(
                          _files.isEmpty
                              ? context.l10n.targetUpload
                              : context.l10n.targetUploadMore,
                        ),
                      ),
                      if (_files.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        if (isMultiple)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    context.l10n.targetFilesSelected(
                                      _files.length,
                                    ),
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _picking ? null : _clearFiles,
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                  child: Text(context.l10n.targetClearSelection),
                                ),
                              ],
                            ),
                          ),
                        Container(
                          constraints: const BoxConstraints(maxHeight: 180),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: _files.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.35),
                            ),
                            itemBuilder: (_, index) {
                              final file = _files[index];
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.audio_file_outlined,
                                      size: 16,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        isMultiple
                                            ? _defaultSongName(file.name)
                                            : file.name,
                                        style: theme.textTheme.bodySmall,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(
                                        minWidth: 28,
                                        minHeight: 28,
                                      ),
                                      padding: EdgeInsets.zero,
                                      onPressed: _picking
                                          ? null
                                          : () => _removeFileAt(index),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        if (isMultiple) ...[
                          const SizedBox(height: 6),
                          Text(
                            context.l10n.targetMultiNameHint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _separate,
                        onChanged: _picking
                            ? null
                            : (value) =>
                                  setState(() => _separate = value ?? false),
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
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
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
                    child: Text(saveLabel),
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
