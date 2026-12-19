enum ConvertStatus { idle, separating, converting, done, error }

class SepSettings {
  final bool sourceEnabled;
  final bool targetEnabled;
  final String model;
  final String postprocess;

  const SepSettings({
    this.sourceEnabled = false,
    this.targetEnabled = false,
    this.model = 'model_bs_roformer_ep_368_sdr_12.9628.ckpt',
    this.postprocess = 'both',
  });

  bool get anyEnabled => sourceEnabled || targetEnabled;

  SepSettings copyWith({
    bool? sourceEnabled,
    bool? targetEnabled,
    String? model,
    String? postprocess,
  }) {
    return SepSettings(
      sourceEnabled: sourceEnabled ?? this.sourceEnabled,
      targetEnabled: targetEnabled ?? this.targetEnabled,
      model: model ?? this.model,
      postprocess: postprocess ?? this.postprocess,
    );
  }
}

class ConvertParams {
  final int diffusionSteps;
  final double lengthAdjust;
  final double inferenceCfgRate;
  final bool autoF0Adjust;
  final int pitchShift;

  const ConvertParams({
    this.diffusionSteps = 50,
    this.lengthAdjust = 1.0,
    this.inferenceCfgRate = 0.7,
    this.autoF0Adjust = false,
    this.pitchShift = 0,
  });

  /// UI 滑块调节的是播放速度倍率（>1 加快、<1 放慢），
  /// 而底层 Seed-VC 的 `length_adjust` 是输出时长倍率（时长 = 原时长 / 速度）。
  static double speedToLengthAdjust(double speed) {
    if (speed <= 0 || !speed.isFinite) return 1.0;
    return 1.0 / speed;
  }

  double get effectiveLengthAdjust => speedToLengthAdjust(lengthAdjust);

  ConvertParams copyWith({
    int? diffusionSteps,
    double? lengthAdjust,
    double? inferenceCfgRate,
    bool? autoF0Adjust,
    int? pitchShift,
  }) {
    return ConvertParams(
      diffusionSteps: diffusionSteps ?? this.diffusionSteps,
      lengthAdjust: lengthAdjust ?? this.lengthAdjust,
      inferenceCfgRate: inferenceCfgRate ?? this.inferenceCfgRate,
      autoF0Adjust: autoF0Adjust ?? this.autoF0Adjust,
      pitchShift: pitchShift ?? this.pitchShift,
    );
  }
}

class ConvertState {
  final ConvertStatus status;
  final String? originalTrackPath;
  final String? originalTrackName;
  final String? melodyPath;
  final String? melodyName;
  final ConvertParams params;
  final SepSettings sepSettings;
  final String progressMessage;
  final String? errorMessage;
  final int chunksReceived;
  final String? resultFilePath;
  // All stem file paths from separation (e.g. {"Vocals": "/path", "Instrumental": "/path"})
  final Map<String, String>? sourceStemPaths;
  final Map<String, String>? targetStemPaths;
  final bool mergeWithInstrumental;
  final String? targetInstrumentalPath;
  final String? mergedFilePath;

  const ConvertState({
    this.status = ConvertStatus.idle,
    this.originalTrackPath,
    this.originalTrackName,
    this.melodyPath,
    this.melodyName,
    this.params = const ConvertParams(),
    this.sepSettings = const SepSettings(),
    this.progressMessage = '',
    this.errorMessage,
    this.chunksReceived = 0,
    this.resultFilePath,
    this.sourceStemPaths,
    this.targetStemPaths,
    this.mergeWithInstrumental = false,
    this.targetInstrumentalPath,
    this.mergedFilePath,
  });

  bool get canConvert =>
      originalTrackPath != null &&
      melodyPath != null &&
      status != ConvertStatus.converting &&
      status != ConvertStatus.separating;

  ConvertState copyWith({
    ConvertStatus? status,
    String? originalTrackPath,
    String? originalTrackName,
    String? melodyPath,
    String? melodyName,
    ConvertParams? params,
    SepSettings? sepSettings,
    String? progressMessage,
    String? errorMessage,
    int? chunksReceived,
    String? resultFilePath,
    Map<String, String>? sourceStemPaths,
    Map<String, String>? targetStemPaths,
    bool? mergeWithInstrumental,
    String? targetInstrumentalPath,
    String? mergedFilePath,
    bool clearOriginalTrack = false,
    bool clearMelody = false,
    bool clearError = false,
    bool clearResult = false,
    bool clearSourceVocals = false,
    bool clearTargetVocals = false,
    bool clearTargetInstrumental = false,
    bool clearMergedResult = false,
  }) {
    return ConvertState(
      status: status ?? this.status,
      originalTrackPath: clearOriginalTrack ? null : (originalTrackPath ?? this.originalTrackPath),
      originalTrackName: clearOriginalTrack ? null : (originalTrackName ?? this.originalTrackName),
      melodyPath: clearMelody ? null : (melodyPath ?? this.melodyPath),
      melodyName: clearMelody ? null : (melodyName ?? this.melodyName),
      params: params ?? this.params,
      sepSettings: sepSettings ?? this.sepSettings,
      progressMessage: progressMessage ?? this.progressMessage,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      chunksReceived: chunksReceived ?? this.chunksReceived,
      resultFilePath: clearResult ? null : (resultFilePath ?? this.resultFilePath),
      sourceStemPaths: clearSourceVocals ? null : (sourceStemPaths ?? this.sourceStemPaths),
      targetStemPaths: clearTargetVocals ? null : (targetStemPaths ?? this.targetStemPaths),
      mergeWithInstrumental:
          clearMelody ? false : (mergeWithInstrumental ?? this.mergeWithInstrumental),
      targetInstrumentalPath: clearTargetInstrumental || clearMelody
          ? null
          : (targetInstrumentalPath ?? this.targetInstrumentalPath),
      mergedFilePath: clearMergedResult
          ? null
          : (mergedFilePath ?? this.mergedFilePath),
    );
  }
}
