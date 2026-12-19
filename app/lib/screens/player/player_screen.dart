import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/l10n.dart';
import '../../models/mixer_state.dart';
import '../../models/mixer_notifier.dart';
import '../../services/providers.dart';
import '../../widgets/works_list_panel.dart';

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
    // Auto-load most recent work if mixer is empty
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoLoadLatest());
  }

  Future<void> _autoLoadLatest() async {
    if (_autoLoadAttempted) return;
    _autoLoadAttempted = true;

    final mixer = ref.read(mixerProvider);
    if (mixer.hasContent) return;

    final items = await ref.read(historyDbProvider).loadHistory();
    if (items.isEmpty || !mounted) return;

    // Load the most recent item
    final latest = items.first;
    final path = await ref.read(historyDbProvider).getWavPath(latest.id);
    if (path != null && mounted) {
      ref.read(mixerProvider.notifier).loadTracks(
        originalStems: {},
        aiVocalsPath: path,
        title: latest.targetName.isNotEmpty
            ? latest.targetName
            : latest.sourceName,
      );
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
              icon: Icon(Icons.expand_more_rounded, size: 28, color: theme.colorScheme.onSurfaceVariant),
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
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.4),
                    border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.2)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.headphones_rounded, size: 16, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Text(context.l10n.playerMode, style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      )),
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
            color: isAI ? theme.colorScheme.primary : theme.colorScheme.surface.withValues(alpha: 0.3),
            border: Border.all(
              color: isAI ? theme.colorScheme.primary : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: isAI ? [
              BoxShadow(
                color: theme.colorScheme.primary.withValues(alpha: 0.3),
                blurRadius: 8,
                offset: const Offset(0, 2),
              )
            ] : null,
          ),
          child: Text(
            isAI ? context.l10n.aiSinging : context.l10n.originalSinging,
            style: theme.textTheme.labelMedium?.copyWith(
              color: isAI ? theme.colorScheme.onPrimary : theme.colorScheme.onSurfaceVariant,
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
              // Left: vinyl disc + tonearm (narrower — disc is the focus)
              Expanded(
                flex: 5,
                child: _VinylArea(isPlaying: mixer.isPlaying),
              ),
              // Right: song info + lyrics (wider — text needs room)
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
              child: _VinylArea(isPlaying: mixer.isPlaying),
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
  const _VinylArea({required this.isPlaying});

  @override
  Widget build(BuildContext context) {
    // Use LayoutBuilder so the tonearm tracks the disc position at any window height.
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final w = constraints.maxWidth;

        // Padding(top: topPad) shifts disc center to 55% of area height.
        // Center + Padding(top:T) → disc center = h/2 + T/2.  T = 0.1*h → center = 0.55*h.
        final topPad = h * 0.10;

        // Compute the disc radius that _VinylDisc will produce given its available constraints.
        // _VinylDisc sees maxWidth=w, maxHeight=(h-topPad) due to the Padding.
        final discRadius = min(min(w, h - topPad) * 0.85, 400.0) / 2;
        final discCenterY = h * 0.55;
        final discTop = discCenterY - discRadius;

        // Tonearm SizedBox is 100×160. Pivot is at SizedBox y=16.
        // We want pivot ~20px above disc top → tonearmTop = discTop - 16 - 20.
        final tonearmTop = max(10.0, discTop - 36.0);

        return Stack(
          children: [
            // Disc — visually centered at 55% of vinyl area height
            Center(
              child: Padding(
                padding: EdgeInsets.only(top: topPad),
                child: _VinylDisc(isPlaying: isPlaying),
              ),
            ),
            // Tonearm — positioned relative to disc so needle always lands in groove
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
  const _VinylDisc({required this.isPlaying});

  @override
  State<_VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<_VinylDisc> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 20),
      vsync: this,
    );
    if (widget.isPlaying) _controller.repeat();
  }

  @override
  void didUpdateWidget(_VinylDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    // Responsive size: fill parent but cap at 320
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

    // Inner label circle (the colored center — like a red label, but using accent)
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

class _TonearmState extends State<_Tonearm> with SingleTickerProviderStateMixin {
  late final AnimationController _armController;
  late final Animation<double> _armAngle;

  // Tonearm rests at -30° (lifted), plays at 0° (on record)
  static const _restAngle = -0.5; // radians (~-28°)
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
          alignment: const Alignment(0.18, -0.8), // pivot near the top circle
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

    // Arm body — from pivot down to needle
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

    // Head piece (cartridge)
    final headPaint = Paint()
      ..color = armColor
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(pivotX - 18, size.height * 0.62),
      Offset(pivotX - 20, size.height * 0.72),
      headPaint,
    );

    // Pivot circle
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

class _InfoLyricsPanel extends StatelessWidget {
  final MixerState mixer;
  const _InfoLyricsPanel({required this.mixer});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = mixer.title?.trim().isNotEmpty == true
        ? mixer.title!
        : mixer.tracks.isNotEmpty
        ? trackLabel(
            context,
            mixer.tracks.values.first.trackId,
            label: mixer.tracks.values.first.label,
          )
        : '';

    // Use LayoutBuilder so the title top aligns nicely with the disc without squishing lyrics.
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
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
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
                  // Tag chip
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: mixer.abSource == PlaybackSource.ai
                          ? theme.colorScheme.primary.withValues(alpha: 0.2)
                          : theme.colorScheme.surface.withValues(alpha: 0.5),
                      border: Border.all(
                        color: mixer.abSource == PlaybackSource.ai
                            ? theme.colorScheme.primary.withValues(alpha: 0.6)
                            : theme.colorScheme.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: mixer.abSource == PlaybackSource.ai ? [
                        BoxShadow(
                          color: theme.colorScheme.primary.withValues(alpha: 0.2),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        )
                      ] : null,
                    ),
                    child: Text(
                      mixer.abSource == PlaybackSource.ai ? 'AI' : context.l10n.originalSinging,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 12,
                        color: mixer.abSource == PlaybackSource.ai
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Metadata line
              Text(
                '${context.l10n.aiSinging} · Aekou',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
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
                child: Center(
                  child: Text(
                    context.l10n.noLyrics,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w300,
                      letterSpacing: 2.0,
                    ),
                  ),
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

class _BottomBar extends ConsumerWidget {
  final MixerState mixer;
  final MixerNotifier notifier;
  const _BottomBar({required this.mixer, required this.notifier});

  static String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final posMs = mixer.position.inMilliseconds.toDouble();
    final durMs = mixer.duration.inMilliseconds.toDouble();
    final maxVal = durMs > 0 ? durMs : 1.0;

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
          // Progress slider (full width, thin)
          SizedBox(
            height: 24,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6, elevation: 4),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                activeTrackColor: theme.colorScheme.primary,
                inactiveTrackColor: theme.colorScheme.onSurface.withValues(alpha: 0.1),
                thumbColor: Colors.white,
                trackShape: const RectangularSliderTrackShape(),
              ),
              child: Slider(
                value: mixer.hasContent ? posMs.clamp(0, maxVal) : 0,
                max: maxVal,
                onChanged: mixer.hasContent ? (v) => notifier.seek(Duration(milliseconds: v.round())) : null,
              ),
            ),
          ),
          // Controls row
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Row(
              children: [
                // ── Left section: extra buttons + time ──
                _BottomIconBtn(Icons.queue_music_rounded, context.l10n.myWorks, () {
                  _showWorksList(context, ref);
                }),
                _BottomIconBtn(Icons.lyrics_outlined, context.l10n.lyricsToggle, () {
                  // TODO: toggle lyrics overlay
                }),
                const SizedBox(width: 8),
                // Time display
                Text(
                  mixer.hasContent ? '${_fmt(mixer.position)} / ${_fmt(mixer.duration)}' : '--:-- / --:--',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const Spacer(),

                // ── Center section: transport ──
                // Previous
                IconButton(
                  icon: const Icon(Icons.skip_previous_rounded),
                  iconSize: 32,
                  color: theme.colorScheme.onSurface,
                  tooltip: context.l10n.prevTrack,
                  onPressed: mixer.hasContent ? () => _prevTrack(ref) : null,
                ),
                // Play / Pause
                Container(
                  width: 64,
                  height: 64,
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: mixer.isPlaying ? [
                      BoxShadow(
                        color: theme.colorScheme.primary.withValues(alpha: 0.4),
                        blurRadius: 20,
                        spreadRadius: 2,
                        offset: const Offset(0, 4),
                      ),
                    ] : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      )
                    ],
                  ),
                  child: Material(
                    color: mixer.isPlaying ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerHighest,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: mixer.hasContent
                          ? () {
                              if (mixer.isPlaying) {
                                notifier.pause();
                              } else {
                                notifier.play();
                              }
                            }
                          : null,
                      customBorder: const CircleBorder(),
                      child: Center(
                        child: Icon(
                          mixer.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          size: 36,
                          color: mixer.isPlaying ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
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
                  onPressed: mixer.hasContent ? () => _nextTrack(ref) : null,
                ),

                const Spacer(),

                // ── Right section: volume + extras ──
                Icon(Icons.volume_up_rounded, size: 20, color: theme.colorScheme.onSurfaceVariant),
                SizedBox(
                  width: 120,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                      activeTrackColor: theme.colorScheme.onSurfaceVariant,
                      inactiveTrackColor: theme.colorScheme.onSurface.withValues(alpha: 0.1),
                      thumbColor: theme.colorScheme.onSurface,
                    ),
                    child: Slider(
                      value: _getMasterVolume(mixer),
                      onChanged: (v) => _setMasterVolume(notifier, mixer, v),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  double _getMasterVolume(MixerState mixer) {
    if (!mixer.hasContent) return 1.0;
    // Return the max volume among unmuted tracks
    double maxVol = 0;
    for (final t in mixer.tracks.values) {
      if (!t.isMuted && t.volume > maxVol) maxVol = t.volume;
    }
    return maxVol > 0 ? maxVol : 1.0;
  }

  void _setMasterVolume(MixerNotifier notifier, MixerState mixer, double vol) {
    for (final entry in mixer.tracks.entries) {
      notifier.setVolume(entry.key, vol);
    }
  }

  void _prevTrack(WidgetRef ref) {
    // For now: seek to beginning
    ref.read(mixerProvider.notifier).seek(Duration.zero);
  }

  void _nextTrack(WidgetRef ref) {
    // TODO: switch to next work in list
  }

  void _showWorksList(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  Text(context.l10n.myWorks, style: Theme.of(context).textTheme.titleMedium),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Expanded(child: WorksListPanel()),
          ],
        ),
      ),
    );
  }
}

class _BottomIconBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  const _BottomIconBtn(this.icon, this.tooltip, this.onPressed);

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 24),
      tooltip: tooltip,
      onPressed: onPressed,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      padding: const EdgeInsets.all(12),
    );
  }
}
