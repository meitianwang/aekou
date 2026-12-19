import 'package:flutter/material.dart';
import '../config/l10n.dart';
import '../models/convert_state.dart';

class ParameterPanel extends StatelessWidget {
  final ConvertParams params;
  final ValueChanged<ConvertParams> onChanged;
  final bool enabled;

  const ParameterPanel({
    super.key,
    required this.params,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [

        // Conversion Parameters
        _SectionGroup(
          title: context.l10n.parameters,
          children: [
            _SliderRow(
              label: context.l10n.pitchShift,
              value: params.pitchShift.toDouble(),
              min: -24,
              max: 24,
              divisions: 48,
              valueLabel: '${params.pitchShift > 0 ? "+" : ""}${params.pitchShift} ${context.l10n.semitones}',
              enabled: enabled,
              onChanged: (v) => onChanged(params.copyWith(pitchShift: v.round())),
            ),
            const _Divider(),
            _SliderRow(
              label: context.l10n.speed,
              value: params.lengthAdjust,
              min: 0.5,
              max: 2.0,
              divisions: 15,
              valueLabel: '${params.lengthAdjust.toStringAsFixed(1)}x',
              enabled: enabled,
              onChanged: (v) => onChanged(params.copyWith(lengthAdjust: double.parse(v.toStringAsFixed(1)))),
            ),
          ],
        ),
      ],
    );
  }
}

class _SectionGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionGroup({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1, 
      thickness: 1, 
      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3),
      indent: 16,
      endIndent: 16,
    );
  }
}



class _SliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String valueLabel;
  final bool enabled;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    required this.valueLabel,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label, 
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              )
            ),
          ),
          Expanded(
            child: SliderTheme(
               data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                activeTrackColor: theme.colorScheme.primary,
                inactiveTrackColor: theme.colorScheme.onSurface.withValues(alpha: 0.1),
              ),
              child: Slider(
                value: value,
                min: min,
                max: max,
                divisions: divisions,
                onChanged: enabled ? onChanged : null,
              ),
            ),
          ),
          SizedBox(
            width: 70,
            child: Text(
              valueLabel, 
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
