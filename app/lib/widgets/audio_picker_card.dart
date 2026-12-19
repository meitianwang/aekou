import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../config/l10n.dart';

class AudioPickerCard extends StatelessWidget {
  final String label;
  final String description;
  final String? selectedFileName;
  final ValueChanged<PlatformFile> onFilePicked;
  final VoidCallback? onClear;
  final VoidCallback? onFromLibrary;
  final VoidCallback? onFromTargets;
  final VoidCallback? onFromDouyin;
  final bool? enhancementEnabled;
  final ValueChanged<bool>? onEnhancementChanged;

  const AudioPickerCard({
    super.key,
    required this.label,
    required this.description,
    this.selectedFileName,
    required this.onFilePicked,
    this.onClear,
    this.onFromLibrary,
    this.onFromTargets,
    this.onFromDouyin,
    this.enhancementEnabled,
    this.onEnhancementChanged,
  });

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg', 'wma'],
      allowMultiple: false,
    );
    if (result != null && result.files.isNotEmpty) {
      onFilePicked(result.files.first);
    }
  }

  void _showSourcePicker(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(ctx.l10n.chooseSource),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.of(ctx).pop();
              _pickFile();
            },
            child: Row(
              children: [
                const Icon(Icons.upload_file_rounded, size: 20),
                const SizedBox(width: 12),
                Text(ctx.l10n.uploadFromLocal),
              ],
            ),
          ),
          if (onFromLibrary != null)
            SimpleDialogOption(
              onPressed: () {
                final fromLib = onFromLibrary;
                Navigator.of(ctx).pop();
                fromLib?.call();
              },
              child: Row(
                children: [
                  const Icon(Icons.library_music_rounded, size: 20),
                  const SizedBox(width: 12),
                  Text(ctx.l10n.chooseFromLibrary),
                ],
              ),
            ),
          if (onFromTargets != null)
            SimpleDialogOption(
              onPressed: () {
                final fromTargets = onFromTargets;
                Navigator.of(ctx).pop();
                fromTargets?.call();
              },
              child: Row(
                children: [
                  const Icon(Icons.queue_music_rounded, size: 20),
                  const SizedBox(width: 12),
                  Text(ctx.l10n.chooseFromTargets),
                ],
              ),
            ),
          if (onFromDouyin != null)
            SimpleDialogOption(
              onPressed: () {
                final fromDouyin = onFromDouyin;
                Navigator.of(ctx).pop();
                fromDouyin?.call();
              },
              child: Row(
                children: [
                  const Icon(Icons.link_rounded, size: 20),
                  const SizedBox(width: 12),
                  Text(ctx.l10n.fromDouyin),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasFile = selectedFileName != null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap:
            (onFromLibrary != null ||
                onFromTargets != null ||
                onFromDouyin != null)
            ? () => _showSourcePicker(context)
            : _pickFile,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            color: hasFile
                ? theme.colorScheme.primary.withValues(alpha: 0.05)
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: hasFile
                  ? theme.colorScheme.primary.withValues(alpha: 0.3)
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: hasFile
                      ? theme.colorScheme.primary.withValues(alpha: 0.1)
                      : theme.colorScheme.onSurface.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  hasFile
                      ? Icons.music_note_rounded
                      : Icons.upload_file_rounded,
                  size: 22,
                  color: hasFile
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasFile ? selectedFileName! : description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hasFile
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (enhancementEnabled != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 8),
                    Checkbox(
                      value: enhancementEnabled,
                      onChanged: onEnhancementChanged == null
                          ? null
                          : (v) => onEnhancementChanged!(v ?? false),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      context.l10n.audioEnhance,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: enhancementEnabled!
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              if (hasFile && onClear != null)
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: onClear,
                  style: IconButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurfaceVariant,
                    hoverColor: theme.colorScheme.error.withValues(alpha: 0.1),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
