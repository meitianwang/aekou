// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get player => 'Player';

  @override
  String get studio => 'Studio';

  @override
  String get library => 'My Voices';

  @override
  String get history => 'History';

  @override
  String get myWorks => 'My Works';

  @override
  String get worksWithInstrumental => 'With instrumental';

  @override
  String get worksWithoutInstrumental => 'No instrumental';

  @override
  String get noWorksInTab => 'No works in this tab';

  @override
  String get searchHint => 'Search...';

  @override
  String get noWorks => 'No works yet';

  @override
  String get noWorksHint => 'Converted tracks will appear here';

  @override
  String get originalSinging => 'Original';

  @override
  String get aiSinging => 'AI Cover';

  @override
  String get mixer => 'Mixer';

  @override
  String get originalAccompaniment => 'Original Accompaniment';

  @override
  String get originalVocals => 'Original Vocals';

  @override
  String get aiAccompaniment => 'AI Accompaniment';

  @override
  String get aiVocals => 'AI Vocals';

  @override
  String get instrumental => 'Instrumental';

  @override
  String get lyricsSyncTitle => 'Lyrics Sync';

  @override
  String get lyricsSyncHint => 'Coming soon';

  @override
  String get playAll => 'Play All';

  @override
  String get originalTrack => 'Original Track';

  @override
  String get originalTrackDesc => 'The voice you want to keep';

  @override
  String get targetMelody => 'Target Melody';

  @override
  String get targetMelodyDesc => 'The melody to convert';

  @override
  String get convert => 'Convert';

  @override
  String get converting => 'Converting...';

  @override
  String get separating => 'Separating...';

  @override
  String get newConversion => 'New Conversion';

  @override
  String get tuning => 'Tuning';

  @override
  String get worksList => 'Works List';

  @override
  String get localConvert => 'Local Cover';

  @override
  String get creationCenter => 'Creation Center';

  @override
  String get creationProgress => 'Progress';

  @override
  String get modelSwitch => 'Model Switch';

  @override
  String get toneCard => 'Tone Card';

  @override
  String get lyricsEdit => 'Edit';

  @override
  String get techSupport => 'Support';

  @override
  String get voiceSeparation => 'Voice Separation';

  @override
  String get parameters => 'Parameters';

  @override
  String get extractVocals => 'Extract vocals before conversion';

  @override
  String get model => 'Model';

  @override
  String get postprocessing => 'Post-processing';

  @override
  String get pitchShift => 'Pitch Shift';

  @override
  String get speed => 'Speed';

  @override
  String get advanced => 'Advanced';

  @override
  String get diffusionSteps => 'Diffusion Steps';

  @override
  String get cfgRate => 'CFG Rate';

  @override
  String get autoF0Adjust => 'Auto F0 Adjust';

  @override
  String get autoF0Desc => 'Auto-align pitch to target voice';

  @override
  String get semitones => 'semitones';

  @override
  String get none => 'None';

  @override
  String get denoise => 'Denoise';

  @override
  String get deecho => 'De-echo';

  @override
  String get denoisePlusDeecho => 'Denoise + De-echo';

  @override
  String get featuredDemo => 'Featured Demos';

  @override
  String get royaltyFreeBeats => 'Royalty-Free';

  @override
  String get preview => 'Preview';

  @override
  String get voiceLibrary => 'My Voices';

  @override
  String get noSavedVoices => 'No saved voices';

  @override
  String get addVoiceHint => 'Add voice references to quickly reuse them';

  @override
  String get addVoice => 'Add Voice';

  @override
  String get nameVoice => 'Name this voice';

  @override
  String get voiceName => 'Voice name';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get rename => 'Rename';

  @override
  String get deleteVoice => 'Delete voice?';

  @override
  String deleteVoiceMsg(String name) {
    return 'Remove \"$name\" from your library?';
  }

  @override
  String get noHistory => 'No history yet';

  @override
  String get historyHint => 'Converted tracks will appear here';

  @override
  String get clearAll => 'Clear All';

  @override
  String get clearAllConfirm => 'Clear All History?';

  @override
  String get clearAllHint => 'This will delete all saved conversions.';

  @override
  String get audioDeleted => 'Audio data deleted';

  @override
  String get saveAs => 'Save As';

  @override
  String savedTo(String name) {
    return 'Saved to $name';
  }

  @override
  String get result => 'Result';

  @override
  String get clear => 'Clear';

  @override
  String get volume => 'Volume';

  @override
  String get lyricsToggle => 'Lyrics';

  @override
  String get prevTrack => 'Previous';

  @override
  String get nextTrack => 'Next';

  @override
  String get playPause => 'Play/Pause';

  @override
  String get noLyrics => 'Instrumental, enjoy';

  @override
  String get playerMode => 'Player Mode';

  @override
  String get publish => 'Save';

  @override
  String get publishWork => 'Save Work';

  @override
  String get workTitle => 'Work Title';

  @override
  String get publishing => 'Publishing...';

  @override
  String get publishSuccess => 'Saved to works';

  @override
  String get published => 'Saved';

  @override
  String get deleteWork => 'Delete work?';

  @override
  String get deleteWorkHint => 'This will remove the work record';

  @override
  String get noWorksPublishHint => 'Save a work from history to see it here';

  @override
  String get retry => 'Retry';

  @override
  String get noCreditsTitle => 'Insufficient Credits';

  @override
  String get noCreditsSubtitle =>
      'Your credits are used up. Please upgrade your plan.';

  @override
  String get conversionFailed => 'Conversion Failed';

  @override
  String get streamEndedUnexpectedly =>
      'Connection ended unexpectedly, please retry';

  @override
  String get errCudaOom =>
      'Out of GPU memory (CUDA OOM). Try shorter audio or free up VRAM.';

  @override
  String get errModelMissing =>
      'Model files missing. Please reinstall the local engine.';

  @override
  String get errSeparationFailed => 'Voice separation failed';

  @override
  String get errDouyinInvalidUrl =>
      'Could not parse the Douyin link. Please check the URL.';

  @override
  String get errDouyinCookieMissing =>
      'Could not read Douyin cookies from your browser. Log in to www.douyin.com in Chrome/Edge and retry.';

  @override
  String get errDouyinCookieExpired =>
      'Douyin cookie expired. Log in again in your browser and retry.';

  @override
  String get errDouyinDetailFailed => 'Failed to fetch video info';

  @override
  String get errDouyinDownloadFailed => 'Failed to download or extract audio';

  @override
  String get errDouyinExtractFailed => 'Douyin import failed';

  @override
  String get progressResolvingLink => 'Resolving link...';

  @override
  String get progressFetchingCookie => 'Fetching cookie...';

  @override
  String get progressFetchingDetail => 'Fetching video info...';

  @override
  String get progressDownloadingVideo => 'Downloading video...';

  @override
  String get progressExtractingAudio => 'Extracting audio...';

  @override
  String get progressPostprocessing => 'Post-processing vocals...';

  @override
  String get fromDouyin => 'Import local media';

  @override
  String get douyinImportTitle => 'Import Local Audio / Video';

  @override
  String get douyinLinkHint => 'Choose a local audio or video file...';

  @override
  String get pasteFromClipboard => 'Paste from Clipboard';

  @override
  String get startImport => 'Start Import';

  @override
  String get importing => 'Importing...';

  @override
  String importSuccess(String title) {
    return 'Imported: $title';
  }

  @override
  String get unknownTitle => 'Untitled';

  @override
  String douyinTrackName(String title) {
    return 'Douyin - $title';
  }

  @override
  String douyinTrackNameWithAuthor(String title, String author) {
    return 'Douyin - $title - $author';
  }

  @override
  String get loginDouyinInBrowser => 'Log in to Douyin in browser';

  @override
  String get error => 'Error';

  @override
  String get loadFailed => 'Failed to load';

  @override
  String get settings => 'Settings';

  @override
  String get language => 'Language';

  @override
  String get chinese => 'Chinese';

  @override
  String get english => 'English';

  @override
  String get ok => 'OK';

  @override
  String get taskQueue => 'Task Queue';

  @override
  String get clearCompleted => 'Clear Completed';

  @override
  String get noTasks => 'No tasks';

  @override
  String get taskPending => 'Pending';

  @override
  String get taskRunning => 'Processing...';

  @override
  String get taskDone => 'Done';

  @override
  String get taskFailed => 'Failed (saved with original audio)';

  @override
  String get enhanceDone => 'Enhancement complete';

  @override
  String get enhanceFailed => 'Enhancement failed';

  @override
  String get enhanceNoAudioData => 'No audio data received';

  @override
  String audioFileMissing(String path) {
    return 'Audio file not found: $path';
  }

  @override
  String get searchVoicesOrWorks => 'Search voices or works...';

  @override
  String get chooseSource => 'Choose Source';

  @override
  String get uploadFromLocal => 'Upload from Local';

  @override
  String get chooseFromLibrary => 'Choose from Library';

  @override
  String get audioEnhance => 'Audio Enhance';

  @override
  String get pureVocal => 'Pure Vocal';

  @override
  String get useThisVoice => 'Use this voice';

  @override
  String get pause => 'Pause';

  @override
  String get chooseVoice => 'Choose Voice';

  @override
  String get audioTypeConfirmTitle => 'Audio Type Confirmation';

  @override
  String get audioTypeConfirmBody =>
      'Is the audio you uploaded pure vocals (no accompaniment)?\n\nIf unsure, re-add it with \"Audio Enhance\" checked to extract vocals automatically.';

  @override
  String get hasAccompaniment => 'No, has accompaniment';

  @override
  String get isPureVocalChoice => 'Yes, pure vocals';

  @override
  String get voiceAdded => 'Added';

  @override
  String addVoiceFailed(String error) {
    return 'Failed to add voice: $error';
  }

  @override
  String get addVoiceTipBody =>
      'Provide clean vocals (no accompaniment, no obvious noise) for the best conversion quality. If the audio contains accompaniment or noise, check \"Audio Enhance\" below to extract pure vocals automatically.';

  @override
  String get voiceSource => 'Voice Source';

  @override
  String get uploadAudio => 'Upload Audio';

  @override
  String get recordRealtime => 'Record Now';

  @override
  String get recording => 'Recording...';

  @override
  String stopWithCountdown(int seconds) {
    return 'Stop (${seconds}s)';
  }

  @override
  String recordedClip(int seconds) {
    return 'Recorded clip (${seconds}s)';
  }

  @override
  String get myRecording => 'My Recording';

  @override
  String fileSelected(String name) {
    return 'Selected: $name';
  }

  @override
  String pickFileFailed(String error) {
    return 'Failed to pick file: $error';
  }

  @override
  String get noMicPermission =>
      'No microphone permission. Please allow it in System Settings.';

  @override
  String recordFailed(String error) {
    return 'Recording failed: $error';
  }

  @override
  String stopRecordFailed(String error) {
    return 'Failed to stop recording: $error';
  }

  @override
  String get enterVoiceName => 'Please enter a voice name';

  @override
  String get uploadOrRecordFirst => 'Please upload or record audio first';

  @override
  String get enhanceCheckboxTitle => 'Audio Enhance';

  @override
  String get enhanceCheckboxDesc =>
      'Denoise, de-echo and vocal extraction (takes some time)';

  @override
  String get voiceTags => 'Voice Tags';

  @override
  String get tagHighPitch => 'High';

  @override
  String get tagLowPitch => 'Low';

  @override
  String get tagMixed => 'Mixed';

  @override
  String get tagMale => 'Male';

  @override
  String get tagFemale => 'Female';

  @override
  String get tagChild => 'Child';

  @override
  String get engineOutdatedTitle => 'Local engine update required';

  @override
  String get engineOutdatedSubtitle =>
      'The engine version is outdated; some features may be unavailable.';

  @override
  String get engineFailSpawn => 'Failed to launch engine process';

  @override
  String get engineFailTimeout =>
      'Engine start timed out (slow model load or port in use)';

  @override
  String get engineFailCrashed =>
      'Engine crashed repeatedly; retries exhausted';

  @override
  String get installDoneMsg => 'Engine installed';

  @override
  String installFailedMsg(String error) {
    return 'Install failed: $error';
  }

  @override
  String get localMediaImportHint =>
      'Choose a local audio or video file. Extraction runs entirely on this device.';

  @override
  String get errAudioExtractFailed =>
      'Failed to extract audio from the local file';

  @override
  String get targetLibrary => 'Target Library';

  @override
  String get targetLibraryHint =>
      'Upload target songs; choose whether to separate vocals and instrumental locally.';

  @override
  String get addTarget => 'Add Target Song';

  @override
  String get noTargets => 'No target songs';

  @override
  String get noTargetsHint =>
      'Upload a song to prepare a reusable melody template.';

  @override
  String get targetName => 'Target song name';

  @override
  String get targetNameHint => 'Enter a name';

  @override
  String get targetUploadTip =>
      'Choose whether to separate vocals and instrumental on this device. Clean vocals can be saved directly.';

  @override
  String get targetPreparing => 'Preparing...';

  @override
  String get targetProcessing => 'Separating vocals and instrumental...';

  @override
  String get targetAdded => 'Added to target library';

  @override
  String targetAddFailed(String error) {
    return 'Failed to process target song: $error';
  }

  @override
  String get chooseFromTargets => 'Choose from Target Library';

  @override
  String get useTarget => 'Use for tuning';

  @override
  String get deleteTarget => 'Delete target song?';

  @override
  String deleteTargetMsg(String name) {
    return 'Remove \"$name\" from the target library?';
  }

  @override
  String get targetNoAudio => 'The engine returned no usable audio.';

  @override
  String get targetUpload => 'Upload Target Song';

  @override
  String get targetUploadRequired => 'Enter a name and choose an audio file.';

  @override
  String get targetVocals => 'Vocals only';

  @override
  String get targetVocalsAndInstrumental => 'Vocals + instrumental';

  @override
  String get targetSeparate => 'Separate vocals and instrumental';

  @override
  String get targetSeparateHint =>
      'Turn this on for a mixed song. Leave it off when the upload is already clean vocals.';

  @override
  String get mergeInstrumental => 'Merge target instrumental';

  @override
  String get mergeInstrumentalHint =>
      'Also create a version with the converted vocals and the target instrumental.';

  @override
  String get withInstrumental => 'With instrumental';

  @override
  String get previewVocals => 'Preview vocals';

  @override
  String get previewInstrumental => 'Preview instrumental';

  @override
  String get separationMode => 'Separation method';

  @override
  String get separationStandard => 'Standard: MDX-NET + denoise/de-echo';

  @override
  String get separationHighQuality => 'High quality: BS-RoFormer (slower)';

  @override
  String get separationRaw => 'Raw: MDX-NET, no post-processing';

  @override
  String get targetEngineUnavailable =>
      'The local engine is not running or installed. Install/start it in Settings, or leave separation off for clean vocals.';

  @override
  String get engineFailHint =>
      'Try again later, or re-download the engine in Settings.';

  @override
  String get engineSectionTitle => 'Local AI Engine';

  @override
  String get engineSectionDesc =>
      'Voice conversion and stem separation run entirely on your device.';

  @override
  String get engineStateReady => 'Engine ready';

  @override
  String get engineStateStarting => 'Loading models...';

  @override
  String get engineStateMissing => 'Engine & models not initialized';

  @override
  String get engineSetupTitle => 'Preparing Local AI Engine';

  @override
  String get engineSetupSubtitle =>
      'First-time setup downloads the runtime and voice models (resumable; runs 100% locally once complete).';

  @override
  String get engineSetupFailedTitle => 'Engine Download Failed';

  @override
  String get enginePhasePreparing => 'Fetching resource manifest...';

  @override
  String get enginePhaseExtract => 'Extracting and configuring runtime...';

  @override
  String enginePhaseCopy(int done, int total) {
    return 'Verifying and importing offline package ($done/$total)...';
  }

  @override
  String get engineDownloadOnline => 'Download / Repair Online';

  @override
  String get engineImportOffline => 'Import Offline Package';

  @override
  String get engineRunInBackground => 'Run in Background';

  @override
  String get enginePickManifestTitle => 'Select offline manifest.json';

  @override
  String get progressSeparatingSource => 'Extracting original track vocals...';

  @override
  String get progressSeparatingTarget => 'Extracting melody vocals...';

  @override
  String get progressStartingConversion => 'Starting voice conversion...';

  @override
  String progressConvertingChunks(int count) {
    return 'Converting voice ($count segments done)...';
  }

  @override
  String get progressMixingInstrumental => 'Mixing with target instrumental...';

  @override
  String get taskKindEnhance => 'Voice Enhance';

  @override
  String get taskKindTarget => 'Stem Separation';

  @override
  String get taskKindConvert => 'Voice Conversion';

  @override
  String get taskKindExtract => 'Audio Extraction';

  @override
  String get taskKindEngine => 'Engine Download';

  @override
  String get taskFailedGeneral => 'Failed';

  @override
  String get conversionDone => 'Conversion complete';

  @override
  String get playQueue => 'Play Queue';

  @override
  String playQueueCount(int count) {
    return 'Play Queue ($count)';
  }

  @override
  String get playNext => 'Play Next';

  @override
  String get addedToPlayNext => 'Queued to play next';

  @override
  String get removeFromQueue => 'Remove from queue';

  @override
  String get clearQueue => 'Clear Queue';

  @override
  String get emptyQueue => 'Play queue is empty';

  @override
  String get emptyQueueLoadWorks => 'Load All Works';

  @override
  String get modeRepeatAll => 'Repeat All';

  @override
  String get modeRepeatOne => 'Repeat One';

  @override
  String get modeShuffle => 'Shuffle';

  @override
  String get modeSequential => 'Play in Order';

  @override
  String get mute => 'Mute';

  @override
  String get unmute => 'Unmute';

  @override
  String get playbackSpeed => 'Speed';

  @override
  String get playbackSpeedTitle => 'Playback Speed & Vibe';

  @override
  String get speedSlowVibe => 'Slow Vibe';

  @override
  String get speedSlightlySlow => 'Relaxed';

  @override
  String get speedNormal => 'Normal';

  @override
  String get speedUpbeat => 'Upbeat';

  @override
  String get speedFast => 'Fast';

  @override
  String get speedReset => 'Reset 1.0x';

  @override
  String get nowPlaying => 'Now Playing';

  @override
  String get lyricsTranscribing => 'Transcribing lyrics locally...';

  @override
  String get lyricsImportLrc => 'Import LRC';

  @override
  String get lyricsTranscribe => 'Recognize Lyrics';

  @override
  String get lyricsRetranscribe => 'Re-transcribe';

  @override
  String get lyricsClear => 'Clear Lyrics';

  @override
  String get lyricsSourceAi => 'AI';

  @override
  String get lyricsSourceLrc => 'LRC';

  @override
  String get lyricsSourceEdited => 'Edited';

  @override
  String get lyricsEditTitle => 'Edit & Correct Lyrics';

  @override
  String get lyricsEditModeLines => 'Lines';

  @override
  String get lyricsEditModeRaw => 'Raw LRC';

  @override
  String get lyricsAddLine => 'Add line';

  @override
  String get lyricsShiftAll => 'Shift all';

  @override
  String get lyricsSetCurrentTime => 'Set to current position';

  @override
  String get lyricsLineTimeBack => '-0.5s';

  @override
  String get lyricsLineTimeForward => '+0.5s';

  @override
  String get lyricsDeleteLine => 'Delete line';

  @override
  String get lyricsLinePlaceholder => 'Enter lyric line...';

  @override
  String get lyricsRawPlaceholder =>
      '[00:00.00]First line\n[00:04.20]Second line';

  @override
  String get lyricsRawInvalidFormat =>
      'No valid timestamps found. Use [mm:ss.xx]lyric format.';

  @override
  String get lyricsEmptyEditorHint =>
      'No lines yet. Click \"Add line\" or paste in Raw LRC mode.';

  @override
  String get lyricsSaved => 'Lyrics saved';

  @override
  String get lyricsImportFailed => 'Failed to import LRC';

  @override
  String get lyricsTranscribeFailed => 'Lyric recognition failed, please retry';

  @override
  String get lyricsHintClickToSeek => 'Click any line to seek';

  @override
  String get tunerNameSectionTitle => 'Tuner Name';

  @override
  String get tunerNameSectionDesc =>
      'Shown beneath the song title in player mode. Defaults to your system username when empty.';

  @override
  String get tunerNameHint => 'Enter your name or nickname';

  @override
  String get tunerNameSaved => 'Tuner name saved';

  @override
  String get targetUploadMore => 'Add More Audio';

  @override
  String targetFilesSelected(int count) {
    return '$count files selected';
  }

  @override
  String get targetFilesRequired => 'Choose at least one audio file.';

  @override
  String get targetMultiNameHint =>
      'Each file name is used as its song title; remove any file below.';

  @override
  String get targetClearSelection => 'Clear';

  @override
  String targetAddedMultiple(int count) {
    return 'Added $count target songs';
  }

  @override
  String targetQueuedMultiple(int count) {
    return 'Queued $count songs for separation';
  }

  @override
  String targetPartialAddFailed(int ok, int failed) {
    return '$ok added, $failed failed';
  }

  @override
  String targetQueueRemaining(int count) {
    return ' ($count more queued)';
  }

  @override
  String targetSaveCount(int count) {
    return 'Save ($count)';
  }

  @override
  String targetQueueCount(int count) {
    return 'Queue ($count)';
  }

  @override
  String get convertQueued => 'Added to tuning queue';
}
