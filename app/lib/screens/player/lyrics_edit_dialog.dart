import 'package:flutter/material.dart';

import '../../config/l10n.dart';
import '../../services/lyrics_service.dart';

/// Opens the lyric correction dialog.
/// Returns the updated list of [LyricLine]s on save, or `null` on cancel.
Future<List<LyricLine>?> showLyricsEditDialog(
  BuildContext context, {
  required List<LyricLine> initialLines,
  required Duration Function() getCurrentPosition,
  ValueChanged<Duration>? onSeek,
  int? initialFocusIndex,
}) {
  return showDialog<List<LyricLine>>(
    context: context,
    builder: (_) => LyricsEditDialog(
      initialLines: initialLines,
      getCurrentPosition: getCurrentPosition,
      onSeek: onSeek,
      initialFocusIndex: initialFocusIndex,
    ),
  );
}

class _EditableLine {
  Duration startTime;
  final TextEditingController controller;
  final FocusNode focusNode;
  final GlobalKey key;

  _EditableLine({
    required this.startTime,
    required String text,
  }) : controller = TextEditingController(text: text),
       focusNode = FocusNode(),
       key = GlobalKey();

  void dispose() {
    controller.dispose();
    focusNode.dispose();
  }
}

/// Dialog supporting both line-by-line typo/timing correction and raw LRC editing.
class LyricsEditDialog extends StatefulWidget {
  final List<LyricLine> initialLines;
  final Duration Function() getCurrentPosition;
  final ValueChanged<Duration>? onSeek;
  final int? initialFocusIndex;

  const LyricsEditDialog({
    super.key,
    required this.initialLines,
    required this.getCurrentPosition,
    this.onSeek,
    this.initialFocusIndex,
  });

  @override
  State<LyricsEditDialog> createState() => _LyricsEditDialogState();
}

class _LyricsEditDialogState extends State<LyricsEditDialog> {
  final List<_EditableLine> _rows = [];
  final TextEditingController _rawController = TextEditingController();
  final ScrollController _listScrollController = ScrollController();

  bool _rawMode = false;
  String? _rawError;

