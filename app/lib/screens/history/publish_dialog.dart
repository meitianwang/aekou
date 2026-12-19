import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/l10n.dart';
import '../../services/history_db.dart';
import '../../services/providers.dart';

/// Dialog for publishing a history item as a work.
/// Returns the work ID if published successfully, null if cancelled.
class PublishDialog extends ConsumerStatefulWidget {
  final HistoryItem item;
  const PublishDialog({super.key, required this.item});

  @override
  ConsumerState<PublishDialog> createState() => _PublishDialogState();
}

class _PublishDialogState extends ConsumerState<PublishDialog> {
  late final TextEditingController _titleCtrl;
  bool _publishing = false;
  String? _error;
  String? _instrumentalPath;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(
      text: '${widget.item.sourceName} → ${widget.item.targetName}',
    );
    _loadInstrumental();
  }

  Future<void> _loadInstrumental() async {
    // Check if instrumental is saved with this history item
    String? path = widget.item.instrumentalPath;
    path ??= await ref
        .read(historyDbProvider)
        .getInstrumentalPath(widget.item.id);
    if (mounted) {
      setState(() => _instrumentalPath = path);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;

    setState(() {
      _publishing = true;
      _error = null;
    });

    try {
      final api = ref.read(portalApiProvider);
      final wavPath = await ref
          .read(historyDbProvider)
          .getWavPath(widget.item.id);

      final result = await api.publishWork(
        title: title,
        sourceName: widget.item.sourceName,
        targetName: widget.item.targetName,
        vocalsFilePath: wavPath,
        instrumentalFilePath: _instrumentalPath,
      );

      final workId = result['work']?['id'] as String?;
      if (workId != null) {
        // Update history item with published work ID
        await ref
            .read(historyDbProvider)
            .updateItem(widget.item.copyWith(publishedWorkId: workId));
      }

      if (mounted) {
        Navigator.pop(context, workId);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _publishing = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(context.l10n.publishWork),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: context.l10n.workTitle,
                border: const OutlineInputBorder(),
              ),
              enabled: !_publishing,
            ),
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
      actions: [
        TextButton(
          onPressed: _publishing ? null : () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: _publishing ? null : _publish,
          child: _publishing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(context.l10n.publish),
        ),
      ],
    );
  }
}
