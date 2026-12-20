import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../config/l10n.dart';
import '../../models/lyrics_notifier.dart';
import '../../services/lyrics_service.dart';

export '../../services/lyrics_service.dart' show LyricLine;

/// Scrolling lyrics view styled natively for Aekou's immersive player:
/// transparent background, left-aligned lines, soft vertical fade mask,
/// smooth auto-centering on the active line, and click-to-seek.
class LyricsView extends StatefulWidget {
  final List<LyricLine> lines;
  final Duration position;
  final LyricsStatus status;
  final LyricsSource source;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<int?>? onEdit;
  final VoidCallback? onTranscribe;
  final VoidCallback? onImportLrc;
  final VoidCallback? onClear;

  const LyricsView({
    super.key,
    required this.lines,
    required this.position,
    required this.status,
    this.source = LyricsSource.none,
    this.onSeek,
    this.onEdit,
    this.onTranscribe,
    this.onImportLrc,
    this.onClear,
  });

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  final ScrollController _scrollController = ScrollController();
  List<GlobalKey> _lineKeys = const [];
  int _lastActiveIndex = -1;
  bool _userScrolling = false;
  Timer? _resumeScrollTimer;
  int? _hoveredIndex;

  @override
  void initState() {
    super.initState();
    _rebuildKeys();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToActive(jump: true));
  }

  @override
  void didUpdateWidget(covariant LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines != widget.lines ||
        oldWidget.lines.length != widget.lines.length) {
      _rebuildKeys();
      _lastActiveIndex = -1;
      _userScrolling = false;
      _resumeScrollTimer?.cancel();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToActive(jump: true);
      });
      return;
    }

    final activeIndex = activeLyricIndex(widget.lines, widget.position);
    if (activeIndex != _lastActiveIndex) {
      _lastActiveIndex = activeIndex;
      if (!_userScrolling && activeIndex >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollToActive(jump: false);
        });
      }
    }
  }

  @override
  void dispose() {
    _resumeScrollTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _rebuildKeys() {
    _lineKeys = List.generate(widget.lines.length, (_) => GlobalKey());
  }

  void _markUserScrolling() {
    _userScrolling = true;
    _resumeScrollTimer?.cancel();
    _resumeScrollTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      _userScrolling = false;
      _scrollToActive(jump: false);
    });
  }

  void _scrollToActive({required bool jump}) {
    if (!_scrollController.hasClients) return;
    final activeIndex = activeLyricIndex(widget.lines, widget.position);
    if (activeIndex < 0 || activeIndex >= _lineKeys.length) {
      if (jump && _scrollController.offset != 0) {
        _scrollController.jumpTo(0);
      }
      return;
    }
    _lastActiveIndex = activeIndex;
    final itemContext = _lineKeys[activeIndex].currentContext;
    if (itemContext == null) return;
    Scrollable.ensureVisible(
      itemContext,
      alignment: 0.36,
      duration: jump ? Duration.zero : const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasLines = widget.lines.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: hasLines
              ? _buildScrollingLyrics(theme)
              : _buildPlaceholder(theme),
        ),
        const SizedBox(height: 8),
        _buildActionStrip(theme, hasLines),
      ],
    );
  }

  Widget _buildScrollingLyrics(ThemeData theme) {
    final activeIndex = activeLyricIndex(widget.lines, widget.position);

    return LayoutBuilder(
      builder: (context, constraints) {
        final padY = (constraints.maxHeight * 0.34).clamp(24.0, 140.0);

        return ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.white,
              Colors.white,
              Colors.transparent,
            ],
            stops: [0.0, 0.14, 0.84, 1.0],
          ).createShader(bounds),
          blendMode: BlendMode.dstIn,
          child: Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) _markUserScrolling();
            },
            child: NotificationListener<ScrollStartNotification>(
              onNotification: (notification) {
                if (notification.dragDetails != null) {
                  _markUserScrolling();
                }
                return false;
              },
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.only(top: padY, bottom: padY + 24),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < widget.lines.length; i++)
                        _buildLyricLine(theme, i, activeIndex),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLyricLine(ThemeData theme, int index, int activeIndex) {
    final line = widget.lines[index];
    final isActive = index == activeIndex;
    final isHovered = _hoveredIndex == index;
    final distance = activeIndex < 0 ? index : (index - activeIndex).abs();
    final inactiveAlpha = switch (distance) {
      0 => 0.92,
      1 => 0.56,
      2 => 0.36,
      _ => 0.20,
    };

    final textColor = isActive
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant.withValues(
            alpha: isHovered ? 0.88 : inactiveAlpha,
          );

    return KeyedSubtree(
      key: _lineKeys[index],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: MouseRegion(
          cursor: widget.onSeek != null
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hoveredIndex = index),
          onExit: (_) {
            if (_hoveredIndex == index) {
              setState(() => _hoveredIndex = null);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onSeek != null
                ? () {
                    _userScrolling = false;
                    _resumeScrollTimer?.cancel();
                    widget.onSeek!(line.startTime);
                  }
                : null,
            onDoubleTap: widget.onEdit != null
                ? () => widget.onEdit!(index)
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: isHovered
                    ? theme.colorScheme.onSurface.withValues(alpha: 0.06)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                style:
                    (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
                      fontSize: isActive ? 22 : 16,
                      height: 1.45,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
                      letterSpacing: isActive ? 0.2 : 0.1,
                      color: textColor,
                      shadows: isActive
                          ? [
                              Shadow(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.32,
                                ),
                                blurRadius: 18,
                              ),
                            ]
                          : null,
                    ),
                child: Text(line.text),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder(ThemeData theme) {
    if (widget.status == LyricsStatus.transcribing ||
        widget.status == LyricsStatus.loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: theme.colorScheme.primary.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              context.l10n.lyricsTranscribing,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.65,
                ),
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      );
    }

    final text = widget.status == LyricsStatus.error
        ? context.l10n.lyricsTranscribeFailed
        : context.l10n.noLyrics;

    return Center(
      child: Text(
        text,
        style: theme.textTheme.titleLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          fontWeight: FontWeight.w300,
          letterSpacing: 2.0,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildActionStrip(ThemeData theme, bool hasLines) {
    final sourceLabel = switch (widget.source) {
      LyricsSource.lrc => context.l10n.lyricsSourceLrc,
      LyricsSource.whisper => context.l10n.lyricsSourceAi,
      LyricsSource.edited => context.l10n.lyricsSourceEdited,
      LyricsSource.none => null,
    };
    final isBusy =
        widget.status == LyricsStatus.transcribing ||
        widget.status == LyricsStatus.loading;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          if (hasLines && sourceLabel != null)
            Text(
              sourceLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.38,
                ),
                letterSpacing: 0.4,
              ),
            ),
          const Spacer(),
          if (widget.onEdit != null) ...[
            _LyricsActionChip(
              icon: Icons.edit_outlined,
              label: context.l10n.lyricsEdit,
              onTap: isBusy ? null : () => widget.onEdit!(null),
            ),
            const SizedBox(width: 8),
          ],
          if (widget.onTranscribe != null)
            _LyricsActionChip(
              icon: Icons.auto_awesome_rounded,
              label: hasLines || widget.status == LyricsStatus.instrumental
                  ? context.l10n.lyricsRetranscribe
                  : context.l10n.lyricsTranscribe,
              onTap: isBusy ? null : widget.onTranscribe,
            ),
          if (widget.onImportLrc != null) ...[
            const SizedBox(width: 8),
            _LyricsActionChip(
              icon: Icons.upload_file_rounded,
              label: context.l10n.lyricsImportLrc,
              onTap: widget.onImportLrc,
            ),
          ],
          if (hasLines && widget.onClear != null) ...[
            const SizedBox(width: 8),
            _LyricsActionChip(
              icon: Icons.close_rounded,
              label: context.l10n.lyricsClear,
              onTap: widget.onClear,
            ),
          ],
        ],
      ),
    );
  }
}

class _LyricsActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _LyricsActionChip({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onTap != null;
    final fg = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: enabled ? 0.55 : 0.25,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.22),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
