import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:aekou_app/l10n/app_localizations.dart';
import 'package:aekou_app/models/mixer_notifier.dart';
import 'package:aekou_app/models/mixer_state.dart';
import 'package:aekou_app/services/waveform_extractor.dart';
import 'package:aekou_app/widgets/works_list_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeMixerAudioPlayer implements MixerAudioPlayer {
  final StreamController<Duration> _posCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<({bool playing, bool completed})> _stateCtrl =
      StreamController<({bool playing, bool completed})>.broadcast();

  String? loadedPath;
  Duration trackDuration;
  Duration currentPosition = Duration.zero;
  double volume = 1.0;
  double speed = 1.0;
  bool playing = false;
  bool disposed = false;

  FakeMixerAudioPlayer({this.trackDuration = const Duration(seconds: 30)});

  @override
  Stream<Duration> get positionStream => _posCtrl.stream;

  @override
  Stream<({bool playing, bool completed})> get stateStream => _stateCtrl.stream;

  @override
  Future<Duration?> setFilePath(String path) async {
    loadedPath = path;
    return trackDuration;
  }

  @override
  Future<void> setVolume(double v) async {
    volume = v;
  }

  @override
  Future<void> setSpeed(double s) async {
    speed = s;
  }

  @override
  Future<void> play() async {
    playing = true;
    _stateCtrl.add((playing: true, completed: false));
  }

  @override
  Future<void> pause() async {
    playing = false;
    _stateCtrl.add((playing: false, completed: false));
  }

  @override
  Future<void> seek(Duration position) async {
    currentPosition = position;
    _posCtrl.add(position);
  }

  void emitPosition(Duration position) {
    currentPosition = position;
    _posCtrl.add(position);
  }

  void emitCompleted() {
    playing = false;
    currentPosition = trackDuration;
    _posCtrl.add(trackDuration);
    _stateCtrl.add((playing: false, completed: true));
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _posCtrl.close();
    await _stateCtrl.close();
  }
}

Future<void> _pumpMicrotasks() async {
  await Future<void>.delayed(const Duration(milliseconds: 10));
}

