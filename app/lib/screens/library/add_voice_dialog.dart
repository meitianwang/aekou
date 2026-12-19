import 'dart:async';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../../config/l10n.dart';

class AddVoiceDialog extends StatefulWidget {
  const AddVoiceDialog({super.key});

  @override
  State<AddVoiceDialog> createState() => _AddVoiceDialogState();
}

class _AddVoiceDialogState extends State<AddVoiceDialog> {
  final _nameController = TextEditingController();
  bool _enhance = false;
  String? _selectedFilePath;
  String? _selectedFileName;
  final List<String> _selectedTags = [];

  AudioRecorder? _audioRecorder;
  bool _isRecording = false;
  int _recordDuration = 0;
  Timer? _timer;
  String? _errorMessage;

  // 稳定 tag id，存库用；展示时经 [tagLabel] 本地化。
  final List<String> _availableTags = ['high', 'low', 'mixed', 'male', 'female', 'child'];

  @override
  void initState() {
    super.initState();
    _audioRecorder = AudioRecorder();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _timer?.cancel();
    _audioRecorder?.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      // Close the dialog temporarily to avoid macOS sandbox issues with file picker
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg', 'wma'],
        allowMultiple: false,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.path != null) {
          setState(() {
            _selectedFilePath = file.path;
            _selectedFileName = file.name;
            _errorMessage = null;
            if (_nameController.text.isEmpty) {
              _nameController.text =
                  file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
            }
          });
        }
      }
    } catch (e) {
      setState(() {
        _errorMessage = context.l10n.pickFileFailed(e.toString());
      });
    }
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    try {
      final recorder = _audioRecorder;
      if (recorder == null) return;

      if (await recorder.hasPermission()) {
        final dir = await getApplicationDocumentsDirectory();
        final filePath = p.join(
            dir.path, 'rec_${DateTime.now().millisecondsSinceEpoch}.wav');

        await recorder.start(
          const RecordConfig(encoder: AudioEncoder.wav),
          path: filePath,
        );
        setState(() {
          _isRecording = true;
          _recordDuration = 0;
          _selectedFilePath = null;
          _selectedFileName = context.l10n.recording;
          _errorMessage = null;
        });

        _timer =
            Timer.periodic(const Duration(seconds: 1), (Timer t) async {
          if (!mounted) {
            t.cancel();
            return;
          }
          setState(() => _recordDuration++);
          if (_recordDuration >= 30) {
            await _stopRecording();
          }
        });
      } else {
        setState(() {
          _errorMessage = context.l10n.noMicPermission;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = context.l10n.recordFailed(e.toString());
      });
    }
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    try {
      final path = await _audioRecorder?.stop();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        if (path != null) {
          _selectedFilePath = path;
          _selectedFileName = context.l10n.recordedClip(_recordDuration);
          if (_nameController.text.isEmpty) {
            _nameController.text = context.l10n.myRecording;
          }
        } else {
          _selectedFileName = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _errorMessage = context.l10n.stopRecordFailed(e.toString());
      });
    }
  }

  void _onSave() {
    if (_nameController.text.trim().isEmpty) {
      setState(() => _errorMessage = context.l10n.enterVoiceName);
      return;
    }
    if (_selectedFilePath == null) {
      setState(() => _errorMessage = context.l10n.uploadOrRecordFirst);
      return;
    }
    Navigator.of(context).pop({
      'name': _nameController.text.trim(),
      'path': _selectedFilePath,
      'enhance': _enhance,
      'tags': List<String>.from(_selectedTags),
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Title
              Text(
                context.l10n.addVoice,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),

              // Scrollable content
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Tip
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer
                              .withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.lightbulb_outline_rounded,
                                color: theme.colorScheme.primary, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.l10n.addVoiceTipBody,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Name input
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: context.l10n.voiceName,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Audio source
                      Text(context.l10n.voiceSource,
                          style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isRecording ? null : _pickFile,
                              icon: const Icon(Icons.upload_file, size: 18),
                              label: Text(context.l10n.uploadAudio),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _toggleRecording,
                              icon: Icon(
                                  _isRecording ? Icons.stop : Icons.mic,
                                  size: 18),
                              label: Text(
                                _isRecording
                                    ? context.l10n.stopWithCountdown(30 - _recordDuration)
                                    : context.l10n.recordRealtime,
                                overflow: TextOverflow.ellipsis,
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: _isRecording
                                    ? theme.colorScheme.error
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_selectedFileName != null && !_isRecording) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(Icons.check_circle,
                                size: 16, color: theme.colorScheme.primary),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(context.l10n.fileSelected(_selectedFileName ?? ''),
                                  style: theme.textTheme.bodySmall),
                            ),
                          ],
                        ),
                      ],
                      if (_isRecording) ...[
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: _recordDuration / 30.0,
                          backgroundColor: theme.colorScheme.surfaceContainerHighest,
                          color: theme.colorScheme.error,
                        ),
                      ],

                      // Error message
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),

                      // Enhance checkbox
                      InkWell(
                        onTap: () =>
                            setState(() => _enhance = !_enhance),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Checkbox(
                                value: _enhance,
                                onChanged: (v) =>
                                    setState(() => _enhance = v ?? false),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(context.l10n.enhanceCheckboxTitle,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                                fontWeight:
                                                    FontWeight.w500)),
                                    Text(
                                      context.l10n.enhanceCheckboxDesc,
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: theme
                                            .colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Tags
                      Text(context.l10n.voiceTags,
                          style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: _availableTags.map((tag) {
                          final selected = _selectedTags.contains(tag);
                          return FilterChip(
                            label: Text(tagLabel(context, tag)),
                            selected: selected,
                            onSelected: (bool value) {
                              setState(() {
                                if (value) {
                                  _selectedTags.add(tag);
                                } else {
                                  _selectedTags.remove(tag);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.l10n.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _onSave,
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
