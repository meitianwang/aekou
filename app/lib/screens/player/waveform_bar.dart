import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/mixer_notifier.dart';

/// A simple waveform visualization bar that shows a static waveform
/// with a progress overlay driven by the mixer position.
class WaveformBar extends ConsumerWidget {
  const WaveformBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mixer = ref.watch(mixerProvider);
    final theme = Theme.of(context);

    if (!mixer.hasContent) return const SizedBox.shrink();

    final progress = mixer.duration.inMilliseconds > 0
        ? (mixer.position.inMilliseconds / mixer.duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      height: 48,
      child: CustomPaint(
        painter: _WaveformPainter(
          progress: progress,
          activeColor: theme.colorScheme.primary,
          inactiveColor: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.15),
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color inactiveColor;

  _WaveformPainter({
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
  });

  // Generate deterministic "waveform" bars from a seed
  static final List<double> _bars = _generateBars(80);

  static List<double> _generateBars(int count) {
    final rng = Random(42); // deterministic seed
    return List.generate(count, (_) => 0.15 + rng.nextDouble() * 0.85);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final barCount = _bars.length;
    final gap = 2.0;
    final barWidth = (size.width - (barCount - 1) * gap) / barCount;
    if (barWidth <= 0) return;

    final centerY = size.height / 2;
    final maxAmplitude = size.height * 0.45;
    final progressX = size.width * progress;

    for (var i = 0; i < barCount; i++) {
      final x = i * (barWidth + gap);
      final amplitude = _bars[i] * maxAmplitude;

      final isActive = x + barWidth <= progressX;
      final color = isActive ? activeColor : inactiveColor;

      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x + barWidth / 2, centerY),
          width: barWidth,
          height: amplitude * 2,
        ),
        Radius.circular(barWidth / 2),
      );

      canvas.drawRRect(rect, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.progress != progress ||
      old.activeColor != activeColor ||
      old.inactiveColor != inactiveColor;
}
