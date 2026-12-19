import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/l10n.dart';
import '../../models/convert_state.dart';
import '../../models/convert_notifier.dart';
import '../../models/mixer_notifier.dart';
import '../history/history_screen.dart';
import 'input_section.dart';

/// Studio screen — the conversion workflow.
/// Users come here to create new voice conversions.
/// After conversion completes, navigates back to the player page.
class StudioScreen extends ConsumerStatefulWidget {
  const StudioScreen({super.key});

  @override
  ConsumerState<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends ConsumerState<StudioScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(convertProvider);
    final notifier = ref.read(convertProvider.notifier);
    final theme = Theme.of(context);
    final isBusy = state.status == ConvertStatus.converting ||
        state.status == ConvertStatus.separating;

    // When conversion done, load mixer and go back
    ref.listen(convertProvider, (prev, next) {
      if (prev?.status != ConvertStatus.done && next.status == ConvertStatus.done) {
        final playPath = next.mergedFilePath ?? next.resultFilePath;
        if (playPath != null) {
          ref.read(mixerProvider.notifier).loadTracks(
            originalStems: const {},
            aiVocalsPath: playPath,
            title: next.melodyName ?? next.originalTrackName,
          );
        }
        // Navigate to player when done
        if (context.mounted) {
          context.go('/player');
        }
      }
    });

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header with Segmented Tabs
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: Row(
              children: [
                Text(
                  context.l10n.tuning,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 0,
                      label: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(context.l10n.tuning),
                      ),
                      icon: const Icon(Icons.tune_rounded),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(context.l10n.history),
                      ),
                      icon: const Icon(Icons.history_rounded),
                    ),
                  ],
                  selected: {_tabIndex},
                  onSelectionChanged: (Set<int> newSelection) {
                    setState(() {
                      _tabIndex = newSelection.first;
                    });
                  },
                  showSelectedIcon: false,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
          // Switchable Workspace Body
          Expanded(
            child: Container(
              color: theme.colorScheme.surfaceContainerLowest,
              child: _tabIndex == 0 
                  ? _buildTuningView(context, state, notifier, isBusy, theme)
                  : const HistoryView(showHeader: false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTuningView(BuildContext context, ConvertState state, ConvertNotifier notifier, bool isBusy, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Work Area (Scrollable Centered Form)
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                child: const InputSection(),
              ),
            ),
          ),
        ),
        // Action Footer (Pinned Bottom, Centered)
        Container(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              top: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Progress
                  if (isBusy) ...[
                    LinearProgressIndicator(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      state.progressMessage, 
                      textAlign: TextAlign.center, 
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  // Error
                  if (state.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline, color: theme.colorScheme.onErrorContainer, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              state.errorMessage!, 
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  // Convert button
                  FilledButton.icon(
                    onPressed: state.canConvert ? () => notifier.startConvert() : null,
                    icon: Icon(isBusy ? Icons.hourglass_top : Icons.auto_awesome),
                    label: Text(
                      isBusy
                          ? (state.status == ConvertStatus.separating ? context.l10n.separating : context.l10n.converting)
                          : context.l10n.convert,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.0,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: state.canConvert ? 2 : 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
