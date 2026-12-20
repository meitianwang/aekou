import 'package:aekou_app/l10n/app_localizations.dart';
import 'package:aekou_app/models/lyrics_notifier.dart';
import 'package:aekou_app/screens/player/lyrics_edit_dialog.dart';
import 'package:aekou_app/screens/player/lyrics_view.dart';
import 'package:aekou_app/services/lyrics_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LrcCodec', () {
    test('parses multi-timestamp lines, offset, and metadata', () {
      const raw = '''
[ti:测试曲]
[ar:Aekou]
[offset:500]
[00:01.20]第一句
[00:05.000][00:12.50]副歌重复
[00:09]中间一句
''';
      final parsed = LrcCodec.parse(raw);
      expect(parsed.isInstrumental, isFalse);
      expect(parsed.lines.length, 4);
      expect(parsed.lines[0].text, '第一句');
      expect(parsed.lines[0].startTime, const Duration(milliseconds: 1700));
      expect(parsed.lines[1].text, '副歌重复');
      expect(parsed.lines[1].startTime, const Duration(milliseconds: 5500));
      expect(parsed.lines[2].text, '中间一句');
      expect(parsed.lines[2].startTime, const Duration(milliseconds: 9500));
      expect(parsed.lines[3].text, '副歌重复');
      expect(parsed.lines[3].startTime, const Duration(milliseconds: 13000));
    });

    test('round-trips formatted whisper lyrics and instrumental marker', () {
      final original = [
        const LyricLine(
          text: '触不可及刚刚好',
          startTime: Duration(milliseconds: 0),
          endTime: Duration(milliseconds: 5000),
        ),
        const LyricLine(
          text: '日久天长让人恼',
          startTime: Duration(milliseconds: 5250),
          endTime: Duration(milliseconds: 9800),
        ),
      ];
      final encoded = LrcCodec.format(original, source: LyricsSource.whisper);
      final parsed = LrcCodec.parse(encoded);
      expect(parsed.source, LyricsSource.whisper);
      expect(parsed.isInstrumental, isFalse);
      expect(parsed.lines.map((e) => e.text).toList(), ['触不可及刚刚好', '日久天长让人恼']);
      expect(parsed.lines[1].startTime, const Duration(milliseconds: 5250));

      final instEncoded = LrcCodec.format(
        const [],
        source: LyricsSource.whisper,
        isInstrumental: true,
      );
      final instParsed = LrcCodec.parse(instEncoded);
      expect(instParsed.lines, isEmpty);
      expect(instParsed.isInstrumental, isTrue);

      final editedEncoded = LrcCodec.format(original, source: LyricsSource.edited);
      final editedParsed = LrcCodec.parse(editedEncoded);
      expect(editedParsed.source, LyricsSource.edited);
      expect(editedParsed.lines.length, 2);
    });
  });

  group('activeLyricIndex', () {
    final lines = [
      const LyricLine(
        text: 'A',
        startTime: Duration(seconds: 2),
        endTime: Duration(seconds: 5),
      ),
      const LyricLine(
        text: 'B',
        startTime: Duration(seconds: 5),
        endTime: Duration(seconds: 9),
      ),
      const LyricLine(
        text: 'C',
        startTime: Duration(seconds: 12),
        endTime: Duration(seconds: 16),
      ),
    ];

    test('tracks active line across boundaries and seeks', () {
      expect(activeLyricIndex(lines, const Duration(milliseconds: 500)), -1);
      expect(activeLyricIndex(lines, const Duration(seconds: 2)), 0);
      expect(activeLyricIndex(lines, const Duration(seconds: 4)), 0);
      expect(activeLyricIndex(lines, const Duration(seconds: 5)), 1);
      expect(activeLyricIndex(lines, const Duration(seconds: 11)), 1);
      expect(activeLyricIndex(lines, const Duration(seconds: 15)), 2);
      expect(activeLyricIndex(const [], const Duration(seconds: 3)), -1);
    });
  });

  group('LyricsService.sidecarPathFor', () {
    test('maps vocals stem to shared work id lrc path', () {
      expect(
        LyricsService.sidecarPathFor('/tmp/aekou_works/12345_vocals.wav'),
        '/tmp/aekou_works/12345.lrc',
      );
      expect(
        LyricsService.sidecarPathFor('/tmp/music/song.mp3'),
        '/tmp/music/song.lrc',
      );
    });
  });

  group('LyricsView widget', () {
    Widget wrap(Widget child) => MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SizedBox(width: 500, height: 420, child: child)),
    );

    testWidgets('highlights active line and seeks on tap', (tester) async {
      Duration? soughtTo;
      final lines = [
        const LyricLine(
          text: '第一句歌词',
          startTime: Duration(seconds: 0),
          endTime: Duration(seconds: 4),
        ),
        const LyricLine(
          text: '第二句歌词',
          startTime: Duration(seconds: 4),
          endTime: Duration(seconds: 8),
        ),
      ];

      await tester.pumpWidget(
        wrap(
          LyricsView(
            lines: lines,
            position: const Duration(seconds: 5),
            status: LyricsStatus.ready,
            source: LyricsSource.whisper,
            onSeek: (pos) => soughtTo = pos,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('第一句歌词'), findsOneWidget);
      expect(find.text('第二句歌词'), findsOneWidget);
      expect(find.text('AI 识别'), findsNothing);
      expect(find.text('清除歌词'), findsNothing);

      await tester.tap(find.text('第一句歌词'));
      expect(soughtTo, Duration.zero);
    });

    testWidgets('shows transcribing indicator instead of instrumental label', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const LyricsView(
            lines: [],
            position: Duration.zero,
            status: LyricsStatus.transcribing,
          ),
        ),
      );
      expect(find.text('正在离线识别歌词...'), findsOneWidget);
      expect(find.text('纯音乐，请欣赏'), findsNothing);
    });

    testWidgets('shows instrumental text when confirmed instrumental', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const LyricsView(
            lines: [],
            position: Duration.zero,
            status: LyricsStatus.instrumental,
          ),
        ),
      );
      expect(find.text('纯音乐，请欣赏'), findsOneWidget);
    });

    testWidgets('hides source label and triggers edit callback', (
      tester,
    ) async {
      int? editedIndex = -99;
      await tester.pumpWidget(
        wrap(
          LyricsView(
            lines: const [
              LyricLine(
                text: '触不可及刚刚好',
                startTime: Duration.zero,
                endTime: Duration(seconds: 4),
              ),
            ],
            position: Duration.zero,
            status: LyricsStatus.ready,
            source: LyricsSource.edited,
            onEdit: (idx) => editedIndex = idx,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('已校正'), findsNothing);
      expect(find.text('清除歌词'), findsNothing);
      await tester.tap(find.text('编辑'));
      expect(editedIndex, isNull);
    });
  });

  group('LyricsEditDialog', () {
    testWidgets('edits typo, shifts timing, and returns updated lines', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      List<LyricLine>? saved;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  saved = await showLyricsEditDialog(
                    context,
                    initialLines: const [
                      LyricLine(
                        text: '初步可及刚刚好',
                        startTime: Duration(seconds: 1),
                        endTime: Duration(seconds: 5),
                      ),
                    ],
                    getCurrentPosition: () => const Duration(seconds: 6),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '触不可及刚刚好');
      await tester.tap(find.text('+0.5s'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.length, 1);
      expect(saved!.first.text, '触不可及刚刚好');
      expect(saved!.first.startTime, const Duration(milliseconds: 1500));
    });

    testWidgets('rejects invalid raw LRC and accepts valid raw LRC', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      List<LyricLine>? saved;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  saved = await showLyricsEditDialog(
                    context,
                    initialLines: const [],
                    getCurrentPosition: () => Duration.zero,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('LRC 原文'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '没有时间轴的纯文本');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(find.textContaining('未检测到有效时间轴'), findsOneWidget);
      expect(saved, isNull);

      await tester.enterText(
        find.byType(TextField),
        '[00:02.00]触不可及刚刚好\n[00:07.50]日久天长让人恼',
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.map((l) => l.text).toList(), ['触不可及刚刚好', '日久天长让人恼']);
      expect(saved![1].startTime, const Duration(milliseconds: 7500));
    });
  });
}
