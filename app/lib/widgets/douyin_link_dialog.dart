import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../config/l10n.dart';
import '../models/enhance_task_notifier.dart';
import '../models/enhance_task_state.dart';
import '../services/providers.dart';

class DouyinImportResult {
  final String filePath;
  final String displayName;
  const DouyinImportResult({required this.filePath, required this.displayName});
}

/// 从本机音视频文件提取音频，不访问分享链接或远程服务。
class DouyinLinkDialog extends ConsumerStatefulWidget {
  const DouyinLinkDialog({super.key});

  static Future<DouyinImportResult?> show(BuildContext context) {
    return showDialog<DouyinImportResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const DouyinLinkDialog(),
    );
  }

  @override
  ConsumerState<DouyinLinkDialog> createState() => _DouyinLinkDialogState();
}

class _DouyinLinkDialogState extends ConsumerState<DouyinLinkDialog> {
  String? _selectedPath;
  String? _selectedName;
  bool _isImporting = false;
  String _progressMessage = '';
  String? _errorMessage;

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg', 'mp4', 'mov', 'mkv'],
    );
    final file = result?.files.single;
    if (file?.path == null) return;
    setState(() {
      _selectedPath = file!.path;
      _selectedName = file.name;
      _errorMessage = null;
    });
  }

  Future<void> _startImport() async {
    final path = _selectedPath;
    if (path == null) return;
    final taskQueue = ref.read(enhanceTaskQueueProvider.notifier);
    final taskId = taskQueue.startExternalTask(
      name: _selectedName ?? p.basename(path),
      kind: EnhanceTaskKind.mediaExtract,
      progressMessage: context.l10n.progressExtractingAudio,
    );
    setState(() {
      _isImporting = true;
      _progressMessage = '';
      _errorMessage = null;
    });

    try {
      final api = ref.read(inferenceApiProvider);
      await for (final event in api.extractAudio(
        filePath: path,
        title: p.basenameWithoutExtension(path),
      )) {
        if (!mounted) {
          taskQueue.failExternalTask(taskId, null);
          return;
        }
        switch (event['type']) {
          case 'progress':
            final msg = sseProgressText(
                  context.l10n,
                  event['code'] as String?,
                ) ??
                (event['message'] as String? ?? '');
            if (msg.isNotEmpty) {
              taskQueue.updateTaskProgress(taskId, msg);
            }
            setState(() {
              _progressMessage = msg;
            });
          case 'done':
            final deliveredPath = event['path'] as String?;
            final String filePath;
            if (deliveredPath != null && await File(deliveredPath).exists()) {
              filePath = deliveredPath;
            } else {
              filePath = await _saveAudio(event['audio'] as String);
            }
            taskQueue.completeExternalTask(taskId);
            if (!mounted) return;
            Navigator.of(context).pop(DouyinImportResult(
              filePath: filePath,
              displayName: event['title'] as String? ?? _selectedName ?? 'Local audio',
            ));
            return;
          case 'error':
            final err = sseErrorText(
                  context.l10n,
                  event['code'] as String?,
                ) ??
                (event['message'] as String? ?? 'Unknown error');
            taskQueue.failExternalTask(taskId, err);
            setState(() {
              _isImporting = false;
              _errorMessage = err;
            });
            return;
        }
      }
      if (mounted && _isImporting) {
        final err = context.l10n.streamEndedUnexpectedly;
        taskQueue.failExternalTask(taskId, err);
        setState(() {
          _isImporting = false;
          _errorMessage = err;
        });
      }
    } catch (e) {
      final err = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      taskQueue.failExternalTask(taskId, err);
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _errorMessage = err;
      });
    }
  }

  Future<String> _saveAudio(String audioB64) async {
    final bytes = base64Decode(audioB64);
    final docs = await getApplicationDocumentsDirectory();
    final tempDir = Directory(p.join(docs.path, 'aekou_temp'));
    await tempDir.create(recursive: true);
    final filePath = p.join(
      tempDir.path,
      'local_${DateTime.now().millisecondsSinceEpoch}.wav',
    );
    await File(filePath).writeAsBytes(bytes);
    return filePath;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(context.l10n.douyinImportTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.l10n.localMediaImportHint, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _isImporting ? null : _pickFile,
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(context.l10n.uploadFromLocal),
            ),
            if (_selectedName != null) ...[
              const SizedBox(height: 12),
              Text(context.l10n.fileSelected(_selectedName!)),
            ],
            if (_isImporting && _progressMessage.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(_progressMessage, style: theme.textTheme.bodySmall),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton.icon(
          onPressed: _isImporting || _selectedPath == null ? null : _startImport,
          icon: const Icon(Icons.audio_file_rounded),
          label: Text(_isImporting ? context.l10n.importing : context.l10n.startImport),
        ),
      ],
    );
  }
}