Uint8List _buildMono16BitWav({
  required int sampleRate,
  required List<int> samples,
}) {
  final dataBytes = samples.length * 2;
  final totalSize = 44 + dataBytes;
  final bd = ByteData(totalSize);

  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      bd.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  bd.setUint32(4, totalSize - 8, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  bd.setUint32(16, 16, Endian.little); // PCM chunk size
  bd.setUint16(20, 1, Endian.little); // PCM format
  bd.setUint16(22, 1, Endian.little); // mono
  bd.setUint32(24, sampleRate, Endian.little);
  bd.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  bd.setUint16(32, 2, Endian.little); // block align
  bd.setUint16(34, 16, Endian.little); // bits per sample
  writeAscii(36, 'data');
  bd.setUint32(40, dataBytes, Endian.little);

  for (var i = 0; i < samples.length; i++) {
    bd.setInt16(44 + i * 2, samples[i].clamp(-32768, 32767), Endian.little);
  }
  return bd.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WaveformExtractor.clearCache();
  });

  group('cleanAudioTitle & PlayQueueItem metadata', () {
    test('strips audio/video extensions while preserving tags and versions', () {
      expect(cleanAudioTitle('呆头鸟-翻唱.mp3'), '呆头鸟-翻唱');
      expect(cleanAudioTitle('晴天 (含伴奏).wav'), '晴天 (含伴奏)');
      expect(cleanAudioTitle('呆头鸟-翻唱.mp3 · 含伴奏'), '呆头鸟-翻唱');
      expect(cleanAudioTitle('Song · With instrumental'), 'Song');
      expect(cleanAudioTitle('Demo v2.5.flac'), 'Demo v2.5');
      expect(cleanAudioTitle('周深.m4a → 起风了.mp3'), '周深 → 起风了');

      const item = PlayQueueItem(
        id: 'w1',
        title: '周深.wav → 呆头鸟-翻唱.mp3',
        sourceName: '周深.wav',
        targetName: '呆头鸟-翻唱.mp3',
        vocalsPath: '/tmp/w1.wav',
        coverColor: '#607D8B',
      );
      expect(item.displayTitle, '呆头鸟-翻唱');
      expect(item.displayArtist, '周深');
      expect(item.effectiveCoverHex, isNot('#607D8B'));
      expect(kQishuiJewelPalette.contains(item.effectiveCoverHex), isTrue);
    });
  });

  group('Unified Play Queue, 3s Previous Rule & Loop/Shuffle Modes', () {
    late List<FakeMixerAudioPlayer> createdPlayers;
    late MixerNotifier notifier;

    final sampleQueue = const [
      PlayQueueItem(
        id: '1',
        title: 'Track One.wav',
        sourceName: 'VoiceA',
        targetName: 'Track One.wav',
        vocalsPath: '/fake/1.wav',
      ),
      PlayQueueItem(
        id: '2',
        title: 'Track Two.mp3',
        sourceName: 'VoiceB',
        targetName: 'Track Two.mp3',
        vocalsPath: '/fake/2.wav',
      ),
      PlayQueueItem(
        id: '3',
        title: 'Track Three.flac',
        sourceName: 'VoiceC',
        targetName: 'Track Three.flac',
        vocalsPath: '/fake/3.wav',
      ),
    ];

    setUp(() {
      createdPlayers = [];
      notifier = MixerNotifier(
        playerFactory: () {
          final p = FakeMixerAudioPlayer();
          createdPlayers.add(p);
          return p;
        },
        random: Random(42),
        verifyFileExists: false,
        restorePreferences: false,
      );
    });

    tearDown(() {
      notifier.dispose();
    });

    test('3-second previous rule & repeatAll wrap-around', () async {
      await notifier.setQueueAndPlay(sampleQueue, initialIndex: 0);
      await _pumpMicrotasks();

      expect(notifier.state.currentIndex, 0);
      expect(notifier.state.cleanTitle, 'Track One');
      expect(notifier.state.isPlaying, isTrue);

      // When played >= 3s, skipToPrevious restarts current song to 00:00
      createdPlayers.last.emitPosition(const Duration(seconds: 5));
      await _pumpMicrotasks();
      expect(notifier.state.position, const Duration(seconds: 5));

      await notifier.skipToPrevious();
      await _pumpMicrotasks();
      expect(notifier.state.currentIndex, 0);
      expect(notifier.state.position, Duration.zero);

      // Within first 3s at index 0 in repeatAll mode → wraps to last track (index 2)
      await notifier.skipToPrevious();
      await _pumpMicrotasks();
      expect(notifier.state.currentIndex, 2);
      expect(notifier.state.cleanTitle, 'Track Three');

      // skipToNext at last track in repeatAll mode → wraps back to index 0
      await notifier.skipToNext();
      await _pumpMicrotasks();
      expect(notifier.state.currentIndex, 0);
    });

    test('natural completion honors repeatOne, repeatAll, and sequential', () async {
      await notifier.setQueueAndPlay(sampleQueue, initialIndex: 1);
      await _pumpMicrotasks();

      // 1) repeatOne: natural completion loops index 1, manual next moves to index 2
      notifier.setPlayMode(PlayMode.repeatOne);
      createdPlayers.last.emitCompleted();
      await _pumpMicrotasks();
      expect(notifier.state.currentIndex, 1);
      expect(notifier.state.position, Duration.zero);
      expect(notifier.state.isPlaying, isTrue);

      await notifier.skipToNext();
      await _pumpMicrotasks();
      expect(notifier.state.currentIndex, 2);

      // 2) sequential: natural completion on last track stops without wrapping
      notifier.setPlayMode(PlayMode.sequential);
      createdPlayers.last.emitCompleted();
      await _pumpMicrotasks();
      expect(notifier.state.currentIndex, 2);
      expect(notifier.state.isPlaying, isFalse);
      expect(notifier.state.position, Duration.zero);
    });

    test('shuffle visits all tracks without immediate repeats and backs up via history', () async {
      notifier.setPlayMode(PlayMode.shuffle);
      await notifier.setQueueAndPlay(sampleQueue, initialIndex: 0);
      await _pumpMicrotasks();

      final visitedOrder = <int>[notifier.state.currentIndex];
      await notifier.skipToNext();
      await _pumpMicrotasks();
      visitedOrder.add(notifier.state.currentIndex);

      await notifier.skipToNext();
      await _pumpMicrotasks();
      visitedOrder.add(notifier.state.currentIndex);

      // All 3 distinct tracks visited in one shuffle cycle
      expect(visitedOrder.toSet(), {0, 1, 2});

      // skipToPrevious walks back along exact shuffle history
      await notifier.skipToPrevious();
      await _pumpMicrotasks();
      expect(notifier.state.currentIndex, visitedOrder[1]);

      await notifier.skipToPrevious();
      await _pumpMicrotasks();
      expect(notifier.state.currentIndex, visitedOrder[0]);
    });

    test('playNextInQueue, reorderQueue, removeFromQueue, and clearQueue', () async {
      await notifier.setQueueAndPlay(sampleQueue, initialIndex: 0);
      await _pumpMicrotasks();

      // Move Track Three to play next right after Track One
      await notifier.playNextInQueue(sampleQueue[2]);
      expect(notifier.state.queue.map((e) => e.id).toList(), ['1', '3', '2']);
      expect(notifier.state.currentIndex, 0);

      // Drag active track from index 0 to bottom (ReorderableListView passes newIndex=3)
      notifier.reorderQueue(0, 3);
      expect(notifier.state.queue.map((e) => e.id).toList(), ['3', '2', '1']);
      expect(notifier.state.currentIndex, 2);

      // Remove active track (index 2) → loads clamped slot (index 1, id '2')
      await notifier.removeFromQueue(2);
      await _pumpMicrotasks();
      expect(notifier.state.queue.map((e) => e.id).toList(), ['3', '2']);
      expect(notifier.state.currentQueueItem?.id, '2');

      // Clear queue
      await notifier.clearQueue();
      expect(notifier.state.queue, isEmpty);
      expect(notifier.state.hasContent, isFalse);
      expect(notifier.state.currentIndex, -1);
    });

    test('masterVolume, mute memory, and playbackSpeed persist across tracks & restarts', () async {
      final dualStemQueue = const [
        PlayQueueItem(
          id: 's1',
          title: 'Song1',
          vocalsPath: '/fake/v1.wav',
          instrumentalPath: '/fake/inst1.wav',
          withInstrumental: true,
        ),
        PlayQueueItem(
          id: 's2',
          title: 'Song2',
          vocalsPath: '/fake/v2.wav',
          instrumentalPath: '/fake/inst2.wav',
          withInstrumental: true,
        ),
      ];

      await notifier.setQueueAndPlay(dualStemQueue, initialIndex: 0);
      await _pumpMicrotasks();

      // Set instrumental relative mix to 0.5, master volume to 0.6, speed to 1.25x
      notifier.setVolume(TrackIds.instrumental, 0.5);
      notifier.setMasterVolume(0.6);
      await notifier.setPlaybackSpeed(1.25);
      await _pumpMicrotasks();

      final instPlayer = createdPlayers.firstWhere(
        (p) => p.loadedPath == '/fake/inst1.wav',
      );
      final vocalPlayer = createdPlayers.firstWhere(
        (p) => p.loadedPath == '/fake/v1.wav',
      );
      expect(instPlayer.volume, closeTo(0.30, 1e-6));
      expect(vocalPlayer.volume, closeTo(0.60, 1e-6));
      expect(instPlayer.speed, closeTo(1.25, 1e-6));
      expect(vocalPlayer.speed, closeTo(1.25, 1e-6));

      // Mute & unmute restores 0.6
      notifier.toggleMasterMute();
      expect(notifier.state.isMasterMuted, isTrue);
      expect(vocalPlayer.volume, 0.0);

      notifier.toggleMasterMute();
      expect(notifier.state.isMasterMuted, isFalse);
      expect(vocalPlayer.volume, closeTo(0.60, 1e-6));

      // Switch track → preserves masterVolume (0.6) and playbackSpeed (1.25x)
      await notifier.skipToNext();
      await _pumpMicrotasks();
      final vocalPlayer2 = createdPlayers.firstWhere(
        (p) => p.loadedPath == '/fake/v2.wav',
      );
      expect(vocalPlayer2.volume, closeTo(0.60, 1e-6));
      expect(vocalPlayer2.speed, closeTo(1.25, 1e-6));

      // Simulate cold restart reading SharedPreferences
      final restoredNotifier = MixerNotifier(
        playerFactory: FakeMixerAudioPlayer.new,
        verifyFileExists: false,
        restorePreferences: true,
      );
      await _pumpMicrotasks();
      expect(restoredNotifier.state.masterVolume, closeTo(0.60, 1e-6));
      expect(restoredNotifier.state.playbackSpeed, closeTo(1.25, 1e-6));
      restoredNotifier.dispose();
    });

    test('syncQueueWithLibrary keeps tab queue order stable across reloads', () async {
      const fullLibrary = [
        PlayQueueItem(
          id: 'w1_mix',
          title: 'A → Song1 · 含伴奏',
          sourceName: 'A',
          targetName: 'Song1 · 含伴奏',
          vocalsPath: '/fake/s1_mix.wav',
          withInstrumental: true,
        ),
        PlayQueueItem(
          id: 'w1_voc',
          title: 'A → Song1',
          sourceName: 'A',
          targetName: 'Song1',
          vocalsPath: '/fake/s1_voc.wav',
          withInstrumental: false,
        ),
        PlayQueueItem(
          id: 'w2_mix',
          title: 'A → Song2 · 含伴奏',
          sourceName: 'A',
          targetName: 'Song2 · 含伴奏',
          vocalsPath: '/fake/s2_mix.wav',
          withInstrumental: true,
        ),
        PlayQueueItem(
          id: 'w2_voc',
          title: 'A → Song2',
          sourceName: 'A',
          targetName: 'Song2',
          vocalsPath: '/fake/s2_voc.wav',
          withInstrumental: false,
        ),
      ];

      // Initial startup sync defaults to 含伴奏 tab items instead of duplicating every song
      await notifier.syncQueueWithLibrary(fullLibrary, loadFirstIfEmpty: true);
      await _pumpMicrotasks();
      expect(notifier.state.queue.map((e) => e.id).toList(), ['w1_mix', 'w2_mix']);
      expect(notifier.state.currentIndex, 0);

      // User switches to Song2 in 含伴奏 tab, then enters PlayerScreen which re-triggers loadWorks
      await notifier.playQueueAt(1);
      await notifier.syncQueueWithLibrary(fullLibrary, loadFirstIfEmpty: true);
      expect(notifier.state.queue.map((e) => e.id).toList(), ['w1_mix', 'w2_mix']);
      expect(notifier.state.currentIndex, 1);

      // Brand-new conversion finishes (creates both mix & vocal): only matching mix is prepended
      const withNewConversion = [
        PlayQueueItem(
          id: 'w3_mix',
          title: 'A → Song3 · 含伴奏',
          vocalsPath: '/fake/s3_mix.wav',
          withInstrumental: true,
        ),
        PlayQueueItem(
          id: 'w3_voc',
          title: 'A → Song3',
          vocalsPath: '/fake/s3_voc.wav',
          withInstrumental: false,
        ),
        ...fullLibrary,
      ];
      await notifier.syncQueueWithLibrary(withNewConversion);
      expect(
        notifier.state.queue.map((e) => e.id).toList(),
        ['w3_mix', 'w1_mix', 'w2_mix'],
      );
      expect(notifier.state.currentIndex, 2);
      expect(notifier.state.currentQueueItem?.id, 'w2_mix');
    });
  });

  group('Anchored Play Queue popover positioning', () {
    testWidgets('floats above bottom bar and aligns with left or right trigger button', (tester) async {
      tester.view.physicalSize = const Size(1000, 660);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeNotifier = MixerNotifier(
        playerFactory: FakeMixerAudioPlayer.new,
        verifyFileExists: false,
        restorePreferences: false,
      );

      await fakeNotifier.setQueueAndPlay(
        List.generate(
          20,
          (i) => PlayQueueItem(
            id: 'q$i',
            title: 'Voice → Track $i',
            sourceName: 'Voice',
            targetName: 'Track $i',
            vocalsPath: '/fake/t$i.wav',
            withInstrumental: true,
          ),
        ),
        initialIndex: 12,
        autoPlay: false,
      );

      final leftBtnKey = GlobalKey();
      final rightBtnKey = GlobalKey();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mixerProvider.overrideWith((_) => fakeNotifier)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned(
                    left: 24,
                    bottom: 24,
                    child: Builder(
                      key: leftBtnKey,
                      builder: (ctx) => IconButton(
                        icon: const Icon(Icons.queue_music_rounded),
                        onPressed: () =>
                            showPlayQueueSheet(ctx, bottomClearance: 128),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: Builder(
                      key: rightBtnKey,
                      builder: (ctx) => IconButton(
                        icon: const Icon(Icons.queue_music_rounded),
                        onPressed: () =>
                            showPlayQueueSheet(ctx, bottomClearance: 68),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 1) Click bottom-left trigger (PlayerScreen): left-aligned at x=24, strictly above bottom=128
      await tester.tap(find.byKey(leftBtnKey));
      await tester.pumpAndSettle();

      final panelFinder = find.byType(WorksListPanel);
      expect(panelFinder, findsOneWidget);
      final leftPanelRect = tester.getRect(panelFinder);
      expect(leftPanelRect.left, closeTo(24.0, 1.0));
      expect(leftPanelRect.bottom, closeTo(660.0 - 128.0, 1.0));
      // Auto-scrolled to currentIndex=12 so Track 12 is visible immediately
      expect(find.textContaining('Track 12'), findsOneWidget);

      // Dismiss by tapping outside
      await tester.tapAt(const Offset(900, 100));
      await tester.pumpAndSettle();
      expect(panelFinder, findsNothing);

      // 2) Click bottom-right trigger (MiniPlayerBar): right-aligned at right=12, strictly above bottom=68
      await tester.tap(find.byKey(rightBtnKey));
      await tester.pumpAndSettle();
      final rightPanelRect = tester.getRect(panelFinder);
      expect(rightPanelRect.right, closeTo(1000.0 - 12.0, 1.0));
      expect(rightPanelRect.bottom, closeTo(660.0 - 68.0, 1.0));
    });
  });

  group('WaveformExtractor real WAV parsing', () {
    test('extracts genuine quiet-loud-quiet envelope from 16-bit PCM WAV', () async {
      final tmpDir = await Directory.systemTemp.createTemp('aekou_waveform_');
      try {
        const sr = 8000;
        final samples = <int>[
          // 0.5s near-silent intro
          ...List<int>.filled(4000, 150),
          // 0.5s full-scale chorus wave
          ...List<int>.generate(
            4000,
            (i) => (sin(i * 0.25) * 30000).round(),
          ),
          // 0.5s quiet outro
          ...List<int>.filled(4000, 300),
        ];
        final wavFile = File('${tmpDir.path}/test.wav');
        await wavFile.writeAsBytes(
          _buildMono16BitWav(sampleRate: sr, samples: samples),
        );

        final bars = await WaveformExtractor.extract(wavFile.path, barCount: 30);
        expect(bars.length, 30);

        final introAvg =
            bars.sublist(0, 8).reduce((a, b) => a + b) / 8;
        final chorusAvg =
            bars.sublist(11, 19).reduce((a, b) => a + b) / 8;
        final outroAvg =
            bars.sublist(22, 30).reduce((a, b) => a + b) / 8;

        expect(chorusAvg, greaterThan(0.85));
        expect(chorusAvg, greaterThan(introAvg * 3.0));
        expect(chorusAvg, greaterThan(outroAvg * 3.0));
      } finally {
        await tmpDir.delete(recursive: true);
      }
    });
  });
}
