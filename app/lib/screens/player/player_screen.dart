import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/l10n.dart';
import '../../models/lyrics_notifier.dart';
import '../../models/mixer_notifier.dart';
import '../../models/mixer_state.dart';
import '../../models/works_notifier.dart';
import '../../services/providers.dart';
import '../../widgets/works_list_panel.dart';
import 'lyrics_edit_dialog.dart';
import 'lyrics_view.dart';

// ═══════════════════════════════════════
// PlayerScreen — NetEase Cloud Music style
//
// Layout: full-screen, no sidebar.
// Top-left: collapse button for page switching.
// Main area: left (vinyl disc + tonearm) | right (song info + lyrics).
// Bottom bar: extra buttons + time + transport + volume.
// ═══════════════════════════════════════

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  bool _autoLoadAttempted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoLoadQueue());
  }

  Future<void> _autoLoadQueue() async {
    if (_autoLoadAttempted) return;
    _autoLoadAttempted = true;

    final existing = ref.read(mixerProvider);
    if (existing.hasContent && existing.queue.isNotEmpty) return;

    await ref.read(worksProvider.notifier).loadWorks();
    if (!mounted) return;

    final mixer = ref.read(mixerProvider);
    if (mixer.hasContent && mixer.queue.isNotEmpty) return;

    final historyItems = await ref.read(historyDbProvider).loadHistory();
    if (historyItems.isEmpty || !mounted) return;

    final fallbackQueue = <PlayQueueItem>[];
    for (final h in historyItems) {
      final path = await ref.read(historyDbProvider).getWavPath(h.id);
      if (path != null) {
        final instPath = await ref
            .read(historyDbProvider)
            .getInstrumentalPath(h.id);
        fallbackQueue.add(
          PlayQueueItem(
            id: h.id,
            title: '${h.sourceName} → ${h.targetName}',
            sourceName: h.sourceName,
            targetName: h.targetName,
            vocalsPath: path,
            instrumentalPath: instPath,
            withInstrumental: h.id.endsWith('_mix') || instPath != null,
          ),
        );
      }
    }

    if (fallbackQueue.isNotEmpty && mounted) {
      await ref
          .read(mixerProvider.notifier)
          .syncQueueWithLibrary(fallbackQueue, loadFirstIfEmpty: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mixer = ref.watch(mixerProvider);
    final notifier = ref.read(mixerProvider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              theme.colorScheme.primary.withValues(alpha: 0.15),
              theme.scaffoldBackgroundColor,
              theme.scaffoldBackgroundColor,
              theme.colorScheme.primary.withValues(alpha: 0.05),
            ],
          ),
        ),
        child: Column(
          children: [
            // ── Top bar ──
            _TopBar(mixer: mixer, notifier: notifier),
            // ── Main content area ──
            Expanded(
              child: mixer.hasContent
                  ? _MainContent(mixer: mixer, notifier: notifier)
                  : _EmptyState(theme: theme),
            ),
            // ── Bottom transport bar ──
            _BottomBar(mixer: mixer, notifier: notifier),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════
// Top Bar — collapse button + A/B toggle + player mode
// ═══════════════════════════════════════

class _TopBar extends StatelessWidget {
  final MixerState mixer;
  final MixerNotifier notifier;
  const _TopBar({required this.mixer, required this.notifier});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(left: 76, right: 24, top: 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // "v" collapse — back to browse view (aligned with traffic lights)
          SizedBox(
            height: 40, // Height of 40 centers the arrow strictly at Y=20
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: Icon(
                Icons.expand_more_rounded,
                size: 28,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: () => context.go('/works'),
            ),
          ),
          const Spacer(),
          // Right-side actions (pushed down for a more coordinated look)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // A/B source toggle (if has content)
                if (mixer.hasContent) ...[
                  _ABToggleChip(mixer: mixer, notifier: notifier),
                  const SizedBox(width: 12),
                ],
                // Player mode label
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.4),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.2,
                      ),
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.headphones_rounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        context.l10n.playerMode,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ABToggleChip extends StatelessWidget {
  final MixerState mixer;
  final MixerNotifier notifier;
  const _ABToggleChip({required this.mixer, required this.notifier});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAI = mixer.abSource == PlaybackSource.ai;
    final canToggle = mixer.tracks.containsKey(TrackIds.originalVocals);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: canToggle
            ? () => notifier.setABSource(
                isAI ? PlaybackSource.original : PlaybackSource.ai,
              )
            : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: isAI
                ? theme.colorScheme.primary
                : theme.colorScheme.surface.withValues(alpha: 0.3),
            border: Border.all(
              color: isAI
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: isAI
                ? [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            isAI ? context.l10n.aiSinging : context.l10n.originalSinging,
            style: theme.textTheme.labelMedium?.copyWith(
              color: isAI
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════
// Empty State
// ═══════════════════════════════════════

class _EmptyState extends StatelessWidget {
  final ThemeData theme;
  const _EmptyState({required this.theme});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.headphones_rounded,
            size: 80,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 24),
          Text(
            context.l10n.noWorksHint,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════
// Main Content — left: vinyl + tonearm | right: info + lyrics
// ═══════════════════════════════════════

class _MainContent extends StatelessWidget {
  final MixerState mixer;
  final MixerNotifier notifier;
  const _MainContent({required this.mixer, required this.notifier});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Wide layout: left vinyl | right info+lyrics
        if (constraints.maxWidth >= 640) {
          return Row(
            children: [
              // Left: vinyl disc + tonearm
              Expanded(
                flex: 5,
                child: _VinylArea(
                  isPlaying: mixer.isPlaying,
                  playbackSpeed: mixer.playbackSpeed,
                ),
              ),
              // Right: song info + lyrics
              Expanded(
                flex: 6,
                child: _InfoLyricsPanel(mixer: mixer),
              ),
            ],
          );
        }
        // Narrow: stack vertically
        return Column(
          children: [
            Expanded(
              flex: 5,
              child: _VinylArea(
                isPlaying: mixer.isPlaying,
                playbackSpeed: mixer.playbackSpeed,
              ),
            ),
            Expanded(
              flex: 4,
              child: _InfoLyricsPanel(mixer: mixer),
            ),
          ],
        );
      },
    );
  }
}

// ═══════════════════════════════════════
// Vinyl Area — disc + tonearm
// ═══════════════════════════════════════

class _VinylArea extends StatelessWidget {
  final bool isPlaying;
  final double playbackSpeed;
  const _VinylArea({required this.isPlaying, required this.playbackSpeed});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final w = constraints.maxWidth;
        final topPad = h * 0.10;
        final discRadius = min(min(w, h - topPad) * 0.85, 400.0) / 2;
        final discCenterY = h * 0.55;
        final discTop = discCenterY - discRadius;
        final tonearmTop = max(10.0, discTop - 36.0);

        return Stack(
          children: [
            Center(
              child: Padding(
                padding: EdgeInsets.only(top: topPad),
                child: _VinylDisc(
                  isPlaying: isPlaying,
                  playbackSpeed: playbackSpeed,
                ),
              ),
            ),
            Positioned(
              top: tonearmTop,
              left: 0,
              right: -80,
              child: Center(child: _Tonearm(isPlaying: isPlaying)),
            ),
          ],
        );
      },
    );
  }
}

class _VinylDisc extends StatefulWidget {
  final bool isPlaying;
  final double playbackSpeed;
  const _VinylDisc({required this.isPlaying, required this.playbackSpeed});

  @override
  State<_VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<_VinylDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  Duration _durationFor(double speed) =>
      Duration(milliseconds: (20000 / speed.clamp(0.5, 2.0)).round());

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: _durationFor(widget.playbackSpeed),
      vsync: this,
    );
    if (widget.isPlaying) _controller.repeat();
  }

  @override
  void didUpdateWidget(_VinylDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.playbackSpeed - oldWidget.playbackSpeed).abs() > 0.01) {
      _controller.duration = _durationFor(widget.playbackSpeed);
      if (widget.isPlaying) _controller.repeat();
    }
    if (widget.isPlaying && !oldWidget.isPlaying) {
      _controller.repeat();
    } else if (!widget.isPlaying && oldWidget.isPlaying) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDim = min(constraints.maxWidth, constraints.maxHeight);
        final size = min(maxDim * 0.85, 400.0);

        return AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return Transform.rotate(
              angle: _controller.value * 2 * pi,
              child: child,
            );
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: widget.isPlaying
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.25),
                        blurRadius: 80,
                        spreadRadius: 10,
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 40,
                        spreadRadius: 5,
                        offset: const Offset(0, 20),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 30,
                        spreadRadius: 2,
                        offset: const Offset(0, 15),
                      ),
                    ],
            ),
            child: CustomPaint(
              painter: _VinylPainter(
                accentColor: accent,
                grooveColor: theme.colorScheme.surfaceContainerHigh,
                backgroundColor: theme.colorScheme.surface,
              ),
              child: Center(
                child: Icon(
                  Icons.music_note_rounded,
                  size: size * 0.2,
                  color: accent.withValues(alpha: 0.9),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VinylPainter extends CustomPainter {
  final Color accentColor;
  final Color grooveColor;
  final Color backgroundColor;

  _VinylPainter({
    required this.accentColor,
    required this.grooveColor,
    required this.backgroundColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Outer rim (subtle highlight)
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = const Color(0xFF2A2A2A),
    );

    // Main disc body
    canvas.drawCircle(
      center,
      radius - 2,
      Paint()..color = const Color(0xFF1A1A1A),
    );

    // Groove rings — concentric circles for vinyl texture
    final groovePaint = Paint()
      ..color = grooveColor.withValues(alpha: 0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;

    for (var r = radius * 0.38; r < radius * 0.92; r += 3.5) {
      canvas.drawCircle(center, r, groovePaint);
    }

    // Reflective highlight on grooves (subtle light streak)
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.65),
      -0.8,
      1.2,
      false,
      highlightPaint,
    );

    // Inner label circle (the colored center — using theme primary accent)
    final labelRadius = radius * 0.35;
    final gradient = RadialGradient(
      colors: [
        accentColor.withValues(alpha: 0.25),
        accentColor.withValues(alpha: 0.08),
        backgroundColor,
      ],
      stops: const [0.0, 0.6, 1.0],
    );
    canvas.drawCircle(
      center,
      labelRadius,
      Paint()
        ..shader = gradient.createShader(
          Rect.fromCircle(center: center, radius: labelRadius),
        ),
    );

    // Center spindle hole
    canvas.drawCircle(
      center,
      radius * 0.04,
      Paint()..color = const Color(0xFF0D0D0D),
    );
  }

  @override
  bool shouldRepaint(_VinylPainter old) =>
      old.accentColor != accentColor || old.grooveColor != grooveColor;
}

// ═══════════════════════════════════════
// Tonearm — pivots when playing/paused
// ═══════════════════════════════════════

class _Tonearm extends StatefulWidget {
  final bool isPlaying;
  const _Tonearm({required this.isPlaying});

  @override
  State<_Tonearm> createState() => _TonearmState();
}

class _TonearmState extends State<_Tonearm>
    with SingleTickerProviderStateMixin {
  late final AnimationController _armController;
  late final Animation<double> _armAngle;

  static const _restAngle = -0.5;
  static const _playAngle = 0.0;

  @override
  void initState() {
    super.initState();
    _armController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
      value: widget.isPlaying ? 1.0 : 0.0,
    );
    _armAngle = Tween<double>(begin: _restAngle, end: _playAngle).animate(
      CurvedAnimation(parent: _armController, curve: Curves.easeInOut),
    );
  }

  @override
  void didUpdateWidget(_Tonearm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !oldWidget.isPlaying) {
      _armController.forward();
    } else if (!widget.isPlaying && oldWidget.isPlaying) {
      _armController.reverse();
    }
  }

  @override
  void dispose() {
    _armController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedBuilder(
      animation: _armAngle,
      builder: (context, child) {
        return Transform(
          alignment: const Alignment(0.18, -0.8),
          transform: Matrix4.rotationZ(_armAngle.value),
          child: child,
        );
      },
      child: SizedBox(
        width: 100,
        height: 160,
        child: CustomPaint(
          painter: _TonearmPainter(
            armColor: theme.colorScheme.onSurfaceVariant,
            pivotColor: theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _TonearmPainter extends CustomPainter {
  final Color armColor;
  final Color pivotColor;

  _TonearmPainter({required this.armColor, required this.pivotColor});

  @override
  void paint(Canvas canvas, Size size) {
    final pivotX = size.width * 0.6;
    final pivotY = size.height * 0.08;

    final armPaint = Paint()
      ..color = armColor.withValues(alpha: 0.85)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(pivotX, pivotY)
      ..lineTo(pivotX - 15, size.height * 0.55)
      ..lineTo(pivotX - 18, size.height * 0.65);
    canvas.drawPath(path, armPaint);

    final headPaint = Paint()
      ..color = armColor
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(pivotX - 18, size.height * 0.62),
      Offset(pivotX - 20, size.height * 0.72),
      headPaint,
    );

    canvas.drawCircle(
      Offset(pivotX, pivotY),
      7,
      Paint()..color = pivotColor.withValues(alpha: 0.9),
    );
    canvas.drawCircle(
      Offset(pivotX, pivotY),
      3,
      Paint()..color = const Color(0xFF0D0D0D),
    );
  }

  @override
  bool shouldRepaint(_TonearmPainter old) => old.armColor != armColor;
}

// ═══════════════════════════════════════
// Info + Lyrics Panel (right side)
// ═══════════════════════════════════════

class _InfoLyricsPanel extends ConsumerStatefulWidget {
  final MixerState mixer;
  const _InfoLyricsPanel({required this.mixer});

  @override
  ConsumerState<_InfoLyricsPanel> createState() => _InfoLyricsPanelState();
}

class _InfoLyricsPanelState extends ConsumerState<_InfoLyricsPanel> {
  String? _lastSyncedPath;

  String? get _lyricsAudioPath =>
      widget.mixer.currentQueueItem?.vocalsPath ??
      widget.mixer.primaryAudioPath;

  String? get _transcribeAudioPath =>
      widget.mixer.tracks[TrackIds.aiVocals]?.filePath ??
      widget.mixer.tracks[TrackIds.originalVocals]?.filePath ??
      _lyricsAudioPath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncLyrics());
  }

  @override
  void didUpdateWidget(covariant _InfoLyricsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_lyricsAudioPath != _lastSyncedPath) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncLyrics());
    }
  }

  void _syncLyrics() {
    if (!mounted) return;
    final path = _lyricsAudioPath;
    if (path == _lastSyncedPath) return;
    _lastSyncedPath = path;
    unawaited(
      ref.read(lyricsProvider.notifier).syncTrack(
        audioPath: path,
        transcribePath: _transcribeAudioPath,
      ),
    );
  }

  Future<void> _editLyrics(int? initialFocusIndex) async {
    final lyrics = ref.read(lyricsProvider);
    final mixerNotifier = ref.read(mixerProvider.notifier);
    final updated = await showLyricsEditDialog(
      context,
      initialLines: lyrics.lines,
      getCurrentPosition: () => ref.read(mixerProvider).position,
      onSeek: widget.mixer.hasContent
          ? (pos) => mixerNotifier.seek(pos)
          : null,
      initialFocusIndex: initialFocusIndex,
    );
    if (updated == null || !mounted) return;
    await ref.read(lyricsProvider.notifier).saveEditedLines(updated);
    if (!mounted) return;
    ref.read(appToastProvider.notifier).state = (
      title: context.l10n.lyricsSaved,
      subtitle: '',
      isSuccess: true,
    );
  }

  Future<void> _importLrc() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['lrc', 'txt'],
    );
    final filePath = result?.files.single.path;
    if (filePath == null || !mounted) return;

    final ok = await ref.read(lyricsProvider.notifier).importLrc(filePath);
    if (!ok && mounted) {
      ref.read(appToastProvider.notifier).state = (
        title: context.l10n.lyricsImportFailed,
        subtitle: '',
        isSuccess: false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final mixer = widget.mixer;
    final lyrics = ref.watch(lyricsProvider);
    final mixerNotifier = ref.read(mixerProvider.notifier);
    final lyricsNotifier = ref.read(lyricsProvider.notifier);
    final theme = Theme.of(context);
    final title = mixer.cleanTitle.isNotEmpty
        ? mixer.cleanTitle
        : mixer.tracks.isNotEmpty
        ? cleanAudioTitle(
            trackLabel(
              context,
              mixer.tracks.values.first.trackId,
              label: mixer.tracks.values.first.label,
            ),
          )
        : '';
    final modeText = mixer.abSource == PlaybackSource.ai
        ? context.l10n.aiSinging
        : context.l10n.originalSinging;
    final artistText = mixer.cleanArtist.isNotEmpty
        ? mixer.cleanArtist
        : 'Aekou';

    return LayoutBuilder(
      builder: (context, constraints) {
        final topPad = (constraints.maxHeight * 0.10).clamp(16.0, 100.0);

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: topPad),
              // Song title
              Text(
                title.isEmpty ? context.l10n.noWorks : title,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  height: 1.2,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              // Metadata line
              Text(
                '$modeText · $artistText',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.8,
                  ),
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 32),
              // Separator — marks the boundary between song info and lyrics area
              Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              // Lyrics area
              Expanded(
                child: LyricsView(
                  lines: lyrics.lines,
                  position: mixer.position,
                  status: lyrics.status,
                  source: lyrics.source,
                  onSeek: mixer.hasContent
                      ? (pos) => mixerNotifier.seek(pos)
                      : null,
                  onEdit: _lyricsAudioPath != null ? _editLyrics : null,
                  onTranscribe: _lyricsAudioPath != null
                      ? () => unawaited(lyricsNotifier.transcribeCurrent())
                      : null,
                  onImportLrc: _lyricsAudioPath != null ? _importLrc : null,
                  onClear: _lyricsAudioPath != null
                      ? () => unawaited(lyricsNotifier.clearLyrics())
                      : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════
// Bottom Bar — transport controls + volume
// ═══════════════════════════════════════

class _BottomBar extends ConsumerStatefulWidget {
  final MixerState mixer;
  final MixerNotifier notifier;
  const _BottomBar({required this.mixer, required this.notifier});

  @override
  ConsumerState<_BottomBar> createState() => _BottomBarState();
}

class _BottomBarState extends ConsumerState<_BottomBar> {
  double? _dragMs;

  static String _fmt(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 359999);
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final mixer = widget.mixer;
    final notifier = widget.notifier;
    final theme = Theme.of(context);
    final posMs = mixer.position.inMilliseconds.toDouble();
    final durMs = mixer.duration.inMilliseconds.toDouble();
    final maxVal = durMs > 0 ? durMs : 1.0;
    final sliderVal = (_dragMs ?? posMs).clamp(0.0, maxVal);
    final canControl = mixer.hasContent || mixer.queue.isNotEmpty;
    final isSpeedActive = (mixer.playbackSpeed - 1.0).abs() >= 0.01;

    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            theme.colorScheme.surface.withValues(alpha: 0.8),
            theme.colorScheme.surface,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 30,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Progress slider (full width, thin — original look)
          SizedBox(
            height: 24,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 6,
                  elevation: 4,
                ),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                activeTrackColor: theme.colorScheme.primary,
                inactiveTrackColor: theme.colorScheme.onSurface.withValues(
                  alpha: 0.1,
                ),
                thumbColor: Colors.white,
                trackShape: const RectangularSliderTrackShape(),
              ),
              child: Slider(
                value: mixer.hasContent ? sliderVal : 0,
                max: maxVal,
                onChanged: mixer.hasContent
                    ? (v) => setState(() => _dragMs = v)
                    : null,
                onChangeEnd: mixer.hasContent
                    ? (v) {
                        setState(() => _dragMs = null);
                        notifier.seek(Duration(milliseconds: v.round()));
                      }
                    : null,
              ),
            ),
          ),
          // Controls row
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Row(
              children: [
                // ── Left section: queue + loop mode + speed + time ──
                Expanded(
                  child: Row(
                    children: [
                      Builder(
                        builder: (btnCtx) => _BottomIconBtn(
                          Icons.queue_music_rounded,
                          context.l10n.playQueue,
                          () => showPlayQueueSheet(
                            btnCtx,
                            bottomClearance: 128,
                          ),
                        ),
                      ),
                      _BottomIconBtn(
                        playModeIcon(mixer.playMode),
                        playModeLabel(context, mixer.playMode),
                        () {
                          final next = notifier.cyclePlayMode();
                          ref.read(appToastProvider.notifier).state = (
                            title: playModeLabel(context, next),
                            subtitle: '',
                            isSuccess: true,
                          );
                        },
                        color: mixer.playMode == PlayMode.repeatAll
                            ? null
                            : theme.colorScheme.primary,
                      ),
                      Builder(
                        builder: (btnCtx) => Tooltip(
                          message: context.l10n.playbackSpeed,
                          child: SizedBox(
                            height: 48,
                            child: InkWell(
                              onTap: () => showPlaybackSpeedSelector(
                                btnCtx,
                                bottomClearance: 128,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Center(
                                  child: Text(
                                    formatSpeedLabel(mixer.playbackSpeed),
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: isSpeedActive
                                              ? theme.colorScheme.primary
                                              : theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                          fontFamily: 'monospace',
                                          fontSize: 13,
                                          height: 1.0,
                                          fontWeight: isSpeedActive
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Time display
                      Flexible(
                        child: SizedBox(
                          height: 48,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: 1.0,
                            child: Text(
                              mixer.hasContent
                                  ? '${_fmt(Duration(milliseconds: sliderVal.round()))} / ${_fmt(mixer.duration)}'
                                  : '--:-- / --:--',
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant
                                    .withValues(alpha: 0.8),
                                fontFamily: 'monospace',
                                fontSize: 13,
                                height: 1.0,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Center section: transport ──
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Previous
                    IconButton(
                      icon: const Icon(Icons.skip_previous_rounded),
                      iconSize: 32,
                      color: theme.colorScheme.onSurface,
                      tooltip: context.l10n.prevTrack,
                      onPressed: canControl
                          ? () => notifier.skipToPrevious()
                          : null,
                    ),
                    // Play / Pause
                    Container(
                      width: 64,
                      height: 64,
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: mixer.isPlaying
                            ? [
                                BoxShadow(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.4,
                                  ),
                                  blurRadius: 20,
                                  spreadRadius: 2,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.2),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                      ),
                      child: Material(
                        color: mixer.isPlaying
                            ? theme.colorScheme.primary
                            : theme.colorScheme.surfaceContainerHighest,
                        shape: const CircleBorder(),
                        child: InkWell(
                          onTap: canControl
                              ? () => notifier.togglePlayPause()
                              : null,
                          customBorder: const CircleBorder(),
                          child: Center(
                            child: Icon(
                              mixer.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 36,
                              color: mixer.isPlaying
                                  ? theme.colorScheme.onPrimary
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Next
                    IconButton(
                      icon: const Icon(Icons.skip_next_rounded),
                      iconSize: 32,
                      color: theme.colorScheme.onSurface,
                      tooltip: context.l10n.nextTrack,
                      onPressed: canControl
                          ? () => notifier.skipToNext()
                          : null,
                    ),
                  ],
                ),

                // ── Right section: volume + mute toggle ──
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Tooltip(
                        message: mixer.isMasterMuted
                            ? context.l10n.unmute
                            : context.l10n.mute,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: notifier.toggleMasterMute,
                            behavior: HitTestBehavior.opaque,
                            child: Icon(
                              volumeIconFor(
                                mixer.masterVolume,
                                isMuted: mixer.isMasterMuted,
                              ),
                              size: 20,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 120,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 14,
                            ),
                            activeTrackColor:
                                theme.colorScheme.onSurfaceVariant,
                            inactiveTrackColor: theme.colorScheme.onSurface
                                .withValues(alpha: 0.1),
                            thumbColor: theme.colorScheme.onSurface,
                          ),
                          child: Slider(
                            value: mixer.effectiveMasterVolume,
                            onChanged: notifier.setMasterVolume,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomIconBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? color;
  const _BottomIconBtn(this.icon, this.tooltip, this.onPressed, {this.color});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 24),
      tooltip: tooltip,
      onPressed: onPressed,
      color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
      padding: const EdgeInsets.all(12),
    );
  }
}
