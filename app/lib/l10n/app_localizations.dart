import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @player.
  ///
  /// In zh, this message translates to:
  /// **'播放'**
  String get player;

  /// No description provided for @studio.
  ///
  /// In zh, this message translates to:
  /// **'工作台'**
  String get studio;

  /// No description provided for @library.
  ///
  /// In zh, this message translates to:
  /// **'我的音色'**
  String get library;

  /// No description provided for @history.
  ///
  /// In zh, this message translates to:
  /// **'历史'**
  String get history;

  /// No description provided for @myWorks.
  ///
  /// In zh, this message translates to:
  /// **'我的作品'**
  String get myWorks;

  /// No description provided for @worksWithInstrumental.
  ///
  /// In zh, this message translates to:
  /// **'加伴奏'**
  String get worksWithInstrumental;

  /// No description provided for @worksWithoutInstrumental.
  ///
  /// In zh, this message translates to:
  /// **'不加伴奏'**
  String get worksWithoutInstrumental;

  /// No description provided for @noWorksInTab.
  ///
  /// In zh, this message translates to:
  /// **'这个分类下还没有作品'**
  String get noWorksInTab;

  /// No description provided for @searchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜索...'**
  String get searchHint;

  /// No description provided for @noWorks.
  ///
  /// In zh, this message translates to:
  /// **'暂无作品'**
  String get noWorks;

  /// No description provided for @noWorksHint.
  ///
  /// In zh, this message translates to:
  /// **'转换完成后作品会出现在这里'**
  String get noWorksHint;

  /// No description provided for @originalSinging.
  ///
  /// In zh, this message translates to:
  /// **'原版演唱'**
  String get originalSinging;

  /// No description provided for @aiSinging.
  ///
  /// In zh, this message translates to:
  /// **'AI演唱'**
  String get aiSinging;

  /// No description provided for @mixer.
  ///
  /// In zh, this message translates to:
  /// **'混音'**
  String get mixer;

  /// No description provided for @originalAccompaniment.
  ///
  /// In zh, this message translates to:
  /// **'原唱伴奏'**
  String get originalAccompaniment;

  /// No description provided for @originalVocals.
  ///
  /// In zh, this message translates to:
  /// **'原唱人声'**
  String get originalVocals;

  /// No description provided for @aiAccompaniment.
  ///
  /// In zh, this message translates to:
  /// **'AI伴奏'**
  String get aiAccompaniment;

  /// No description provided for @aiVocals.
  ///
  /// In zh, this message translates to:
  /// **'AI人声'**
  String get aiVocals;

  /// No description provided for @instrumental.
  ///
  /// In zh, this message translates to:
  /// **'伴奏'**
  String get instrumental;

  /// No description provided for @lyricsSyncTitle.
  ///
  /// In zh, this message translates to:
  /// **'歌词同步'**
  String get lyricsSyncTitle;

  /// No description provided for @lyricsSyncHint.
  ///
  /// In zh, this message translates to:
  /// **'即将推出'**
  String get lyricsSyncHint;

  /// No description provided for @playAll.
  ///
  /// In zh, this message translates to:
  /// **'播放全部'**
  String get playAll;

  /// No description provided for @originalTrack.
  ///
  /// In zh, this message translates to:
  /// **'原始音轨'**
  String get originalTrack;

  /// No description provided for @originalTrackDesc.
  ///
  /// In zh, this message translates to:
  /// **'提供你想保留的声音'**
  String get originalTrackDesc;

  /// No description provided for @targetMelody.
  ///
  /// In zh, this message translates to:
  /// **'目标旋律'**
  String get targetMelody;

  /// No description provided for @targetMelodyDesc.
  ///
  /// In zh, this message translates to:
  /// **'将旋律转换为上方的声音'**
  String get targetMelodyDesc;

  /// No description provided for @convert.
  ///
  /// In zh, this message translates to:
  /// **'开始转换'**
  String get convert;

  /// No description provided for @converting.
  ///
  /// In zh, this message translates to:
  /// **'转换中...'**
  String get converting;

  /// No description provided for @separating.
  ///
  /// In zh, this message translates to:
  /// **'分离中...'**
  String get separating;

  /// No description provided for @newConversion.
  ///
  /// In zh, this message translates to:
  /// **'新建转换'**
  String get newConversion;

  /// No description provided for @tuning.
  ///
  /// In zh, this message translates to:
  /// **'调音'**
  String get tuning;

  /// No description provided for @worksList.
  ///
  /// In zh, this message translates to:
  /// **'作品列表'**
  String get worksList;

  /// No description provided for @localConvert.
  ///
  /// In zh, this message translates to:
  /// **'本地翻唱'**
  String get localConvert;

  /// No description provided for @creationCenter.
  ///
  /// In zh, this message translates to:
  /// **'创作中心'**
  String get creationCenter;

  /// No description provided for @creationProgress.
  ///
  /// In zh, this message translates to:
  /// **'创作进度'**
  String get creationProgress;

  /// No description provided for @modelSwitch.
  ///
  /// In zh, this message translates to:
  /// **'模型切换'**
  String get modelSwitch;

  /// No description provided for @toneCard.
  ///
  /// In zh, this message translates to:
  /// **'音色卡片'**
  String get toneCard;

  /// No description provided for @lyricsEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get lyricsEdit;

  /// No description provided for @techSupport.
  ///
  /// In zh, this message translates to:
  /// **'技术支持'**
  String get techSupport;

  /// No description provided for @voiceSeparation.
  ///
  /// In zh, this message translates to:
  /// **'人声分离'**
  String get voiceSeparation;

  /// No description provided for @parameters.
  ///
  /// In zh, this message translates to:
  /// **'参数设置'**
  String get parameters;

  /// No description provided for @extractVocals.
  ///
  /// In zh, this message translates to:
  /// **'转换前提取人声'**
  String get extractVocals;

  /// No description provided for @model.
  ///
  /// In zh, this message translates to:
  /// **'模型'**
  String get model;

  /// No description provided for @postprocessing.
  ///
  /// In zh, this message translates to:
  /// **'后处理'**
  String get postprocessing;

  /// No description provided for @pitchShift.
  ///
  /// In zh, this message translates to:
  /// **'音调'**
  String get pitchShift;

  /// No description provided for @speed.
  ///
  /// In zh, this message translates to:
  /// **'速度'**
  String get speed;

  /// No description provided for @advanced.
  ///
  /// In zh, this message translates to:
  /// **'高级'**
  String get advanced;

  /// No description provided for @diffusionSteps.
  ///
  /// In zh, this message translates to:
  /// **'扩散步数'**
  String get diffusionSteps;

  /// No description provided for @cfgRate.
  ///
  /// In zh, this message translates to:
  /// **'CFG强度'**
  String get cfgRate;

  /// No description provided for @autoF0Adjust.
  ///
  /// In zh, this message translates to:
  /// **'自动调音'**
  String get autoF0Adjust;

  /// No description provided for @autoF0Desc.
  ///
  /// In zh, this message translates to:
  /// **'自动对齐目标声音的音高'**
  String get autoF0Desc;

  /// No description provided for @semitones.
  ///
  /// In zh, this message translates to:
  /// **'半音'**
  String get semitones;

  /// No description provided for @none.
  ///
  /// In zh, this message translates to:
  /// **'无'**
  String get none;

  /// No description provided for @denoise.
  ///
  /// In zh, this message translates to:
  /// **'降噪'**
  String get denoise;

  /// No description provided for @deecho.
  ///
  /// In zh, this message translates to:
  /// **'去回声'**
  String get deecho;

  /// No description provided for @denoisePlusDeecho.
  ///
  /// In zh, this message translates to:
  /// **'降噪+去回声'**
  String get denoisePlusDeecho;

  /// No description provided for @featuredDemo.
  ///
  /// In zh, this message translates to:
  /// **'精选引擎示例'**
  String get featuredDemo;

  /// No description provided for @royaltyFreeBeats.
  ///
  /// In zh, this message translates to:
  /// **'无版权 Beats'**
  String get royaltyFreeBeats;

  /// No description provided for @preview.
  ///
  /// In zh, this message translates to:
  /// **'试听'**
  String get preview;

  /// No description provided for @voiceLibrary.
  ///
  /// In zh, this message translates to:
  /// **'我的音色'**
  String get voiceLibrary;

  /// No description provided for @noSavedVoices.
  ///
  /// In zh, this message translates to:
  /// **'暂无保存的音色'**
  String get noSavedVoices;

  /// No description provided for @addVoiceHint.
  ///
  /// In zh, this message translates to:
  /// **'添加音色参考以快速复用'**
  String get addVoiceHint;

  /// No description provided for @addVoice.
  ///
  /// In zh, this message translates to:
  /// **'添加音色'**
  String get addVoice;

  /// No description provided for @nameVoice.
  ///
  /// In zh, this message translates to:
  /// **'命名音色'**
  String get nameVoice;

  /// No description provided for @voiceName.
  ///
  /// In zh, this message translates to:
  /// **'音色名称'**
  String get voiceName;

  /// No description provided for @save.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get delete;

  /// No description provided for @rename.
  ///
  /// In zh, this message translates to:
  /// **'重命名'**
  String get rename;

  /// No description provided for @deleteVoice.
  ///
  /// In zh, this message translates to:
  /// **'删除音色？'**
  String get deleteVoice;

  /// No description provided for @deleteVoiceMsg.
  ///
  /// In zh, this message translates to:
  /// **'从音色库中移除\"{name}\"？'**
  String deleteVoiceMsg(String name);

  /// No description provided for @noHistory.
  ///
  /// In zh, this message translates to:
  /// **'暂无历史'**
  String get noHistory;

  /// No description provided for @historyHint.
  ///
  /// In zh, this message translates to:
  /// **'转换完成后会出现在这里'**
  String get historyHint;

  /// No description provided for @clearAll.
  ///
  /// In zh, this message translates to:
  /// **'清空全部'**
  String get clearAll;

  /// No description provided for @clearAllConfirm.
  ///
  /// In zh, this message translates to:
  /// **'清空所有历史？'**
  String get clearAllConfirm;

  /// No description provided for @clearAllHint.
  ///
  /// In zh, this message translates to:
  /// **'将删除所有已保存的转换记录。'**
  String get clearAllHint;

  /// No description provided for @audioDeleted.
  ///
  /// In zh, this message translates to:
  /// **'音频已删除'**
  String get audioDeleted;

  /// No description provided for @saveAs.
  ///
  /// In zh, this message translates to:
  /// **'另存为'**
  String get saveAs;

  /// No description provided for @savedTo.
  ///
  /// In zh, this message translates to:
  /// **'已保存到 {name}'**
  String savedTo(String name);

  /// No description provided for @result.
  ///
  /// In zh, this message translates to:
  /// **'结果'**
  String get result;

  /// No description provided for @clear.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get clear;

  /// No description provided for @volume.
  ///
  /// In zh, this message translates to:
  /// **'音量'**
  String get volume;

  /// No description provided for @lyricsToggle.
  ///
  /// In zh, this message translates to:
  /// **'歌词'**
  String get lyricsToggle;

  /// No description provided for @prevTrack.
  ///
  /// In zh, this message translates to:
  /// **'上一曲'**
  String get prevTrack;

  /// No description provided for @nextTrack.
  ///
  /// In zh, this message translates to:
  /// **'下一曲'**
  String get nextTrack;

  /// No description provided for @playPause.
  ///
  /// In zh, this message translates to:
  /// **'播放/暂停'**
  String get playPause;

  /// No description provided for @noLyrics.
  ///
  /// In zh, this message translates to:
  /// **'纯音乐，请欣赏'**
  String get noLyrics;

  /// No description provided for @playerMode.
  ///
  /// In zh, this message translates to:
  /// **'播放器模式'**
  String get playerMode;

  /// No description provided for @publish.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get publish;

  /// No description provided for @publishWork.
  ///
  /// In zh, this message translates to:
  /// **'保存作品'**
  String get publishWork;

  /// No description provided for @workTitle.
  ///
  /// In zh, this message translates to:
  /// **'作品标题'**
  String get workTitle;

  /// No description provided for @publishing.
  ///
  /// In zh, this message translates to:
  /// **'发布中...'**
  String get publishing;

  /// No description provided for @publishSuccess.
  ///
  /// In zh, this message translates to:
  /// **'已保存到作品'**
  String get publishSuccess;

  /// No description provided for @published.
  ///
  /// In zh, this message translates to:
  /// **'已保存'**
  String get published;

  /// No description provided for @deleteWork.
  ///
  /// In zh, this message translates to:
  /// **'删除作品？'**
  String get deleteWork;

  /// No description provided for @deleteWorkHint.
  ///
  /// In zh, this message translates to:
  /// **'将删除此作品记录'**
  String get deleteWorkHint;

  /// No description provided for @noWorksPublishHint.
  ///
  /// In zh, this message translates to:
  /// **'在历史记录中保存作品后会出现在这里'**
  String get noWorksPublishHint;

  /// No description provided for @retry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  /// No description provided for @noCreditsTitle.
  ///
  /// In zh, this message translates to:
  /// **'积分不足'**
  String get noCreditsTitle;

  /// No description provided for @noCreditsSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'您的转换积分已用完，请升级套餐'**
  String get noCreditsSubtitle;

  /// No description provided for @conversionFailed.
  ///
  /// In zh, this message translates to:
  /// **'转换失败'**
  String get conversionFailed;

  /// No description provided for @streamEndedUnexpectedly.
  ///
  /// In zh, this message translates to:
  /// **'连接意外中断，请重试'**
  String get streamEndedUnexpectedly;

  /// No description provided for @errCudaOom.
  ///
  /// In zh, this message translates to:
  /// **'显存不足（CUDA OOM），请缩短音频或关闭其他占用显存的程序'**
  String get errCudaOom;

  /// No description provided for @errModelMissing.
  ///
  /// In zh, this message translates to:
  /// **'模型文件缺失，请重新安装本地引擎'**
  String get errModelMissing;

  /// No description provided for @errSeparationFailed.
  ///
  /// In zh, this message translates to:
  /// **'人声分离失败'**
  String get errSeparationFailed;

  /// No description provided for @errDouyinInvalidUrl.
  ///
  /// In zh, this message translates to:
  /// **'无法解析抖音链接，请检查链接是否正确'**
  String get errDouyinInvalidUrl;

  /// No description provided for @errDouyinCookieMissing.
  ///
  /// In zh, this message translates to:
  /// **'无法从浏览器获取抖音 Cookie。请在 Chrome/Edge 登录 www.douyin.com 后重试'**
  String get errDouyinCookieMissing;

  /// No description provided for @errDouyinCookieExpired.
  ///
  /// In zh, this message translates to:
  /// **'抖音 Cookie 已过期，请在浏览器中重新登录后重试'**
  String get errDouyinCookieExpired;

  /// No description provided for @errDouyinDetailFailed.
  ///
  /// In zh, this message translates to:
  /// **'获取视频信息失败'**
  String get errDouyinDetailFailed;

  /// No description provided for @errDouyinDownloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'下载或提取音频失败'**
  String get errDouyinDownloadFailed;

  /// No description provided for @errDouyinExtractFailed.
  ///
  /// In zh, this message translates to:
  /// **'抖音导入失败'**
  String get errDouyinExtractFailed;

  /// No description provided for @progressResolvingLink.
  ///
  /// In zh, this message translates to:
  /// **'正在解析链接...'**
  String get progressResolvingLink;

  /// No description provided for @progressFetchingCookie.
  ///
  /// In zh, this message translates to:
  /// **'正在获取 Cookie...'**
  String get progressFetchingCookie;

  /// No description provided for @progressFetchingDetail.
  ///
  /// In zh, this message translates to:
  /// **'正在获取视频信息...'**
  String get progressFetchingDetail;

  /// No description provided for @progressDownloadingVideo.
  ///
  /// In zh, this message translates to:
  /// **'正在下载视频...'**
  String get progressDownloadingVideo;

  /// No description provided for @progressExtractingAudio.
  ///
  /// In zh, this message translates to:
  /// **'正在提取音频...'**
  String get progressExtractingAudio;

  /// No description provided for @progressPostprocessing.
  ///
  /// In zh, this message translates to:
  /// **'正在后处理人声...'**
  String get progressPostprocessing;

  /// No description provided for @fromDouyin.
  ///
  /// In zh, this message translates to:
  /// **'导入本地音视频'**
  String get fromDouyin;

  /// No description provided for @douyinImportTitle.
  ///
  /// In zh, this message translates to:
  /// **'导入本地音视频'**
  String get douyinImportTitle;

  /// No description provided for @douyinLinkHint.
  ///
  /// In zh, this message translates to:
  /// **'选择本机音频或视频文件...'**
  String get douyinLinkHint;

  /// No description provided for @pasteFromClipboard.
  ///
  /// In zh, this message translates to:
  /// **'从剪贴板粘贴'**
  String get pasteFromClipboard;

  /// No description provided for @startImport.
  ///
  /// In zh, this message translates to:
  /// **'开始导入'**
  String get startImport;

  /// No description provided for @importing.
  ///
  /// In zh, this message translates to:
  /// **'导入中...'**
  String get importing;

  /// No description provided for @importSuccess.
  ///
  /// In zh, this message translates to:
  /// **'导入成功: {title}'**
  String importSuccess(String title);

  /// No description provided for @unknownTitle.
  ///
  /// In zh, this message translates to:
  /// **'未知标题'**
  String get unknownTitle;

  /// No description provided for @douyinTrackName.
  ///
  /// In zh, this message translates to:
  /// **'抖音 - {title}'**
  String douyinTrackName(String title);

  /// No description provided for @douyinTrackNameWithAuthor.
  ///
  /// In zh, this message translates to:
  /// **'抖音 - {title} - {author}'**
  String douyinTrackNameWithAuthor(String title, String author);

  /// No description provided for @loginDouyinInBrowser.
  ///
  /// In zh, this message translates to:
  /// **'去浏览器登录抖音'**
  String get loginDouyinInBrowser;

  /// No description provided for @error.
  ///
  /// In zh, this message translates to:
  /// **'错误'**
  String get error;

  /// No description provided for @loadFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载失败'**
  String get loadFailed;

  /// No description provided for @settings.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settings;

  /// No description provided for @language.
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get language;

  /// No description provided for @chinese.
  ///
  /// In zh, this message translates to:
  /// **'中文'**
  String get chinese;

  /// No description provided for @english.
  ///
  /// In zh, this message translates to:
  /// **'英文'**
  String get english;

  /// No description provided for @ok.
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get ok;

  /// No description provided for @taskQueue.
  ///
  /// In zh, this message translates to:
  /// **'处理队列'**
  String get taskQueue;

  /// No description provided for @clearCompleted.
  ///
  /// In zh, this message translates to:
  /// **'清除已完成'**
  String get clearCompleted;

  /// No description provided for @noTasks.
  ///
  /// In zh, this message translates to:
  /// **'暂无任务'**
  String get noTasks;

  /// No description provided for @taskPending.
  ///
  /// In zh, this message translates to:
  /// **'等待中'**
  String get taskPending;

  /// No description provided for @taskRunning.
  ///
  /// In zh, this message translates to:
  /// **'处理中...'**
  String get taskRunning;

  /// No description provided for @taskDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get taskDone;

  /// No description provided for @taskFailed.
  ///
  /// In zh, this message translates to:
  /// **'失败（已用原始音频保存）'**
  String get taskFailed;

  /// No description provided for @enhanceDone.
  ///
  /// In zh, this message translates to:
  /// **'音质提升完成'**
  String get enhanceDone;

  /// No description provided for @enhanceFailed.
  ///
  /// In zh, this message translates to:
  /// **'音质提升失败'**
  String get enhanceFailed;

  /// No description provided for @enhanceNoAudioData.
  ///
  /// In zh, this message translates to:
  /// **'未收到任何音频数据'**
  String get enhanceNoAudioData;

  /// No description provided for @audioFileMissing.
  ///
  /// In zh, this message translates to:
  /// **'音频文件不存在: {path}'**
  String audioFileMissing(String path);

  /// No description provided for @searchVoicesOrWorks.
  ///
  /// In zh, this message translates to:
  /// **'搜索音色或作品...'**
  String get searchVoicesOrWorks;

  /// No description provided for @chooseSource.
  ///
  /// In zh, this message translates to:
  /// **'选择来源'**
  String get chooseSource;

  /// No description provided for @uploadFromLocal.
  ///
  /// In zh, this message translates to:
  /// **'从本地上传'**
  String get uploadFromLocal;

  /// No description provided for @chooseFromLibrary.
  ///
  /// In zh, this message translates to:
  /// **'从音色库选择'**
  String get chooseFromLibrary;

  /// No description provided for @audioEnhance.
  ///
  /// In zh, this message translates to:
  /// **'音质增强'**
  String get audioEnhance;

  /// No description provided for @pureVocal.
  ///
  /// In zh, this message translates to:
  /// **'纯人声'**
  String get pureVocal;

  /// No description provided for @useThisVoice.
  ///
  /// In zh, this message translates to:
  /// **'使用此音色'**
  String get useThisVoice;

  /// No description provided for @pause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get pause;

  /// No description provided for @chooseVoice.
  ///
  /// In zh, this message translates to:
  /// **'选择音色'**
  String get chooseVoice;

  /// No description provided for @audioTypeConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'音频类型确认'**
  String get audioTypeConfirmTitle;

  /// No description provided for @audioTypeConfirmBody.
  ///
  /// In zh, this message translates to:
  /// **'你上传的音频是纯人声（无伴奏）吗？\n\n如果不确定，建议重新添加时勾选「音质提升」自动提取人声。'**
  String get audioTypeConfirmBody;

  /// No description provided for @hasAccompaniment.
  ///
  /// In zh, this message translates to:
  /// **'否，含有伴奏'**
  String get hasAccompaniment;

  /// No description provided for @isPureVocalChoice.
  ///
  /// In zh, this message translates to:
  /// **'是，纯人声'**
  String get isPureVocalChoice;

  /// No description provided for @voiceAdded.
  ///
  /// In zh, this message translates to:
  /// **'已添加'**
  String get voiceAdded;

  /// No description provided for @addVoiceFailed.
  ///
  /// In zh, this message translates to:
  /// **'添加音色失败: {error}'**
  String addVoiceFailed(String error);

  /// No description provided for @addVoiceTipBody.
  ///
  /// In zh, this message translates to:
  /// **'建议提供干净的人声（无伴奏、无明显噪音）以获得最佳转换效果。如果音频含有伴奏或噪音，请勾选下方「音质提升」自动提取纯人声。'**
  String get addVoiceTipBody;

  /// No description provided for @voiceSource.
  ///
  /// In zh, this message translates to:
  /// **'声音来源'**
  String get voiceSource;

  /// No description provided for @uploadAudio.
  ///
  /// In zh, this message translates to:
  /// **'上传音频'**
  String get uploadAudio;

  /// No description provided for @recordRealtime.
  ///
  /// In zh, this message translates to:
  /// **'实时录音'**
  String get recordRealtime;

  /// No description provided for @recording.
  ///
  /// In zh, this message translates to:
  /// **'录音中...'**
  String get recording;

  /// No description provided for @stopWithCountdown.
  ///
  /// In zh, this message translates to:
  /// **'停止 ({seconds}s)'**
  String stopWithCountdown(int seconds);

  /// No description provided for @recordedClip.
  ///
  /// In zh, this message translates to:
  /// **'录音片段 ({seconds}s)'**
  String recordedClip(int seconds);

  /// No description provided for @myRecording.
  ///
  /// In zh, this message translates to:
  /// **'我的录音'**
  String get myRecording;

  /// No description provided for @fileSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选择: {name}'**
  String fileSelected(String name);

  /// No description provided for @pickFileFailed.
  ///
  /// In zh, this message translates to:
  /// **'选择文件失败: {error}'**
  String pickFileFailed(String error);

  /// No description provided for @noMicPermission.
  ///
  /// In zh, this message translates to:
  /// **'没有麦克风权限，请在系统设置中允许'**
  String get noMicPermission;

  /// No description provided for @recordFailed.
  ///
  /// In zh, this message translates to:
  /// **'录音失败: {error}'**
  String recordFailed(String error);

  /// No description provided for @stopRecordFailed.
  ///
  /// In zh, this message translates to:
  /// **'停止录音失败: {error}'**
  String stopRecordFailed(String error);

  /// No description provided for @enterVoiceName.
  ///
  /// In zh, this message translates to:
  /// **'请输入音色名称'**
  String get enterVoiceName;

  /// No description provided for @uploadOrRecordFirst.
  ///
  /// In zh, this message translates to:
  /// **'请上传或录制音频'**
  String get uploadOrRecordFirst;

  /// No description provided for @enhanceCheckboxTitle.
  ///
  /// In zh, this message translates to:
  /// **'音质提升'**
  String get enhanceCheckboxTitle;

  /// No description provided for @enhanceCheckboxDesc.
  ///
  /// In zh, this message translates to:
  /// **'降噪、回声消除、人声提取（处理需要一定时间）'**
  String get enhanceCheckboxDesc;

  /// No description provided for @voiceTags.
  ///
  /// In zh, this message translates to:
  /// **'音色标签'**
  String get voiceTags;

  /// No description provided for @tagHighPitch.
  ///
  /// In zh, this message translates to:
  /// **'高音'**
  String get tagHighPitch;

  /// No description provided for @tagLowPitch.
  ///
  /// In zh, this message translates to:
  /// **'低音'**
  String get tagLowPitch;

  /// No description provided for @tagMixed.
  ///
  /// In zh, this message translates to:
  /// **'混合'**
  String get tagMixed;

  /// No description provided for @tagMale.
  ///
  /// In zh, this message translates to:
  /// **'男声'**
  String get tagMale;

  /// No description provided for @tagFemale.
  ///
  /// In zh, this message translates to:
  /// **'女声'**
  String get tagFemale;

  /// No description provided for @tagChild.
  ///
  /// In zh, this message translates to:
  /// **'童声'**
  String get tagChild;

  /// No description provided for @engineOutdatedTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地引擎需要更新'**
  String get engineOutdatedTitle;

  /// No description provided for @engineOutdatedSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'引擎版本过旧，部分功能可能不可用。'**
  String get engineOutdatedSubtitle;

  /// No description provided for @engineFailSpawn.
  ///
  /// In zh, this message translates to:
  /// **'引擎进程启动失败'**
  String get engineFailSpawn;

  /// No description provided for @engineFailTimeout.
  ///
  /// In zh, this message translates to:
  /// **'引擎启动超时（模型加载过久或端口被占用）'**
  String get engineFailTimeout;

  /// No description provided for @engineFailCrashed.
  ///
  /// In zh, this message translates to:
  /// **'引擎反复崩溃，已停止重试'**
  String get engineFailCrashed;

  /// No description provided for @installDoneMsg.
  ///
  /// In zh, this message translates to:
  /// **'引擎安装完成'**
  String get installDoneMsg;

  /// No description provided for @installFailedMsg.
  ///
  /// In zh, this message translates to:
  /// **'安装失败：{error}'**
  String installFailedMsg(String error);

  /// No description provided for @localMediaImportHint.
  ///
  /// In zh, this message translates to:
  /// **'选择本机音频或视频文件，音频提取完全在此设备上完成。'**
  String get localMediaImportHint;

  /// No description provided for @errAudioExtractFailed.
  ///
  /// In zh, this message translates to:
  /// **'无法从本地文件提取音频'**
  String get errAudioExtractFailed;

  /// No description provided for @targetLibrary.
  ///
  /// In zh, this message translates to:
  /// **'目标曲库'**
  String get targetLibrary;

  /// No description provided for @targetLibraryHint.
  ///
  /// In zh, this message translates to:
  /// **'上传目标歌曲，可选择是否在本机分离人声和伴奏。'**
  String get targetLibraryHint;

  /// No description provided for @addTarget.
  ///
  /// In zh, this message translates to:
  /// **'添加目标歌曲'**
  String get addTarget;

  /// No description provided for @noTargets.
  ///
  /// In zh, this message translates to:
  /// **'暂无目标歌曲'**
  String get noTargets;

  /// No description provided for @noTargetsHint.
  ///
  /// In zh, this message translates to:
  /// **'上传一首歌，生成可复用的目标旋律模板。'**
  String get noTargetsHint;

  /// No description provided for @targetName.
  ///
  /// In zh, this message translates to:
  /// **'目标歌曲名称'**
  String get targetName;

  /// No description provided for @targetNameHint.
  ///
  /// In zh, this message translates to:
  /// **'输入名称'**
  String get targetNameHint;

  /// No description provided for @targetUploadTip.
  ///
  /// In zh, this message translates to:
  /// **'可以选择是否在本机分离人声和伴奏；如果上传的已经是干净人声，直接保存即可。'**
  String get targetUploadTip;

  /// No description provided for @targetPreparing.
  ///
  /// In zh, this message translates to:
  /// **'准备处理...'**
  String get targetPreparing;

  /// No description provided for @targetProcessing.
  ///
  /// In zh, this message translates to:
  /// **'正在分离人声和伴奏...'**
  String get targetProcessing;

  /// No description provided for @targetAdded.
  ///
  /// In zh, this message translates to:
  /// **'已加入目标曲库'**
  String get targetAdded;

  /// No description provided for @targetAddFailed.
  ///
  /// In zh, this message translates to:
  /// **'目标歌曲处理失败: {error}'**
  String targetAddFailed(String error);

  /// No description provided for @chooseFromTargets.
  ///
  /// In zh, this message translates to:
  /// **'从目标曲库选择'**
  String get chooseFromTargets;

  /// No description provided for @useTarget.
  ///
  /// In zh, this message translates to:
  /// **'用于调音'**
  String get useTarget;

  /// No description provided for @deleteTarget.
  ///
  /// In zh, this message translates to:
  /// **'删除目标歌曲？'**
  String get deleteTarget;

  /// No description provided for @deleteTargetMsg.
  ///
  /// In zh, this message translates to:
  /// **'从目标曲库中移除\"{name}\"？'**
  String deleteTargetMsg(String name);

  /// No description provided for @targetNoAudio.
  ///
  /// In zh, this message translates to:
  /// **'引擎没有返回可用的音频。'**
  String get targetNoAudio;

  /// No description provided for @targetUpload.
  ///
  /// In zh, this message translates to:
  /// **'上传目标歌曲'**
  String get targetUpload;

  /// No description provided for @targetUploadRequired.
  ///
  /// In zh, this message translates to:
  /// **'请输入名称并选择音频文件。'**
  String get targetUploadRequired;

  /// No description provided for @targetVocals.
  ///
  /// In zh, this message translates to:
  /// **'仅人声'**
  String get targetVocals;

  /// No description provided for @targetVocalsAndInstrumental.
  ///
  /// In zh, this message translates to:
  /// **'人声 + 伴奏'**
  String get targetVocalsAndInstrumental;

  /// No description provided for @targetSeparate.
  ///
  /// In zh, this message translates to:
  /// **'分离人声和伴奏'**
  String get targetSeparate;

  /// No description provided for @targetSeparateHint.
  ///
  /// In zh, this message translates to:
  /// **'完整歌曲请勾选；已经是干净人声则不需要。'**
  String get targetSeparateHint;

  /// No description provided for @mergeInstrumental.
  ///
  /// In zh, this message translates to:
  /// **'合并目标伴奏'**
  String get mergeInstrumental;

  /// No description provided for @mergeInstrumentalHint.
  ///
  /// In zh, this message translates to:
  /// **'勾选后会额外生成一版翻唱人声 + 目标伴奏的成品。'**
  String get mergeInstrumentalHint;

  /// No description provided for @withInstrumental.
  ///
  /// In zh, this message translates to:
  /// **'含伴奏'**
  String get withInstrumental;

  /// No description provided for @previewVocals.
  ///
  /// In zh, this message translates to:
  /// **'试听人声'**
  String get previewVocals;

  /// No description provided for @previewInstrumental.
  ///
  /// In zh, this message translates to:
  /// **'试听伴奏'**
  String get previewInstrumental;

  /// No description provided for @separationMode.
  ///
  /// In zh, this message translates to:
  /// **'分离方式'**
  String get separationMode;

  /// No description provided for @separationStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准：MDX-NET + 降噪/去回声'**
  String get separationStandard;

  /// No description provided for @separationHighQuality.
  ///
  /// In zh, this message translates to:
  /// **'高质量：BS-RoFormer（更慢）'**
  String get separationHighQuality;

  /// No description provided for @separationRaw.
  ///
  /// In zh, this message translates to:
  /// **'原声：MDX-NET，不做后处理'**
  String get separationRaw;

  /// No description provided for @targetEngineUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'本机引擎未运行或未安装。请在设置中安装/启动引擎，或取消勾选“分离人声和伴奏”；干净人声可直接保存。'**
  String get targetEngineUnavailable;

  /// No description provided for @engineFailHint.
  ///
  /// In zh, this message translates to:
  /// **'稍后重试，或前往设置重新下载引擎。'**
  String get engineFailHint;

  /// No description provided for @engineSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'本地 AI 引擎'**
  String get engineSectionTitle;

  /// No description provided for @engineSectionDesc.
  ///
  /// In zh, this message translates to:
  /// **'所有声音转换与伴奏分离均在本机完成，音频不会上传云端。'**
  String get engineSectionDesc;

  /// No description provided for @engineStateReady.
  ///
  /// In zh, this message translates to:
  /// **'引擎已就绪'**
  String get engineStateReady;

  /// No description provided for @engineStateStarting.
  ///
  /// In zh, this message translates to:
  /// **'正在加载模型...'**
  String get engineStateStarting;

  /// No description provided for @engineStateMissing.
  ///
  /// In zh, this message translates to:
  /// **'尚未初始化引擎与模型'**
  String get engineStateMissing;

  /// No description provided for @engineSetupTitle.
  ///
  /// In zh, this message translates to:
  /// **'正在准备本地 AI 引擎'**
  String get engineSetupTitle;

  /// No description provided for @engineSetupSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'首次使用需下载推理环境与模型资源（支持断点续传，下载完成后永久离线可用）。'**
  String get engineSetupSubtitle;

  /// No description provided for @engineSetupFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'引擎资源下载失败'**
  String get engineSetupFailedTitle;

  /// No description provided for @enginePhasePreparing.
  ///
  /// In zh, this message translates to:
  /// **'正在获取资源清单...'**
  String get enginePhasePreparing;

  /// No description provided for @enginePhaseExtract.
  ///
  /// In zh, this message translates to:
  /// **'正在解压并配置运行环境...'**
  String get enginePhaseExtract;

  /// No description provided for @enginePhaseCopy.
  ///
  /// In zh, this message translates to:
  /// **'正在校验并导入离线包 ({done}/{total})...'**
  String enginePhaseCopy(int done, int total);

  /// No description provided for @engineDownloadOnline.
  ///
  /// In zh, this message translates to:
  /// **'在线下载 / 修复'**
  String get engineDownloadOnline;

  /// No description provided for @engineImportOffline.
  ///
  /// In zh, this message translates to:
  /// **'导入本地离线包'**
  String get engineImportOffline;

  /// No description provided for @engineRunInBackground.
  ///
  /// In zh, this message translates to:
  /// **'后台下载'**
  String get engineRunInBackground;

  /// No description provided for @enginePickManifestTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择离线包 manifest.json'**
  String get enginePickManifestTitle;

  /// No description provided for @progressSeparatingSource.
  ///
  /// In zh, this message translates to:
  /// **'正在提取原始音轨人声...'**
  String get progressSeparatingSource;

  /// No description provided for @progressSeparatingTarget.
  ///
  /// In zh, this message translates to:
  /// **'正在提取目标旋律人声...'**
  String get progressSeparatingTarget;

  /// No description provided for @progressStartingConversion.
  ///
  /// In zh, this message translates to:
  /// **'正在启动声音转换...'**
  String get progressStartingConversion;

  /// No description provided for @progressConvertingChunks.
  ///
  /// In zh, this message translates to:
  /// **'正在转换声音（已完成 {count} 段）...'**
  String progressConvertingChunks(int count);

  /// No description provided for @progressMixingInstrumental.
  ///
  /// In zh, this message translates to:
  /// **'正在合成目标伴奏...'**
  String get progressMixingInstrumental;

  /// No description provided for @taskKindEnhance.
  ///
  /// In zh, this message translates to:
  /// **'音色增强'**
  String get taskKindEnhance;

  /// No description provided for @taskKindTarget.
  ///
  /// In zh, this message translates to:
  /// **'曲库分离'**
  String get taskKindTarget;

  /// No description provided for @taskKindConvert.
  ///
  /// In zh, this message translates to:
  /// **'调音转换'**
  String get taskKindConvert;

  /// No description provided for @taskKindExtract.
  ///
  /// In zh, this message translates to:
  /// **'音频提取'**
  String get taskKindExtract;

  /// No description provided for @taskKindEngine.
  ///
  /// In zh, this message translates to:
  /// **'引擎下载'**
  String get taskKindEngine;

  /// No description provided for @taskFailedGeneral.
  ///
  /// In zh, this message translates to:
  /// **'失败'**
  String get taskFailedGeneral;

  /// No description provided for @conversionDone.
  ///
  /// In zh, this message translates to:
  /// **'转换完成'**
  String get conversionDone;

  /// No description provided for @playQueue.
  ///
  /// In zh, this message translates to:
  /// **'播放队列'**
  String get playQueue;

  /// No description provided for @playQueueCount.
  ///
  /// In zh, this message translates to:
  /// **'播放队列 ({count})'**
  String playQueueCount(int count);

  /// No description provided for @playNext.
  ///
  /// In zh, this message translates to:
  /// **'下一首播放'**
  String get playNext;

  /// No description provided for @addedToPlayNext.
  ///
  /// In zh, this message translates to:
  /// **'已加入下一首播放'**
  String get addedToPlayNext;

  /// No description provided for @removeFromQueue.
  ///
  /// In zh, this message translates to:
  /// **'从队列移除'**
  String get removeFromQueue;

  /// No description provided for @clearQueue.
  ///
  /// In zh, this message translates to:
  /// **'清空队列'**
  String get clearQueue;

  /// No description provided for @emptyQueue.
  ///
  /// In zh, this message translates to:
  /// **'播放队列为空'**
  String get emptyQueue;

  /// No description provided for @emptyQueueLoadWorks.
  ///
  /// In zh, this message translates to:
  /// **'加载全部作品'**
  String get emptyQueueLoadWorks;

  /// No description provided for @modeRepeatAll.
  ///
  /// In zh, this message translates to:
  /// **'列表循环'**
  String get modeRepeatAll;

  /// No description provided for @modeRepeatOne.
  ///
  /// In zh, this message translates to:
  /// **'单曲循环'**
  String get modeRepeatOne;

  /// No description provided for @modeShuffle.
  ///
  /// In zh, this message translates to:
  /// **'随机播放'**
  String get modeShuffle;

  /// No description provided for @modeSequential.
  ///
  /// In zh, this message translates to:
  /// **'顺序播放'**
  String get modeSequential;

  /// No description provided for @mute.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get mute;

  /// No description provided for @unmute.
  ///
  /// In zh, this message translates to:
  /// **'取消静音'**
  String get unmute;

  /// No description provided for @playbackSpeed.
  ///
  /// In zh, this message translates to:
  /// **'倍速'**
  String get playbackSpeed;

  /// No description provided for @playbackSpeedTitle.
  ///
  /// In zh, this message translates to:
  /// **'播放倍速 · 氛围调节'**
  String get playbackSpeedTitle;

  /// No description provided for @speedSlowVibe.
  ///
  /// In zh, this message translates to:
  /// **'慢放氛围'**
  String get speedSlowVibe;

  /// No description provided for @speedSlightlySlow.
  ///
  /// In zh, this message translates to:
  /// **'微慢抒情'**
  String get speedSlightlySlow;

  /// No description provided for @speedNormal.
  ///
  /// In zh, this message translates to:
  /// **'原速'**
  String get speedNormal;

  /// No description provided for @speedUpbeat.
  ///
  /// In zh, this message translates to:
  /// **'轻快律动'**
  String get speedUpbeat;

  /// No description provided for @speedFast.
  ///
  /// In zh, this message translates to:
  /// **'倍速'**
  String get speedFast;

  /// No description provided for @speedReset.
  ///
  /// In zh, this message translates to:
  /// **'恢复原速'**
  String get speedReset;

  /// No description provided for @nowPlaying.
  ///
  /// In zh, this message translates to:
  /// **'正在播放'**
  String get nowPlaying;

  /// No description provided for @lyricsTranscribing.
  ///
  /// In zh, this message translates to:
  /// **'正在离线识别歌词...'**
  String get lyricsTranscribing;

  /// No description provided for @lyricsImportLrc.
  ///
  /// In zh, this message translates to:
  /// **'导入 LRC'**
  String get lyricsImportLrc;

  /// No description provided for @lyricsTranscribe.
  ///
  /// In zh, this message translates to:
  /// **'识别歌词'**
  String get lyricsTranscribe;

  /// No description provided for @lyricsRetranscribe.
  ///
  /// In zh, this message translates to:
  /// **'重新识别'**
  String get lyricsRetranscribe;

  /// No description provided for @lyricsClear.
  ///
  /// In zh, this message translates to:
  /// **'清除歌词'**
  String get lyricsClear;

  /// No description provided for @lyricsSourceAi.
  ///
  /// In zh, this message translates to:
  /// **'AI 识别'**
  String get lyricsSourceAi;

  /// No description provided for @lyricsSourceLrc.
  ///
  /// In zh, this message translates to:
  /// **'本地 LRC'**
  String get lyricsSourceLrc;

  /// No description provided for @lyricsSourceEdited.
  ///
  /// In zh, this message translates to:
  /// **'已校正'**
  String get lyricsSourceEdited;

  /// No description provided for @lyricsEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'编辑与校正歌词'**
  String get lyricsEditTitle;

  /// No description provided for @lyricsEditModeLines.
  ///
  /// In zh, this message translates to:
  /// **'逐行校对'**
  String get lyricsEditModeLines;

  /// No description provided for @lyricsEditModeRaw.
  ///
  /// In zh, this message translates to:
  /// **'LRC 原文'**
  String get lyricsEditModeRaw;

  /// No description provided for @lyricsAddLine.
  ///
  /// In zh, this message translates to:
  /// **'添加一行'**
  String get lyricsAddLine;

  /// No description provided for @lyricsShiftAll.
  ///
  /// In zh, this message translates to:
  /// **'整体偏移'**
  String get lyricsShiftAll;

  /// No description provided for @lyricsSetCurrentTime.
  ///
  /// In zh, this message translates to:
  /// **'设为当前播放时间'**
  String get lyricsSetCurrentTime;

  /// No description provided for @lyricsLineTimeBack.
  ///
  /// In zh, this message translates to:
  /// **'提前 0.5 秒'**
  String get lyricsLineTimeBack;

  /// No description provided for @lyricsLineTimeForward.
  ///
  /// In zh, this message translates to:
  /// **'延后 0.5 秒'**
  String get lyricsLineTimeForward;

  /// No description provided for @lyricsDeleteLine.
  ///
  /// In zh, this message translates to:
  /// **'删除此行'**
  String get lyricsDeleteLine;

  /// No description provided for @lyricsLinePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'输入歌词内容...'**
  String get lyricsLinePlaceholder;

  /// No description provided for @lyricsRawPlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'[00:00.00]第一句歌词\n[00:04.20]第二句歌词'**
  String get lyricsRawPlaceholder;

  /// No description provided for @lyricsRawInvalidFormat.
  ///
  /// In zh, this message translates to:
  /// **'未检测到有效时间轴，请使用 [mm:ss.xx]歌词 格式'**
  String get lyricsRawInvalidFormat;

  /// No description provided for @lyricsEmptyEditorHint.
  ///
  /// In zh, this message translates to:
  /// **'暂无歌词，点击「添加一行」或切换到「LRC 原文」粘贴'**
  String get lyricsEmptyEditorHint;

  /// No description provided for @lyricsSaved.
  ///
  /// In zh, this message translates to:
  /// **'歌词已保存'**
  String get lyricsSaved;

  /// No description provided for @lyricsImportFailed.
  ///
  /// In zh, this message translates to:
  /// **'导入 LRC 失败'**
  String get lyricsImportFailed;

  /// No description provided for @lyricsTranscribeFailed.
  ///
  /// In zh, this message translates to:
  /// **'歌词识别失败，请稍后重试'**
  String get lyricsTranscribeFailed;

  /// No description provided for @lyricsHintClickToSeek.
  ///
  /// In zh, this message translates to:
  /// **'点击任意一句歌词可跳转播放'**
  String get lyricsHintClickToSeek;

  /// No description provided for @tunerNameSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'调音用户名称'**
  String get tunerNameSectionTitle;

  /// No description provided for @tunerNameSectionDesc.
  ///
  /// In zh, this message translates to:
  /// **'显示在播放器歌名下方，留空时默认使用系统用户名。'**
  String get tunerNameSectionDesc;

  /// No description provided for @tunerNameHint.
  ///
  /// In zh, this message translates to:
  /// **'输入你的名字或昵称'**
  String get tunerNameHint;

  /// No description provided for @tunerNameSaved.
  ///
  /// In zh, this message translates to:
  /// **'用户名称已保存'**
  String get tunerNameSaved;

  /// No description provided for @targetUploadMore.
  ///
  /// In zh, this message translates to:
  /// **'继续添加音频'**
  String get targetUploadMore;

  /// No description provided for @targetFilesSelected.
  ///
  /// In zh, this message translates to:
  /// **'已选择 {count} 个文件'**
  String targetFilesSelected(int count);

  /// No description provided for @targetFilesRequired.
  ///
  /// In zh, this message translates to:
  /// **'请至少选择一个音频文件。'**
  String get targetFilesRequired;

  /// No description provided for @targetMultiNameHint.
  ///
  /// In zh, this message translates to:
  /// **'批量上传时自动使用文件名作为歌曲名称，可逐个移除。'**
  String get targetMultiNameHint;

  /// No description provided for @targetClearSelection.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get targetClearSelection;

  /// No description provided for @targetAddedMultiple.
  ///
  /// In zh, this message translates to:
  /// **'已加入 {count} 首目标歌曲'**
  String targetAddedMultiple(int count);

  /// No description provided for @targetQueuedMultiple.
  ///
  /// In zh, this message translates to:
  /// **'已将 {count} 首歌曲加入分离队列'**
  String targetQueuedMultiple(int count);

  /// No description provided for @targetPartialAddFailed.
  ///
  /// In zh, this message translates to:
  /// **'成功 {ok} 首，失败 {failed} 首'**
  String targetPartialAddFailed(int ok, int failed);

  /// No description provided for @targetQueueRemaining.
  ///
  /// In zh, this message translates to:
  /// **'（队列中还有 {count} 首等待处理）'**
  String targetQueueRemaining(int count);

  /// No description provided for @targetSaveCount.
  ///
  /// In zh, this message translates to:
  /// **'保存 ({count})'**
  String targetSaveCount(int count);

  /// No description provided for @targetQueueCount.
  ///
  /// In zh, this message translates to:
  /// **'加入队列 ({count})'**
  String targetQueueCount(int count);

  /// No description provided for @convertQueued.
  ///
  /// In zh, this message translates to:
  /// **'已加入调音队列'**
  String get convertQueued;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