  @override
  void initState() {
    super.initState();
    for (final line in widget.initialLines) {
      _rows.add(_EditableLine(startTime: line.startTime, text: line.text));
    }
    _syncRowsToRaw();

    final focusIdx = widget.initialFocusIndex;
    if (focusIdx != null && focusIdx >= 0 && focusIdx < _rows.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || focusIdx >= _rows.length) return;
        final row = _rows[focusIdx];
        final ctx = row.key.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.35,
            duration: Duration.zero,
          );
        }
        row.focusNode.requestFocus();
        row.controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: row.controller.text.length,
        );
      });
    }
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _rawController.dispose();
    _listScrollController.dispose();
    super.dispose();
  }

  List<LyricLine> _collectLinesFromRows() {
    final result = <LyricLine>[];
    for (final row in _rows) {
      final text = row.controller.text.trim();
      if (text.isEmpty) continue;
      result.add(
        LyricLine(
          text: text,
          startTime: row.startTime,
          endTime: row.startTime + const Duration(seconds: 4),
        ),
      );
    }
    return normalizeLyricLines(result);
  }

  void _syncRowsToRaw() {
    final buf = StringBuffer();
    for (final row in _rows) {
      final text = row.controller.text.trim();
      if (text.isEmpty) continue;
      buf.writeln('[${formatLrcTimestamp(row.startTime)}]$text');
    }
    _rawController.text = buf.toString();
    _rawError = null;
  }

  bool _syncRawToRows() {
    final raw = _rawController.text.trim();
    if (raw.isEmpty) {
      _replaceRows(const []);
      _rawError = null;
      return true;
    }

    final parsed = LrcCodec.parse(raw, defaultSource: LyricsSource.edited);
    if (parsed.lines.isEmpty) {
      setState(() => _rawError = context.l10n.lyricsRawInvalidFormat);
      return false;
    }
    _replaceRows(parsed.lines);
    _rawError = null;
    return true;
  }

  void _replaceRows(List<LyricLine> lines) {
    for (final row in _rows) {
      row.dispose();
    }
    _rows
      ..clear()
      ..addAll(
        lines.map((l) => _EditableLine(startTime: l.startTime, text: l.text)),
      );
  }

  void _switchMode(bool toRaw) {
    if (toRaw == _rawMode) return;
    if (toRaw) {
      _syncRowsToRaw();
      setState(() => _rawMode = true);
    } else {
      if (_syncRawToRows()) {
        setState(() => _rawMode = false);
      }
    }
  }

  void _shiftAll(int deltaMs) {
    setState(() {
      for (final row in _rows) {
        final nextMs = row.startTime.inMilliseconds + deltaMs;
        row.startTime = Duration(milliseconds: nextMs < 0 ? 0 : nextMs);
      }
    });
  }

  void _shiftRow(int index, int deltaMs) {
    setState(() {
      final row = _rows[index];
      final nextMs = row.startTime.inMilliseconds + deltaMs;
      row.startTime = Duration(milliseconds: nextMs < 0 ? 0 : nextMs);
    });
  }

  void _setRowToCurrentTime(int index) {
    final pos = widget.getCurrentPosition();
    setState(() {
      _rows[index].startTime = pos < Duration.zero ? Duration.zero : pos;
    });
  }

  void _addLine() {
    final now = widget.getCurrentPosition();
    final start = now < Duration.zero ? Duration.zero : now;
    final newRow = _EditableLine(startTime: start, text: '');
    setState(() {
      _rows.add(newRow);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = newRow.key.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.9,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
      newRow.focusNode.requestFocus();
    });
  }

  void _deleteRow(int index) {
    final removed = _rows.removeAt(index);
    removed.dispose();
    setState(() {});
  }

  void _save() {
    if (_rawMode) {
      if (!_syncRawToRows()) return;
    }
    Navigator.of(context).pop(_collectLinesFromRows());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Dialog(
      backgroundColor: theme.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Text(
                    l10n.lyricsEditTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  _ModeToggleChip(
                    label: l10n.lyricsEditModeLines,
                    selected: !_rawMode,
                    onTap: () => _switchMode(false),
                  ),
                  const SizedBox(width: 6),
                  _ModeToggleChip(
                    label: l10n.lyricsEditModeRaw,
                    selected: _rawMode,
                    onTap: () => _switchMode(true),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Toolbar for line mode
              if (!_rawMode) ...[
                Row(
                  children: [
                    Text(
                      l10n.lyricsShiftAll,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _MiniToolBtn(
                      label: '-0.5s',
                      onTap: _rows.isEmpty ? null : () => _shiftAll(-500),
                    ),
                    const SizedBox(width: 6),
                    _MiniToolBtn(
                      label: '+0.5s',
                      onTap: _rows.isEmpty ? null : () => _shiftAll(500),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _addLine,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: Text(l10n.lyricsAddLine),
                      style: TextButton.styleFrom(
                        foregroundColor: theme.colorScheme.primary,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              // Content area
              Expanded(
                child: _rawMode ? _buildRawEditor(theme) : _buildLineEditor(theme),
              ),
              const SizedBox(height: 14),
              // Footer buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(null),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                    ),
                    child: Text(l10n.save),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLineEditor(ThemeData theme) {
    if (_rows.isEmpty) {
      return Center(
        child: Text(
          context.l10n.lyricsEmptyEditorHint,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
          textAlign: TextAlign.center,
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: SingleChildScrollView(
        controller: _listScrollController,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          children: [
            for (var i = 0; i < _rows.length; i++) _buildRow(theme, i),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(ThemeData theme, int index) {
    final row = _rows[index];
    final l10n = context.l10n;

    return KeyedSubtree(
      key: row.key,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            // Timestamp badge — click to preview/seek to this line
            Tooltip(
              message: l10n.lyricsHintClickToSeek,
              child: InkWell(
                onTap: widget.onSeek != null
                    ? () => widget.onSeek!(row.startTime)
                    : null,
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  width: 78,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    formatLrcTimestamp(row.startTime),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            // Per-line timing controls
            IconButton(
              onPressed: () => _shiftRow(index, -500),
              tooltip: l10n.lyricsLineTimeBack,
              icon: const Icon(Icons.remove_rounded, size: 15),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              padding: EdgeInsets.zero,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            IconButton(
              onPressed: () => _shiftRow(index, 500),
              tooltip: l10n.lyricsLineTimeForward,
              icon: const Icon(Icons.add_rounded, size: 15),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              padding: EdgeInsets.zero,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            IconButton(
              onPressed: () => _setRowToCurrentTime(index),
              tooltip: l10n.lyricsSetCurrentTime,
              icon: const Icon(Icons.my_location_rounded, size: 14),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              padding: EdgeInsets.zero,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            // Editable lyric text
            Expanded(
              child: TextField(
                controller: row.controller,
                focusNode: row.focusNode,
                style: theme.textTheme.bodyMedium,
                decoration: InputDecoration(
                  hintText: l10n.lyricsLinePlaceholder,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.surface.withValues(alpha: 0.7),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.25,
                      ),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.25,
                      ),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: theme.colorScheme.primary.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              onPressed: () => _deleteRow(index),
              tooltip: l10n.lyricsDeleteLine,
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              padding: EdgeInsets.zero,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRawEditor(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: TextField(
            controller: _rawController,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
              height: 1.5,
            ),
            onChanged: (_) {
              if (_rawError != null) {
                setState(() => _rawError = null);
              }
            },
            decoration: InputDecoration(
              hintText: context.l10n.lyricsRawPlaceholder,
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerLowest.withValues(
                alpha: 0.5,
              ),
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.25,
                  ),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.25,
                  ),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(
                  color: theme.colorScheme.primary.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
        ),
        if (_rawError != null) ...[
          const SizedBox(height: 8),
          Text(
            _rawError!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

class _ModeToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.16)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary.withValues(alpha: 0.5)
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.28),
            ),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniToolBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _MiniToolBtn({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontFamily: 'monospace',
            color: onTap != null
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
          ),
        ),
      ),
    );
  }
}
