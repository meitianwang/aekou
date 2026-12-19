// Standard i18n: flutter_localizations + gen-l10n (arb files in lib/l10n/).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_localizations.dart';

export '../l10n/app_localizations.dart';

/// 当前语言，驱动 MaterialApp.locale。
/// 切换时由本地化框架就地刷新文案，导航栈和页面状态不受影响。
final appLocaleProvider = StateProvider<Locale>((ref) => const Locale('zh'));

extension L10nX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// 本机引擎 SSE `error` 事件的错误码 → 本地化文案。
String? sseErrorText(AppLocalizations l10n, String? code) => switch (code) {
      'cuda_oom' => l10n.errCudaOom,
      'model_missing' => l10n.errModelMissing,
      'conversion_failed' => l10n.conversionFailed,
      'separation_failed' => l10n.errSeparationFailed,
      'audio_extract_failed' => l10n.errAudioExtractFailed,
      _ => null,
    };

/// SSE `progress` 事件的步骤码 → 本地化文案；未知 code 返回 null。
String? sseProgressText(AppLocalizations l10n, String? code) => switch (code) {
      'resolving_link' => l10n.progressResolvingLink,
      'fetching_cookie' => l10n.progressFetchingCookie,
      'fetching_detail' => l10n.progressFetchingDetail,
      'downloading_video' => l10n.progressDownloadingVideo,
      'extracting_audio' => l10n.progressExtractingAudio,
      'separating' => l10n.targetProcessing,
      'postprocessing' => l10n.progressPostprocessing,
      'converting' => l10n.converting,
      _ => null,
    };

/// 音色标签的本地化显示名。新数据存稳定 id（high/low/...）；
/// 旧数据库中存的是中文原文，这里一并映射，未知值原样显示。
String tagLabel(BuildContext context, String tag) => switch (tag) {
      'high' || '高音' => context.l10n.tagHighPitch,
      'low' || '低音' => context.l10n.tagLowPitch,
      'mixed' || '混合' => context.l10n.tagMixed,
      'male' || '男声' => context.l10n.tagMale,
      'female' || '女声' => context.l10n.tagFemale,
      'child' || '童声' => context.l10n.tagChild,
      _ => tag,
    };

/// 混音轨道的本地化显示名：动态标题（如预听曲名）优先，
/// 固定轨道按 trackId 在渲染时解析，切语言即时生效。
String trackLabel(BuildContext context, String trackId, {String? label}) {
  if (label != null && label.isNotEmpty) return label;
  return switch (trackId) {
    'original_vocals' => context.l10n.originalVocals,
    'instrumental' => context.l10n.instrumental,
    'ai_vocals' => context.l10n.aiVocals,
    _ => trackId,
  };
}
