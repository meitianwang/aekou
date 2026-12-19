import 'dart:io';

import 'package:aekou_app/l10n/app_localizations.dart';
import 'package:aekou_app/models/timbre_library_notifier.dart';
import 'package:aekou_app/screens/library/library_screen.dart';
import 'package:aekou_app/services/providers.dart';
import 'package:aekou_app/services/timbre_db.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'renaming a timbre refreshes the list without a lifecycle error',
    (tester) async {
      final db = _MemoryTimbreDB();
      final notifier = TimbreLibraryNotifier(db);
      await notifier.load();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timbreDbProvider.overrideWithValue(db),
            timbreLibraryProvider.overrideWith((ref) => notifier),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: const LibraryScreen(),
          ),
        ),
      );
      for (var i = 0; i < 20 && find.text('Old name').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('Old name'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.edit_outlined));
      // A focused text field keeps a blinking caret animation alive, so
      // pumpAndSettle would never return while the dialog is open.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('命名音色'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'New name');
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      for (
        var i = 0;
        i < 40 && find.byType(TextField).evaluate().isNotEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(tester.takeException(), isNull);
      expect(notifier.state.items.single.name, 'New name');
      expect(find.text('New name'), findsOneWidget);
    },
  );
}

class _MemoryTimbreDB extends TimbreDB {
  _MemoryTimbreDB() : super.forTesting(Directory.systemTemp);

  final _items = <TimbreItem>[
    TimbreItem(
      id: 'voice-1',
      name: 'Old name',
      fileName: 'voice.wav',
      addedAt: 0,
    ),
  ];

  @override
  Future<List<TimbreItem>> loadAll() async => List<TimbreItem>.of(_items);

  @override
  Future<void> renameTimbre(String id, String newName) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final item = _items[index];
    _items[index] = TimbreItem(
      id: item.id,
      name: newName,
      fileName: item.fileName,
      durationMs: item.durationMs,
      addedAt: item.addedAt,
      tags: item.tags,
      isPureVocal: item.isPureVocal,
    );
  }
}
