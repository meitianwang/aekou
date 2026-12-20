// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get player => '播放';

  @override
  String get studio => '工作台';

  @override
  String get library => '我的音色';

  @override
  String get history => '历史';

  @override
  String get myWorks => '我的作品';

  @override
  String get worksWithInstrumental => '加伴奏';

  @override
  String get worksWithoutInstrumental => '不加伴奏';

  @override
  String get noWorksInTab => '这个分类下还没有作品';

  @override
  String get searchHint => '搜索...';

  @override
  String get noWorks => '暂无作品';

  @override
  String get noWorksHint => '转换完成后作品会出现在这里';

  @override
  String get originalSinging => '原版演唱';

  @override
  String get aiSinging => 'AI演唱';

  @override
  String get mixer => '混音';

  @override
  String get originalAccompaniment => '原唱伴奏';

  @override
  String get originalVocals => '原唱人声';

  @override
  String get aiAccompaniment => 'AI伴奏';

  @override
  String get aiVocals => 'AI人声';

  @override
  String get instrumental => '伴奏';

  @override
  String get lyricsSyncTitle => '歌词同步';

  @override
  String get lyricsSyncHint => '即将推出';

  @override
  String get playAll => '播放全部';

  @override
  String get originalTrack => '原始音轨';

  @override
  String get originalTrackDesc => '提供你想保留的声音';

  @override
  String get targetMelody => '目标旋律';

  @override
  String get targetMelodyDesc => '将旋律转换为上方的声音';

  @override
  String get convert => '开始转换';

  @override
  String get converting => '转换中...';

  @override
  String get separating => '分离中...';

  @override
  String get newConversion => '新建转换';

  @override
  String get tuning => '调音';

  @override
  String get worksList => '作品列表';

  @override
  String get localConvert => '本地翻唱';

  @override
  String get creationCenter => '创作中心';

  @override
  String get creationProgress => '创作进度';

  @override
  String get modelSwitch => '模型切换';

  @override
  String get toneCard => '音色卡片';

  @override
  String get lyricsEdit => '编辑';

  @override
  String get techSupport => '技术支持';

  @override
  String get voiceSeparation => '人声分离';

  @override
  String get parameters => '参数设置';

  @override
  String get extractVocals => '转换前提取人声';

  @override
  String get model => '模型';

  @override
  String get postprocessing => '后处理';

  @override
  String get pitchShift => '音调';

  @override
  String get speed => '速度';

  @override
  String get advanced => '高级';

  @override
  String get diffusionSteps => '扩散步数';

  @override
  String get cfgRate => 'CFG强度';

  @override
  String get autoF0Adjust => '自动调音';

  @override
  String get autoF0Desc => '自动对齐目标声音的音高';

  @override
  String get semitones => '半音';

  @override
  String get none => '无';

  @override
  String get denoise => '降噪';

  @override
  String get deecho => '去回声';

  @override
  String get denoisePlusDeecho => '降噪+去回声';

  @override
  String get featuredDemo => '精选引擎示例';

  @override
  String get royaltyFreeBeats => '无版权 Beats';

  @override
  String get preview => '试听';

  @override
  String get voiceLibrary => '我的音色';

  @override
  String get noSavedVoices => '暂无保存的音色';

  @override
  String get addVoiceHint => '添加音色参考以快速复用';

  @override
  String get addVoice => '添加音色';

  @override
  String get nameVoice => '命名音色';

  @override
  String get voiceName => '音色名称';

  @override
  String get save => '保存';

  @override
  String get cancel => '取消';

  @override
  String get delete => '删除';

  @override
  String get rename => '重命名';

  @override
  String get deleteVoice => '删除音色？';

  @override
  String deleteVoiceMsg(String name) {
    return '从音色库中移除\"$name\"？';
  }

  @override
  String get noHistory => '暂无历史';

  @override
  String get historyHint => '转换完成后会出现在这里';

  @override
  String get clearAll => '清空全部';

  @override
  String get clearAllConfirm => '清空所有历史？';

  @override
  String get clearAllHint => '将删除所有已保存的转换记录。';

  @override
  String get audioDeleted => '音频已删除';

  @override
  String get saveAs => '另存为';

  @override
  String savedTo(String name) {
    return '已保存到 $name';
  }

  @override
  String get result => '结果';

  @override
  String get clear => '清空';

  @override
  String get volume => '音量';

  @override
  String get lyricsToggle => '歌词';

  @override
  String get prevTrack => '上一曲';

  @override
  String get nextTrack => '下一曲';

  @override
  String get playPause => '播放/暂停';

  @override
  String get noLyrics => '纯音乐，请欣赏';

  @override
  String get playerMode => '播放器模式';

  @override
  String get publish => '保存';

  @override
  String get publishWork => '保存作品';

  @override
  String get workTitle => '作品标题';

  @override
  String get publishing => '发布中...';

  @override
  String get publishSuccess => '已保存到作品';

  @override
  String get published => '已保存';

  @override
  String get deleteWork => '删除作品？';

  @override
  String get deleteWorkHint => '将删除此作品记录';

  @override
  String get noWorksPublishHint => '在历史记录中保存作品后会出现在这里';

  @override
  String get retry => '重试';

  @override
  String get noCreditsTitle => '积分不足';

  @override
  String get noCreditsSubtitle => '您的转换积分已用完，请升级套餐';

  @override
  String get conversionFailed => '转换失败';

  @override
  String get streamEndedUnexpectedly => '连接意外中断，请重试';

  @override
  String get errCudaOom => '显存不足（CUDA OOM），请缩短音频或关闭其他占用显存的程序';

  @override
  String get errModelMissing => '模型文件缺失，请重新安装本地引擎';

  @override
  String get errSeparationFailed => '人声分离失败';

  @override
  String get errDouyinInvalidUrl => '无法解析抖音链接，请检查链接是否正确';

  @override
  String get errDouyinCookieMissing =>
      '无法从浏览器获取抖音 Cookie。请在 Chrome/Edge 登录 www.douyin.com 后重试';

  @override
  String get errDouyinCookieExpired => '抖音 Cookie 已过期，请在浏览器中重新登录后重试';

  @override
  String get errDouyinDetailFailed => '获取视频信息失败';

  @override
  String get errDouyinDownloadFailed => '下载或提取音频失败';

  @override
  String get errDouyinExtractFailed => '抖音导入失败';

  @override
  String get progressResolvingLink => '正在解析链接...';

  @override
  String get progressFetchingCookie => '正在获取 Cookie...';

  @override
  String get progressFetchingDetail => '正在获取视频信息...';

  @override
  String get progressDownloadingVideo => '正在下载视频...';

  @override
  String get progressExtractingAudio => '正在提取音频...';

  @override
  String get progressPostprocessing => '正在后处理人声...';

  @override
  String get fromDouyin => '导入本地音视频';

  @override
  String get douyinImportTitle => '导入本地音视频';

  @override
  String get douyinLinkHint => '选择本机音频或视频文件...';

  @override
  String get pasteFromClipboard => '从剪贴板粘贴';

  @override
  String get startImport => '开始导入';

  @override
  String get importing => '导入中...';

  @override
  String importSuccess(String title) {
    return '导入成功: $title';
  }

  @override
  String get unknownTitle => '未知标题';

  @override
  String douyinTrackName(String title) {
    return '抖音 - $title';
  }

  @override
  String douyinTrackNameWithAuthor(String title, String author) {
    return '抖音 - $title - $author';
  }

  @override
  String get loginDouyinInBrowser => '去浏览器登录抖音';

  @override
  String get error => '错误';

  @override
  String get loadFailed => '加载失败';

  @override
  String get settings => '设置';

  @override
  String get language => '语言';

  @override
  String get chinese => '中文';

  @override
  String get english => '英文';

  @override
  String get ok => '确定';

  @override
  String get taskQueue => '处理队列';

  @override
  String get clearCompleted => '清除已完成';

  @override
  String get noTasks => '暂无任务';

  @override
  String get taskPending => '等待中';

  @override
  String get taskRunning => '处理中...';

  @override
  String get taskDone => '完成';

  @override
  String get taskFailed => '失败（已用原始音频保存）';

  @override
  String get enhanceDone => '音质提升完成';

  @override
  String get enhanceFailed => '音质提升失败';

  @override
  String get enhanceNoAudioData => '未收到任何音频数据';

  @override
  String audioFileMissing(String path) {
    return '音频文件不存在: $path';
  }

  @override
  String get searchVoicesOrWorks => '搜索音色或作品...';

  @override
  String get chooseSource => '选择来源';

  @override
  String get uploadFromLocal => '从本地上传';

  @override
  String get chooseFromLibrary => '从音色库选择';

  @override
  String get audioEnhance => '音质增强';

  @override
  String get pureVocal => '纯人声';

  @override
  String get useThisVoice => '使用此音色';

  @override
  String get pause => '暂停';

  @override
  String get chooseVoice => '选择音色';

  @override
  String get audioTypeConfirmTitle => '音频类型确认';

  @override
  String get audioTypeConfirmBody =>
      '你上传的音频是纯人声（无伴奏）吗？\n\n如果不确定，建议重新添加时勾选「音质提升」自动提取人声。';

  @override
  String get hasAccompaniment => '否，含有伴奏';

  @override
  String get isPureVocalChoice => '是，纯人声';

  @override
  String get voiceAdded => '已添加';

  @override
  String addVoiceFailed(String error) {
    return '添加音色失败: $error';
  }

  @override
  String get addVoiceTipBody =>
      '建议提供干净的人声（无伴奏、无明显噪音）以获得最佳转换效果。如果音频含有伴奏或噪音，请勾选下方「音质提升」自动提取纯人声。';

  @override
  String get voiceSource => '声音来源';

  @override
  String get uploadAudio => '上传音频';

  @override
  String get recordRealtime => '实时录音';

  @override
  String get recording => '录音中...';

  @override
  String stopWithCountdown(int seconds) {
    return '停止 (${seconds}s)';
  }

  @override
  String recordedClip(int seconds) {
    return '录音片段 (${seconds}s)';
  }

  @override
  String get myRecording => '我的录音';

  @override
  String fileSelected(String name) {
    return '已选择: $name';
  }

  @override
  String pickFileFailed(String error) {
    return '选择文件失败: $error';
  }

  @override
  String get noMicPermission => '没有麦克风权限，请在系统设置中允许';

  @override
  String recordFailed(String error) {
    return '录音失败: $error';
  }

  @override
  String stopRecordFailed(String error) {
    return '停止录音失败: $error';
  }

  @override
  String get enterVoiceName => '请输入音色名称';

  @override
  String get uploadOrRecordFirst => '请上传或录制音频';

  @override
  String get enhanceCheckboxTitle => '音质提升';

  @override
  String get enhanceCheckboxDesc => '降噪、回声消除、人声提取（处理需要一定时间）';

  @override
  String get voiceTags => '音色标签';

  @override
  String get tagHighPitch => '高音';

  @override
  String get tagLowPitch => '低音';

  @override
  String get tagMixed => '混合';

  @override
  String get tagMale => '男声';

  @override
  String get tagFemale => '女声';

  @override
  String get tagChild => '童声';

  @override
  String get engineOutdatedTitle => '本地引擎需要更新';

  @override
  String get engineOutdatedSubtitle => '引擎版本过旧，部分功能可能不可用。';

  @override
  String get engineFailSpawn => '引擎进程启动失败';

  @override
  String get engineFailTimeout => '引擎启动超时（模型加载过久或端口被占用）';

  @override
  String get engineFailCrashed => '引擎反复崩溃，已停止重试';

  @override
  String get installDoneMsg => '引擎安装完成';

  @override
  String installFailedMsg(String error) {
    return '安装失败：$error';
  }

  @override
  String get localMediaImportHint => '选择本机音频或视频文件，音频提取完全在此设备上完成。';

  @override
  String get errAudioExtractFailed => '无法从本地文件提取音频';

  @override
  String get targetLibrary => '目标曲库';

  @override
  String get targetLibraryHint => '上传目标歌曲，可选择是否在本机分离人声和伴奏。';

  @override
  String get addTarget => '添加目标歌曲';

  @override
  String get noTargets => '暂无目标歌曲';

  @override
  String get noTargetsHint => '上传一首歌，生成可复用的目标旋律模板。';

  @override
  String get targetName => '目标歌曲名称';

  @override
  String get targetNameHint => '输入名称';

  @override
  String get targetUploadTip => '可以选择是否在本机分离人声和伴奏；如果上传的已经是干净人声，直接保存即可。';

  @override
  String get targetPreparing => '准备处理...';

  @override
  String get targetProcessing => '正在分离人声和伴奏...';

  @override
  String get targetAdded => '已加入目标曲库';

  @override
  String targetAddFailed(String error) {
    return '目标歌曲处理失败: $error';
  }

  @override
  String get chooseFromTargets => '从目标曲库选择';

  @override
  String get useTarget => '用于调音';

  @override
  String get deleteTarget => '删除目标歌曲？';

  @override
  String deleteTargetMsg(String name) {
    return '从目标曲库中移除\"$name\"？';
  }

  @override
  String get targetNoAudio => '引擎没有返回可用的音频。';

  @override
  String get targetUpload => '上传目标歌曲';

  @override
  String get targetUploadRequired => '请输入名称并选择音频文件。';

  @override
  String get targetVocals => '仅人声';

  @override
  String get targetVocalsAndInstrumental => '人声 + 伴奏';

  @override
  String get targetSeparate => '分离人声和伴奏';

  @override
  String get targetSeparateHint => '完整歌曲请勾选；已经是干净人声则不需要。';

  @override
  String get mergeInstrumental => '合并目标伴奏';

  @override
  String get mergeInstrumentalHint => '勾选后会额外生成一版翻唱人声 + 目标伴奏的成品。';

  @override
  String get withInstrumental => '含伴奏';

  @override
  String get previewVocals => '试听人声';

  @override
  String get previewInstrumental => '试听伴奏';

  @override
  String get separationMode => '分离方式';

  @override
  String get separationStandard => '标准：MDX-NET + 降噪/去回声';

  @override
  String get separationHighQuality => '高质量：BS-RoFormer（更慢）';

  @override
  String get separationRaw => '原声：MDX-NET，不做后处理';

  @override
  String get targetEngineUnavailable =>
      '本机引擎未运行或未安装。请在设置中安装/启动引擎，或取消勾选“分离人声和伴奏”；干净人声可直接保存。';

  @override
  String get engineFailHint => '稍后重试，或前往设置重新下载引擎。';

  @override
  String get engineSectionTitle => '本地 AI 引擎';

  @override
  String get engineSectionDesc => '所有声音转换与伴奏分离均在本机完成，音频不会上传云端。';

  @override
  String get engineStateReady => '引擎已就绪';

  @override
  String get engineStateStarting => '正在加载模型...';

  @override
  String get engineStateMissing => '尚未初始化引擎与模型';

  @override
  String get engineSetupTitle => '正在准备本地 AI 引擎';

  @override
  String get engineSetupSubtitle => '首次使用需下载推理环境与模型资源（支持断点续传，下载完成后永久离线可用）。';

  @override
  String get engineSetupFailedTitle => '引擎资源下载失败';

  @override
  String get enginePhasePreparing => '正在获取资源清单...';

  @override
  String get enginePhaseExtract => '正在解压并配置运行环境...';

  @override
  String enginePhaseCopy(int done, int total) {
    return '正在校验并导入离线包 ($done/$total)...';
  }

  @override
  String get engineDownloadOnline => '在线下载 / 修复';

  @override
  String get engineImportOffline => '导入本地离线包';

  @override
  String get engineRunInBackground => '后台下载';

  @override
  String get enginePickManifestTitle => '选择离线包 manifest.json';

  @override
  String get progressSeparatingSource => '正在提取原始音轨人声...';

  @override
  String get progressSeparatingTarget => '正在提取目标旋律人声...';

  @override
  String get progressStartingConversion => '正在启动声音转换...';

  @override
  String progressConvertingChunks(int count) {
    return '正在转换声音（已完成 $count 段）...';
  }

  @override
  String get progressMixingInstrumental => '正在合成目标伴奏...';

  @override
  String get taskKindEnhance => '音色增强';

  @override
  String get taskKindTarget => '曲库分离';

  @override
  String get taskKindConvert => '调音转换';

  @override
  String get taskKindExtract => '音频提取';

  @override
  String get taskKindEngine => '引擎下载';

  @override
  String get taskFailedGeneral => '失败';

  @override
  String get conversionDone => '转换完成';

  @override
  String get playQueue => '播放队列';

  @override
  String playQueueCount(int count) {
    return '播放队列 ($count)';
  }

  @override
  String get playNext => '下一首播放';

  @override
  String get addedToPlayNext => '已加入下一首播放';

  @override
  String get removeFromQueue => '从队列移除';

  @override
  String get clearQueue => '清空队列';

  @override
  String get emptyQueue => '播放队列为空';

  @override
  String get emptyQueueLoadWorks => '加载全部作品';

  @override
  String get modeRepeatAll => '列表循环';

  @override
  String get modeRepeatOne => '单曲循环';

  @override
  String get modeShuffle => '随机播放';

  @override
  String get modeSequential => '顺序播放';

  @override
  String get mute => '静音';

  @override
  String get unmute => '取消静音';

  @override
  String get playbackSpeed => '倍速';

  @override
  String get playbackSpeedTitle => '播放倍速 · 氛围调节';

  @override
  String get speedSlowVibe => '慢放氛围';

  @override
  String get speedSlightlySlow => '微慢抒情';

  @override
  String get speedNormal => '原速';

  @override
  String get speedUpbeat => '轻快律动';

  @override
  String get speedFast => '倍速';

  @override
  String get speedReset => '恢复原速';

  @override
  String get nowPlaying => '正在播放';

  @override
  String get lyricsTranscribing => '正在离线识别歌词...';

  @override
  String get lyricsImportLrc => '导入 LRC';

  @override
  String get lyricsTranscribe => '识别歌词';

  @override
  String get lyricsRetranscribe => '重新识别';

  @override
  String get lyricsClear => '清除歌词';

  @override
  String get lyricsSourceAi => 'AI 识别';

  @override
  String get lyricsSourceLrc => '本地 LRC';

  @override
  String get lyricsSourceEdited => '已校正';

  @override
  String get lyricsEditTitle => '编辑与校正歌词';

  @override
  String get lyricsEditModeLines => '逐行校对';

  @override
  String get lyricsEditModeRaw => 'LRC 原文';

  @override
  String get lyricsAddLine => '添加一行';

  @override
  String get lyricsShiftAll => '整体偏移';

  @override
  String get lyricsSetCurrentTime => '设为当前播放时间';

  @override
  String get lyricsLineTimeBack => '提前 0.5 秒';

  @override
  String get lyricsLineTimeForward => '延后 0.5 秒';

  @override
  String get lyricsDeleteLine => '删除此行';

  @override
  String get lyricsLinePlaceholder => '输入歌词内容...';

  @override
  String get lyricsRawPlaceholder => '[00:00.00]第一句歌词\n[00:04.20]第二句歌词';

  @override
  String get lyricsRawInvalidFormat => '未检测到有效时间轴，请使用 [mm:ss.xx]歌词 格式';

  @override
  String get lyricsEmptyEditorHint => '暂无歌词，点击「添加一行」或切换到「LRC 原文」粘贴';

  @override
  String get lyricsSaved => '歌词已保存';

  @override
  String get lyricsImportFailed => '导入 LRC 失败';

  @override
  String get lyricsTranscribeFailed => '歌词识别失败，请稍后重试';

  @override
  String get lyricsHintClickToSeek => '点击任意一句歌词可跳转播放';

  @override
  String get tunerNameSectionTitle => '调音用户名称';

  @override
  String get tunerNameSectionDesc => '显示在播放器歌名下方，留空时默认使用系统用户名。';

  @override
  String get tunerNameHint => '输入你的名字或昵称';

  @override
  String get tunerNameSaved => '用户名称已保存';

  @override
  String get targetUploadMore => '继续添加音频';

  @override
  String targetFilesSelected(int count) {
    return '已选择 $count 个文件';
  }

  @override
  String get targetFilesRequired => '请至少选择一个音频文件。';

  @override
  String get targetMultiNameHint => '批量上传时自动使用文件名作为歌曲名称，可逐个移除。';

  @override
  String get targetClearSelection => '清空';

  @override
  String targetAddedMultiple(int count) {
    return '已加入 $count 首目标歌曲';
  }

  @override
  String targetQueuedMultiple(int count) {
    return '已将 $count 首歌曲加入分离队列';
  }

  @override
  String targetPartialAddFailed(int ok, int failed) {
    return '成功 $ok 首，失败 $failed 首';
  }

  @override
  String targetQueueRemaining(int count) {
    return '（队列中还有 $count 首等待处理）';
  }

  @override
  String targetSaveCount(int count) {
    return '保存 ($count)';
  }

  @override
  String targetQueueCount(int count) {
    return '加入队列 ($count)';
  }

  @override
  String get convertQueued => '已加入调音队列';
}
