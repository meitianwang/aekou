import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mixer_state.dart';

/// Track IDs used consistently across the mixer.
class TrackIds {
  static const originalVocals = 'original_vocals';
  static const instrumental = 'instrumental';
  static const aiVocals = 'ai_vocals';
}

/// Thin adapter over [AudioPlayer] so queue, loop, shuffle, speed, and master
/// volume behaviors can also be deterministically verified in headless tests.
abstract class MixerAudioPlayer {
  Stream<Duration> get positionStream;
  Stream<({bool playing, bool completed})> get stateStream;
  Future<Duration?> setFilePath(String path);
  Future<void> setVolume(double volume);
  Future<void> setSpeed(double speed);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> dispose();
}

class _JustAudioPlayerAdapter implements MixerAudioPlayer {
  final AudioPlayer _inner = AudioPlayer();

  @override
  Stream<Duration> get positionStream => _inner.positionStream;

  @override
  Stream<({bool playing, bool completed})> get stateStream =>
      _inner.playerStateStream.map(
        (ps) => (
          playing: ps.playing,
          completed: ps.processingState == ProcessingState.completed,
        ),
      );

  @override
  Future<Duration?> setFilePath(String path) => _inner.setFilePath(path);

  @override
  Future<void> setVolume(double volume) => _inner.setVolume(volume);

  @override
  Future<void> setSpeed(double speed) => _inner.setSpeed(speed);

  @override
  Future<void> play() => _inner.play();

  @override
  Future<void> pause() => _inner.pause();

  @override
  Future<void> seek(Duration position) => _inner.seek(position);

  @override
  Future<void> dispose() => _inner.dispose();
}

class MixerNotifier extends StateNotifier<MixerState> {
  static const _prefMasterVolume = 'aekou.player.master_volume';
  static const _prefMasterMuted = 'aekou.player.master_muted';
  static const _prefPlayMode = 'aekou.player.play_mode';
  static const _prefPlaybackSpeed = 'aekou.player.playback_speed';

  final MixerAudioPlayer Function() _playerFactory;
  final Random _random;
  final bool _verifyFileExists;

  final Map<String, MixerAudioPlayer> _players = {};
  final Map<String, Duration> _durations = {};
  final List<int> _shuffleHistory = [];
  final Set<int> _shuffleVisited = {};
  final Set<String> _knownLibraryIds = {};
  bool _queueClearedByUser = false;

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<({bool playing, bool completed})>? _stateSub;
  String? _masterTrackId;
  int _loadGeneration = 0;
  bool _completionHandledForCurrentLoad = false;
  double _lastNonZeroMasterVolume = 0.8;

  bool _volumeTouchedBeforeRestore = false;
  bool _modeTouchedBeforeRestore = false;
  bool _speedTouchedBeforeRestore = false;

  MixerNotifier({
    MixerAudioPlayer Function()? playerFactory,
    Random? random,
    bool verifyFileExists = true,
    bool restorePreferences = true,
  }) : _playerFactory = playerFactory ?? _JustAudioPlayerAdapter.new,
       _random = random ?? Random(),
       _verifyFileExists = verifyFileExists,
       super(const MixerState()) {
    if (restorePreferences) {
      unawaited(_restorePreferences());
    }
  }

  Future<void> _restorePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;

      var next = state;
      if (!_volumeTouchedBeforeRestore) {
        final savedVol = prefs.getDouble(_prefMasterVolume);
        final savedMuted = prefs.getBool(_prefMasterMuted);
        if (savedVol != null) {
          final clamped = savedVol.clamp(0.0, 1.0);
          if (clamped > 0) _lastNonZeroMasterVolume = clamped;
          next = next.copyWith(masterVolume: clamped);
        }
        if (savedMuted != null) {
          next = next.copyWith(isMasterMuted: savedMuted);
        }
      }
      if (!_modeTouchedBeforeRestore) {
        final savedMode = prefs.getString(_prefPlayMode);
        if (savedMode != null) {
          for (final mode in PlayMode.values) {
            if (mode.name == savedMode) {
              next = next.copyWith(playMode: mode);
              break;
            }
          }
        }
      }
      if (!_speedTouchedBeforeRestore) {
        final savedSpeed = prefs.getDouble(_prefPlaybackSpeed);
        if (savedSpeed != null) {
          next = next.copyWith(playbackSpeed: savedSpeed.clamp(0.5, 2.0));
        }
      }

