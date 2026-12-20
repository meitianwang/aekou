import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Resolves the fallback local tuner display name from environment variables.
String resolveDefaultTunerName({Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  for (final key in const ['USER', 'LOGNAME', 'USERNAME']) {
    final value = env[key]?.trim() ?? '';
    if (value.isNotEmpty) return value;
  }
  return 'Aekou';
}

/// Persists the local tuner/creator display name shown in the player screen.
class TunerNameNotifier extends StateNotifier<String> {
  static const prefKey = 'aekou.profile.user_name';

  final String _defaultName;
  bool _touchedBeforeRestore = false;

  TunerNameNotifier({
    String? defaultName,
    bool restorePreferences = true,
  }) : _defaultName = defaultName ?? resolveDefaultTunerName(),
       super(defaultName ?? resolveDefaultTunerName()) {
    if (restorePreferences) {
      _restore();
    }
  }

  String get defaultName => _defaultName;

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _touchedBeforeRestore) return;
      final saved = prefs.getString(prefKey)?.trim() ?? '';
      if (saved.isNotEmpty) {
        state = saved;
      }
    } catch (_) {
      // Keep fallback name if preferences cannot be read.
    }
  }

  Future<void> setName(String raw) async {
    _touchedBeforeRestore = true;
    final trimmed = raw.trim();
    state = trimmed.isNotEmpty ? trimmed : _defaultName;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (trimmed.isNotEmpty) {
        await prefs.setString(prefKey, trimmed);
      } else {
        await prefs.remove(prefKey);
      }
    } catch (_) {
      // State already updated in memory.
    }
  }
}

final tunerNameProvider = StateNotifierProvider<TunerNameNotifier, String>((
  ref,
) {
  return TunerNameNotifier();
});
