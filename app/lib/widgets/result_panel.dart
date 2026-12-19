import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import '../config/l10n.dart';
import '../services/providers.dart';

class ResultPanel extends ConsumerStatefulWidget {
  final String filePath;

  const ResultPanel({super.key, required this.filePath});

  @override
  ConsumerState<ResultPanel> createState() => _ResultPanelState();
}

class _ResultPanelState extends ConsumerState<ResultPanel> {
  final _player = AudioPlayer();
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  @override
  void didUpdateWidget(ResultPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filePath != widget.filePath) {
      _initPlayer();
    }
  }

  Future<void> _initPlayer() async {
    await _player.setFilePath(widget.filePath);
    _duration = _player.duration ?? Duration.zero;

    _player.positionStream.listen((pos) {
      if (mounted) setState(() => _position = pos);
    });
    _player.playerStateStream.listen((state) {
      if (mounted) {
        setState(() => _isPlaying = state.playing);
        if (state.processingState == ProcessingState.completed) {
          _player.seek(Duration.zero);
          _player.pause();
        }
      }
    });
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _saveAs() async {
    final now = DateTime.now();
    String pad(int n) => n.toString().padLeft(2, '0');
    final defaultName = 'aekou_${pad(now.month)}${pad(now.day)}_${pad(now.hour)}${pad(now.minute)}${pad(now.second)}.wav';

    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: context.l10n.saveAs,
      fileName: defaultName,
      type: FileType.custom,
      allowedExtensions: ['wav'],
    );

    if (outputPath == null) return;

    final dest = outputPath.endsWith('.wav') ? outputPath : '$outputPath.wav';
    await File(widget.filePath).copy(dest);

    if (mounted) {
      ref.read(appToastProvider.notifier).state = (
        title: context.l10n.savedTo(p.basename(dest)),
        subtitle: '',
        isSuccess: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(context.l10n.result, style: theme.textTheme.titleMedium),
                const Spacer(),
                IconButton(
                  onPressed: _saveAs,
                  icon: const Icon(Icons.save_alt),
                  tooltip: context.l10n.saveAs,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton.filled(
                  onPressed: () {
                    if (_isPlaying) {
                      _player.pause();
                    } else {
                      _player.play();
                    }
                  },
                  icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                ),
                const SizedBox(width: 8),
                Text(_formatDuration(_position),
                    style: theme.textTheme.bodySmall),
                Expanded(
                  child: Slider(
                    value: _duration.inMilliseconds > 0
                        ? _position.inMilliseconds
                            .clamp(0, _duration.inMilliseconds)
                            .toDouble()
                        : 0,
                    max: _duration.inMilliseconds > 0
                        ? _duration.inMilliseconds.toDouble()
                        : 1,
                    onChanged: (v) {
                      _player.seek(Duration(milliseconds: v.round()));
                    },
                  ),
                ),
                Text(_formatDuration(_duration),
                    style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