      state = next;
      _applyVolumes(state.tracks);
      _applySpeedToPlayers(state.playbackSpeed);
    } catch (e) {
      debugPrint('[Mixer] Restore preferences skipped: $e');
    }
  }

  Future<void> _persistSetting(void Function(SharedPreferences prefs) fn) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      fn(prefs);
    } catch (_) {
      // Ignore in test environments without SharedPreferences plugin
    }
  }

  /// Compute active playback duration and master track ID from [tracks] and [durations].
  /// Only audible (unmuted / solo-passing) tracks determine playback duration,
  /// so a muted longer stem never pads trailing silence at the end of playback.
  static ({String? masterTrackId, Duration duration}) resolveActiveMaster(
    Map<String, TrackState> tracks,
    Map<String, Duration> durations,
  ) {
    if (tracks.isEmpty) {
      return (masterTrackId: null, duration: Duration.zero);
    }

    final hasSolo = tracks.values.any((t) => t.isSolo);
    bool isAudible(TrackState t) {
      if (t.isMuted || t.volume <= 0) return false;
      if (hasSolo && !t.isSolo) return false;
      return true;
    }

    String? bestId;
    Duration bestDuration = Duration.zero;
    for (final entry in tracks.entries) {
      if (!isAudible(entry.value)) continue;
      final d = durations[entry.key] ?? Duration.zero;
      if (bestId == null || d > bestDuration) {
        bestId = entry.key;
        bestDuration = d;
      }
    }

    // Fallback when user manually muted all tracks.
    if (bestId == null) {
      for (final entry in tracks.entries) {
        final d = durations[entry.key] ?? Duration.zero;
        if (bestId == null || d > bestDuration) {
          bestId = entry.key;
          bestDuration = d;
        }
      }
    }

    return (masterTrackId: bestId, duration: bestDuration);
  }

  /// Load tracks from conversion results or queue items.
  /// Preserves global play queue, play mode, master volume, mute state, and playback speed.
  Future<void> loadTracks({
    required Map<String, String> originalStems,
    required String aiVocalsPath,
    String? title,
    String? subtitle,
    String? coverColor,
    List<PlayQueueItem>? queue,
    int? currentIndex,
  }) async {
    final gen = ++_loadGeneration;
    await _disposeAll();
    if (!mounted || gen != _loadGeneration) return;

    final tracks = <String, TrackState>{};

    // Find vocals and instrumental from separation stems
    String? vocalsPath;
    String? instrumentalPath;
    for (final entry in originalStems.entries) {
      final name = entry.key.toLowerCase();
      if (name.contains('vocal')) {
        vocalsPath = entry.value;
      } else {
        instrumentalPath = entry.value;
      }
    }

    if (vocalsPath != null && vocalsPath.isNotEmpty) {
      tracks[TrackIds.originalVocals] = TrackState(
        trackId: TrackIds.originalVocals,
        filePath: vocalsPath,
        isMuted: true,
      );
    }

    if (instrumentalPath != null && instrumentalPath.isNotEmpty) {
      tracks[TrackIds.instrumental] = TrackState(
        trackId: TrackIds.instrumental,
        filePath: instrumentalPath,
      );
    }

    tracks[TrackIds.aiVocals] = TrackState(
      trackId: TrackIds.aiVocals,
      filePath: aiVocalsPath,
    );

    final createdPlayers = <String, MixerAudioPlayer>{};
    final createdDurations = <String, Duration>{};
    try {
      for (final entry in tracks.entries) {
        final player = _playerFactory();
        createdPlayers[entry.key] = player;
        final path = entry.value.filePath;
        if (path != null) {
          final d = await player.setFilePath(path);
          if (d != null) {
            createdDurations[entry.key] = d;
          }
        }
        await player.setSpeed(state.playbackSpeed);
      }
    } catch (e) {
      for (final p in createdPlayers.values) {
        await p.dispose();
      }
      debugPrint('[Mixer] Failed to load tracks: $e');
      return;
    }

    if (!mounted || gen != _loadGeneration) {
      for (final p in createdPlayers.values) {
        await p.dispose();
      }
      return;
    }

    _players.addAll(createdPlayers);
    _durations.addAll(createdDurations);
    _completionHandledForCurrentLoad = false;

    final resolved = resolveActiveMaster(tracks, _durations);
    _bindMaster(resolved.masterTrackId);

    final nextQueue = queue ?? state.queue;
    int nextIndex = currentIndex ?? state.currentIndex;
    if (currentIndex == null && nextQueue.isNotEmpty) {
      // Match against existing queue if loaded directly (e.g. from Studio)
      final matchedIdx = nextQueue.indexWhere(
        (item) => item.vocalsPath == aiVocalsPath,
      );
      nextIndex = matchedIdx;
    }

    state = state.copyWith(
      tracks: tracks,
      position: Duration.zero,
      duration: resolved.duration,
      isPlaying: false,
      abSource: PlaybackSource.ai,
      title: title,
      clearTitle: title == null,
      subtitle: subtitle,
      clearSubtitle: subtitle == null,
      coverColor: coverColor,
      clearCoverColor: coverColor == null,
      queue: nextQueue,
      currentIndex: nextIndex,
    );

    _applyVolumes(tracks);
  }

  /// Load a single audio file for preview playback.
  Future<void> loadSingleFile(String filePath, {String label = ''}) async {
    final gen = ++_loadGeneration;
    await _disposeAll();
    if (!mounted || gen != _loadGeneration) return;

    const trackId = 'preview';
    final player = _playerFactory();
    Duration? dur;
    try {
      dur = await player.setFilePath(filePath);
      await player.setSpeed(state.playbackSpeed);
    } catch (e) {
      await player.dispose();
      debugPrint('[Mixer] Failed to load single file: $e');
      return;
    }

    if (!mounted || gen != _loadGeneration) {
      await player.dispose();
      return;
    }

    _players[trackId] = player;
    if (dur != null) {
      _durations[trackId] = dur;
    }
    _completionHandledForCurrentLoad = false;

    final tracks = {
      trackId: TrackState(
        trackId: trackId,
        label: label.isEmpty ? null : label,
        filePath: filePath,
      ),
    };

    _bindMaster(trackId);
    state = state.copyWith(
      tracks: tracks,
      position: Duration.zero,
      duration: dur ?? Duration.zero,
      isPlaying: false,
      abSource: PlaybackSource.ai,
      title: label,
      clearSubtitle: true,
      clearCoverColor: true,
      currentIndex: -1,
    );
    _applyVolumes(tracks);
  }

  // ═══════════════════════════════════════
  // Unified Play Queue & Track Navigation
  // ═══════════════════════════════════════

  bool _isItemPlayable(PlayQueueItem item) {
    if (item.vocalsPath.isEmpty) return false;
    if (!_verifyFileExists) return true;
    return File(item.vocalsPath).existsSync();
  }

  /// Synchronize available library items into the queue without interrupting
  /// ongoing playback or corrupting a tab-filtered / reordered queue.
  Future<void> syncQueueWithLibrary(
    List<PlayQueueItem> libraryItems, {
    bool loadFirstIfEmpty = false,
  }) async {
    final playable = libraryItems.where(_isItemPlayable).toList();
    if (playable.isEmpty) return;

    final isFirstLibrarySeen = _knownLibraryIds.isEmpty;
    final brandNew = isFirstLibrarySeen
        ? const <PlayQueueItem>[]
        : playable.where((e) => !_knownLibraryIds.contains(e.id)).toList();
    _knownLibraryIds.addAll(playable.map((e) => e.id));

    if (state.queue.isEmpty) {
      if (_queueClearedByUser && brandNew.isEmpty) {
        return;
      }
      final sourceItems = _queueClearedByUser ? brandNew : playable;
      // Default to the "含伴奏" tab items on initial bootstrap so every conversion
      // isn't queued twice back-to-back (mix + vocals-only), matching WorksScreen.
      final withInst = sourceItems.where((e) => e.withInstrumental).toList();
      final initialQueue = withInst.isNotEmpty ? withInst : sourceItems;
      if (initialQueue.isEmpty) return;

      if (!state.hasContent && loadFirstIfEmpty) {
        await setQueueAndPlay(initialQueue, initialIndex: 0, autoPlay: false);
        return;
      }
      final activePath = state.primaryAudioPath;
      final matchIdx = activePath == null
          ? -1
          : initialQueue.indexWhere((e) => e.vocalsPath == activePath);
      state = state.copyWith(queue: initialQueue, currentIndex: matchIdx);
      return;
    }

    // Only prepend genuinely brand-new conversions created after startup;
    // never re-insert items from the inactive tab or items removed by the user.
    if (brandNew.isEmpty) return;

    final allWithInst = state.queue.every((e) => e.withInstrumental);
    final allWithoutInst = state.queue.every((e) => !e.withInstrumental);
    var toPrepend = brandNew;
    if (allWithInst) {
      final matching = brandNew.where((e) => e.withInstrumental).toList();
      if (matching.isNotEmpty) toPrepend = matching;
    } else if (allWithoutInst) {
      final matching = brandNew.where((e) => !e.withInstrumental).toList();
      if (matching.isNotEmpty) toPrepend = matching;
    }

    final existingIds = state.queue.map((e) => e.id).toSet();
    toPrepend = toPrepend.where((e) => !existingIds.contains(e.id)).toList();
    if (toPrepend.isEmpty) return;

    final activeId = state.currentQueueItem?.id;
    final updatedQueue = [...toPrepend, ...state.queue];
    int updatedIndex = state.currentIndex >= 0
        ? state.currentIndex + toPrepend.length
        : -1;
    if (activeId != null) {
      final byId = updatedQueue.indexWhere((e) => e.id == activeId);
      if (byId >= 0) updatedIndex = byId;
    } else if (state.primaryAudioPath != null) {
      final byPath = updatedQueue.indexWhere(
        (e) => e.vocalsPath == state.primaryAudioPath,
      );
      if (byPath >= 0) updatedIndex = byPath;
    }
    state = state.copyWith(queue: updatedQueue, currentIndex: updatedIndex);
  }

  /// Set the play queue and load [initialIndex].
  Future<void> setQueueAndPlay(
    List<PlayQueueItem> items, {
    int initialIndex = 0,
    bool autoPlay = true,
  }) async {
    _queueClearedByUser = false;
    final playable = items.where(_isItemPlayable).toList();
    if (playable.isEmpty) return;

    // Map requested item if non-playable items were filtered out
    var targetIdx = 0;
    if (initialIndex >= 0 && initialIndex < items.length) {
      final requestedId = items[initialIndex].id;
      final found = playable.indexWhere((e) => e.id == requestedId);
      targetIdx = found >= 0 ? found : initialIndex.clamp(0, playable.length - 1);
    }

    _shuffleHistory.clear();
    _shuffleVisited
      ..clear()
      ..add(targetIdx);

    await _loadQueueItemAt(
      playable,
      targetIdx,
      autoPlay: autoPlay,
    );
  }

  /// Jump directly to [index] in the current queue and play.
  Future<void> playQueueAt(int index, {bool autoPlay = true}) async {
    if (index < 0 || index >= state.queue.length) return;
    if (state.playMode == PlayMode.shuffle &&
        state.currentIndex >= 0 &&
        state.currentIndex != index) {
      _pushShuffleHistory(state.currentIndex);
    }
    _shuffleVisited.add(index);
    await _loadQueueItemAt(state.queue, index, autoPlay: autoPlay);
  }

  Future<void> _loadQueueItemAt(
    List<PlayQueueItem> queue,
    int index, {
    required bool autoPlay,
  }) async {
    if (queue.isEmpty || index < 0 || index >= queue.length) return;

    // Gracefully skip missing files up to queue.length attempts
    var candidateIdx = index;
    var attempts = 0;
    while (attempts < queue.length && !_isItemPlayable(queue[candidateIdx])) {
      candidateIdx = (candidateIdx + 1) % queue.length;
      attempts++;
    }
    if (attempts >= queue.length) return;

    final item = queue[candidateIdx];
    final stems = <String, String>{};
    if (item.originalVocalsPath != null && item.originalVocalsPath!.isNotEmpty) {
      stems['Vocals'] = item.originalVocalsPath!;
    }
    if (item.instrumentalPath != null && item.instrumentalPath!.isNotEmpty) {
      stems['Instrumental'] = item.instrumentalPath!;
    }

    final genBefore = _loadGeneration + 1;
    await loadTracks(
      originalStems: stems,
      aiVocalsPath: item.vocalsPath,
      title: item.displayTitle,
      subtitle: item.displayArtist,
      coverColor: item.effectiveCoverHex,
      queue: queue,
      currentIndex: candidateIdx,
    );

    if (autoPlay && mounted && _loadGeneration == genBefore && state.hasContent) {
      unawaited(play());
    }
  }

  /// Skip to the next track according to [state.playMode].
  Future<void> skipToNext({bool fromAutoComplete = false}) async {
    if (!state.hasContent && state.queue.isEmpty) return;

    if (fromAutoComplete && state.playMode == PlayMode.repeatOne) {
      await _restartCurrentTrack(autoPlay: true);
      return;
    }

    if (state.queue.isEmpty) {
      if (fromAutoComplete && state.playMode == PlayMode.sequential) {
        await _restartCurrentTrack(autoPlay: false);
      } else {
        await _restartCurrentTrack(autoPlay: true);
      }
      return;
    }

    if (state.queue.length == 1) {
      if (fromAutoComplete && state.playMode == PlayMode.sequential) {
        await _restartCurrentTrack(autoPlay: false);
      } else if (state.currentIndex != 0) {
        await _loadQueueItemAt(state.queue, 0, autoPlay: true);
      } else {
        await _restartCurrentTrack(autoPlay: true);
      }
      return;
    }

    final cur = state.currentIndex;
    int nextIndex;

    if (state.playMode == PlayMode.shuffle) {
      if (cur >= 0) {
        _pushShuffleHistory(cur);
        _shuffleVisited.add(cur);
      }
      var unvisited = <int>[
        for (var i = 0; i < state.queue.length; i++)
          if (i != cur && !_shuffleVisited.contains(i)) i,
      ];
      if (unvisited.isEmpty) {
        _shuffleVisited
          ..clear()
          ..addAll(cur >= 0 ? [cur] : []);
        unvisited = [
          for (var i = 0; i < state.queue.length; i++)
            if (i != cur) i,
        ];
      }
      nextIndex = unvisited[_random.nextInt(unvisited.length)];
      _shuffleVisited.add(nextIndex);
    } else {
      final candidate = cur < 0 ? 0 : cur + 1;
      if (candidate >= state.queue.length) {
        if (fromAutoComplete && state.playMode == PlayMode.sequential) {
          await _restartCurrentTrack(autoPlay: false);
          return;
        }
        nextIndex = 0;
      } else {
        nextIndex = candidate;
      }
    }

    await _loadQueueItemAt(state.queue, nextIndex, autoPlay: true);
  }

  /// Mainstream 3-second rule:
  /// - If current playback position > 3s (or queue has <= 1 track): seek to 00:00.
  /// - Within first 3s: switch to previous track in queue (or shuffle history).
  Future<void> skipToPrevious() async {
    if (!state.hasContent && state.queue.isEmpty) return;

    if (state.position > const Duration(seconds: 3) || state.queue.length <= 1) {
      if (state.queue.length == 1 && state.currentIndex != 0) {
        await _loadQueueItemAt(state.queue, 0, autoPlay: true);
        return;
      }
      final wasPlaying = state.isPlaying;
      await _restartCurrentTrack(autoPlay: wasPlaying);
      return;
    }

    int prevIndex;
    if (state.playMode == PlayMode.shuffle && _shuffleHistory.isNotEmpty) {
      prevIndex = _shuffleHistory.removeLast();
      while (prevIndex >= state.queue.length && _shuffleHistory.isNotEmpty) {
        prevIndex = _shuffleHistory.removeLast();
      }
      if (prevIndex >= state.queue.length) {
        prevIndex = 0;
      }
    } else {
      final cur = state.currentIndex;
      prevIndex = cur <= 0 ? state.queue.length - 1 : cur - 1;
    }

    await _loadQueueItemAt(state.queue, prevIndex, autoPlay: true);
  }

  void _pushShuffleHistory(int index) {
    if (_shuffleHistory.isNotEmpty && _shuffleHistory.last == index) return;
    _shuffleHistory.add(index);
    if (_shuffleHistory.length > 100) {
      _shuffleHistory.removeAt(0);
    }
  }

  Future<void> _restartCurrentTrack({required bool autoPlay}) async {
    await _pauseAll();
    await _seekAll(Duration.zero);
    _completionHandledForCurrentLoad = false;
    if (mounted) {
      state = state.copyWith(position: Duration.zero, isPlaying: false);
    }
    if (autoPlay && mounted && state.hasContent) {
      unawaited(play());
    }
  }

  /// Insert or move [item] to play immediately after the current track.
  Future<void> playNextInQueue(PlayQueueItem item) async {
    if (!_isItemPlayable(item)) return;
    if (state.queue.isEmpty) {
      await setQueueAndPlay([item], initialIndex: 0, autoPlay: true);
      return;
    }

    final updated = List<PlayQueueItem>.from(state.queue);
    var cur = state.currentIndex;

    final existingIdx = updated.indexWhere((e) => e.id == item.id);
    if (existingIdx >= 0) {
      if (existingIdx == cur) return; // Already playing this track
      updated.removeAt(existingIdx);
      if (existingIdx < cur) {
        cur -= 1;
      }
    }

    final insertIdx = (cur < 0 ? 0 : cur + 1).clamp(0, updated.length);
    updated.insert(insertIdx, item);
    state = state.copyWith(queue: updated, currentIndex: cur);
  }

  /// Reorder queue items via drag-and-drop while keeping active track pinned.
  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.queue.length) return;
    if (newIndex < 0 || newIndex > state.queue.length) return;
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    if (oldIndex == newIndex) return;

    final updated = List<PlayQueueItem>.from(state.queue);
    final activeId = state.currentQueueItem?.id;
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);

    final nextCur = activeId == null
        ? state.currentIndex
        : updated.indexWhere((e) => e.id == activeId);

    _shuffleHistory.clear();
    state = state.copyWith(queue: updated, currentIndex: nextCur);
  }

  /// Remove a single item from the play queue.
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= state.queue.length) return;

    final updated = List<PlayQueueItem>.from(state.queue)..removeAt(index);
    if (updated.isEmpty) {
      await clearQueue();
      return;
    }

    final cur = state.currentIndex;
    _shuffleHistory.clear();
    _shuffleVisited.clear();

    if (index < cur) {
      state = state.copyWith(queue: updated, currentIndex: cur - 1);
    } else if (index > cur) {
      state = state.copyWith(queue: updated);
    } else {
      // Removed the currently active track → load the next available slot
      final wasPlaying = state.isPlaying;
      final nextIdx = cur.clamp(0, updated.length - 1);
      await _loadQueueItemAt(updated, nextIdx, autoPlay: wasPlaying);
    }
  }

  /// Stop playback and clear the entire queue.
  Future<void> clearQueue() async {
    _queueClearedByUser = true;
    ++_loadGeneration;
    await _disposeAll();
    _shuffleHistory.clear();
    _shuffleVisited.clear();
    if (!mounted) return;
    state = state.copyWith(
      tracks: const {},
      position: Duration.zero,
      duration: Duration.zero,
      isPlaying: false,
      clearTitle: true,
      clearSubtitle: true,
      clearCoverColor: true,
      queue: const [],
      currentIndex: -1,
    );
  }

  // ═══════════════════════════════════════
  // Play Mode, Master Volume & Playback Speed
  // ═══════════════════════════════════════

  void setPlayMode(PlayMode mode) {
    _modeTouchedBeforeRestore = true;
    if (state.playMode == mode) return;
    _shuffleHistory.clear();
    _shuffleVisited.clear();
    if (state.currentIndex >= 0) {
      _shuffleVisited.add(state.currentIndex);
    }
    state = state.copyWith(playMode: mode);
    unawaited(_persistSetting((p) => p.setString(_prefPlayMode, mode.name)));
  }

  PlayMode cyclePlayMode() {
    final nextMode = state.playMode.next;
    setPlayMode(nextMode);
    return nextMode;
  }

  void setMasterVolume(double volume) {
    _volumeTouchedBeforeRestore = true;
    final clamped = volume.clamp(0.0, 1.0);
    if (clamped > 0) {
      _lastNonZeroMasterVolume = clamped;
    }
    final muted = clamped <= 0.0;
    state = state.copyWith(masterVolume: clamped, isMasterMuted: muted);
    _applyVolumes(state.tracks);
    unawaited(
      _persistSetting((p) {
        p.setDouble(_prefMasterVolume, clamped);
        p.setBool(_prefMasterMuted, muted);
      }),
    );
  }

  void toggleMasterMute() {
    _volumeTouchedBeforeRestore = true;
    if (state.isMasterMuted || state.masterVolume <= 0.0) {
      final restored = _lastNonZeroMasterVolume > 0
          ? _lastNonZeroMasterVolume
          : 0.8;
      final vol = state.masterVolume > 0 ? state.masterVolume : restored;
      state = state.copyWith(masterVolume: vol, isMasterMuted: false);
    } else {
      _lastNonZeroMasterVolume = state.masterVolume;
      state = state.copyWith(isMasterMuted: true);
    }
    _applyVolumes(state.tracks);
    unawaited(
      _persistSetting((p) {
        p.setDouble(_prefMasterVolume, state.masterVolume);
        p.setBool(_prefMasterMuted, state.isMasterMuted);
      }),
    );
  }

  Future<void> setPlaybackSpeed(double speed) async {
    _speedTouchedBeforeRestore = true;
    final clamped = double.parse(speed.clamp(0.5, 2.0).toStringAsFixed(2));
    state = state.copyWith(playbackSpeed: clamped);
    await _applySpeedToPlayers(clamped);
    unawaited(
      _persistSetting((p) => p.setDouble(_prefPlaybackSpeed, clamped)),
    );
  }

  Future<void> _applySpeedToPlayers(double speed) async {
    final futures = _players.values.map((p) => p.setSpeed(speed));
    await Future.wait(futures);
  }

  // ═══════════════════════════════════════
  // Multi-stem Mixer Controls
  // ═══════════════════════════════════════

  void _bindMaster(String? nextMasterId) {
    if (nextMasterId == _masterTrackId &&
        _positionSub != null &&
        _stateSub != null) {
      return;
    }
    _positionSub?.cancel();
    _stateSub?.cancel();
    _positionSub = null;
    _stateSub = null;
    _masterTrackId = nextMasterId;

    if (nextMasterId == null) return;
    final master = _players[nextMasterId];
    if (master == null) return;

    _positionSub = master.positionStream.listen((pos) {
      if (mounted) {
        final d = state.duration;
        final clamped = (d > Duration.zero && pos > d) ? d : pos;
        state = state.copyWith(position: clamped);
      }
    });

    _stateSub = master.stateStream.listen((ps) {
      if (!mounted) return;
      state = state.copyWith(isPlaying: ps.playing);
      if (ps.completed && !_completionHandledForCurrentLoad) {
        _completionHandledForCurrentLoad = true;
        unawaited(skipToNext(fromAutoComplete: true));
      }
    });
  }

  void _syncActiveMaster(
    Map<String, TrackState> updatedTracks, {
    PlaybackSource? abSource,
  }) {
    final resolved = resolveActiveMaster(updatedTracks, _durations);
    _bindMaster(resolved.masterTrackId);
    final clampedPosition =
        (resolved.duration > Duration.zero &&
            state.position > resolved.duration)
        ? resolved.duration
        : state.position;
    state = state.copyWith(
      tracks: updatedTracks,
      duration: resolved.duration,
      position: clampedPosition,
      abSource: abSource,
    );
    _applyVolumes(updatedTracks);
  }

  void setVolume(String trackId, double volume) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(volume: volume.clamp(0.0, 1.0));
    _syncActiveMaster(updated);
  }

  void toggleMute(String trackId) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(isMuted: !track.isMuted);
    _syncActiveMaster(updated);
  }

  void toggleSolo(String trackId) {
    final track = state.tracks[trackId];
    if (track == null) return;

    final updated = Map<String, TrackState>.from(state.tracks);
    updated[trackId] = track.copyWith(isSolo: !track.isSolo);
    _syncActiveMaster(updated);
  }

  void setABSource(PlaybackSource source) {
    if (source == PlaybackSource.original &&
        !state.tracks.containsKey(TrackIds.originalVocals)) {
      return;
    }
    _applyABSource(source);
  }

  Future<void> play() async {
    if (_players.isEmpty) return;
    _completionHandledForCurrentLoad = false;
    _applyVolumes(state.tracks);
    state = state.copyWith(isPlaying: true);
    final futures = _players.values.map((p) => p.play());
    await Future.wait(futures);
  }

  Future<void> pause() async {
    await _pauseAll();
    if (mounted) {
      state = state.copyWith(isPlaying: false);
    }
  }

  Future<void> togglePlayPause() async {
    if (!state.hasContent) return;
    if (state.isPlaying) {
      await pause();
    } else {
      unawaited(play());
    }
  }

  Future<void> seek(Duration position) async {
    final maxDur = state.duration;
    final target = position < Duration.zero
        ? Duration.zero
        : (maxDur > Duration.zero && position > maxDur ? maxDur : position);
    _completionHandledForCurrentLoad = false;
    await _seekAll(target);
    if (mounted) {
      state = state.copyWith(position: target);
    }
  }

  Future<void> seekRelative(Duration delta) async {
    if (!state.hasContent) return;
    await seek(state.position + delta);
  }

  void _applyABSource(PlaybackSource source) {
    final updated = Map<String, TrackState>.from(state.tracks);

    // A/B toggle controls which vocals track is muted
    if (updated.containsKey(TrackIds.originalVocals)) {
      updated[TrackIds.originalVocals] = updated[TrackIds.originalVocals]!
          .copyWith(isMuted: source == PlaybackSource.ai);
    }
    if (updated.containsKey(TrackIds.aiVocals)) {
      updated[TrackIds.aiVocals] = updated[TrackIds.aiVocals]!
          .copyWith(isMuted: source == PlaybackSource.original);
    }

    _syncActiveMaster(updated, abSource: source);
  }

  double _effectiveVolume(TrackState track, Map<String, TrackState> tracks) {
    if (state.isMasterMuted || state.masterVolume <= 0.0) return 0.0;
    if (track.isMuted) return 0.0;

    // If any track is soloed, only soloed tracks play
    final hasSolo = tracks.values.any((t) => t.isSolo);
    if (hasSolo && !track.isSolo) return 0.0;

    return (track.volume * state.masterVolume).clamp(0.0, 1.0);
  }

  void _applyVolumes(Map<String, TrackState> tracks) {
    for (final entry in tracks.entries) {
      _players[entry.key]?.setVolume(_effectiveVolume(entry.value, tracks));
    }
  }

  Future<void> _pauseAll() async {
    final futures = _players.values.map((p) => p.pause());
    await Future.wait(futures);
  }

  Future<void> _seekAll(Duration position) async {
    final futures = _players.values.map((p) => p.seek(position));
    await Future.wait(futures);
  }

  Future<void> _disposeAll() async {
    _positionSub?.cancel();
    _stateSub?.cancel();
    _positionSub = null;
    _stateSub = null;
    final players = _players.values.toList();
    _players.clear();
    _durations.clear();
    _masterTrackId = null;
    for (final p in players) {
      await p.dispose();
    }
  }

  @override
  void dispose() {
    _disposeAll();
    super.dispose();
  }
}

final mixerProvider = StateNotifierProvider<MixerNotifier, MixerState>((ref) {
  return MixerNotifier();
});
