import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../models/mixer_notifier.dart';
import '../models/mixer_state.dart';
import '../widgets/works_list_panel.dart';

/// Bridges [MixerNotifier] with macOS native `MPNowPlayingInfoCenter` and
/// `MPRemoteCommandCenter` (hardware media keys F7/F8/F9, AirPods pinch, and
/// Control Center Now Playing card).
class MacosMediaCenter {
  static const MethodChannel _channel = MethodChannel('aekou/media_center');

  MixerNotifier? _boundNotifier;
  bool _handlerInstalled = false;

  // Throttle Now Playing IPC updates: macOS extrapolates elapsed time using
  // playbackRate, so we only push on metadata/state changes or seeks (>1.5s drift).
  String? _lastSignature;
  int _lastReportedPosMs = 0;
  DateTime _lastReportedAt = DateTime.fromMillisecondsSinceEpoch(0);

  void attach(MixerNotifier notifier) {
    _boundNotifier = notifier;
    if (!Platform.isMacOS || _handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  void detach() {
    _boundNotifier = null;
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    final notifier = _boundNotifier;
    if (notifier == null) return null;

    switch (call.method) {
      case 'onRemoteCommand':
        final cmd = call.arguments as String?;
        switch (cmd) {
          case 'play':
            unawaited(notifier.play());
          case 'pause':
            unawaited(notifier.pause());
          case 'togglePlayPause':
            unawaited(notifier.togglePlayPause());
          case 'next':
            unawaited(notifier.skipToNext());
          case 'previous':
            unawaited(notifier.skipToPrevious());
        }
      case 'onSeek':
        final posMs = (call.arguments as num?)?.round();
        if (posMs != null) {
          unawaited(notifier.seek(Duration(milliseconds: posMs)));
        }
    }
    return null;
  }

  void syncState(MixerState state, {required String fallbackArtist}) {
    if (!Platform.isMacOS) return;

    final hasContent = state.hasContent;
    final title = state.cleanTitle;
    final artist = state.cleanArtist.isNotEmpty
        ? state.cleanArtist
        : fallbackArtist;
    final durMs = state.duration.inMilliseconds;
    final posMs = state.position.inMilliseconds;
    final speed = state.playbackSpeed;
    const accentHex = '#00E5CC';
    final initial = voiceInitialOf(state.cleanArtist, title);

    final sig =
        '$hasContent|$title|$artist|$durMs|${state.isPlaying}|$speed|$accentHex|$initial';

    final now = DateTime.now();
    final elapsedWallMs = now.difference(_lastReportedAt).inMilliseconds;
    final expectedPosMs = state.isPlaying
        ? _lastReportedPosMs + (elapsedWallMs * speed).round()
        : _lastReportedPosMs;
    final seekDrift = (posMs - expectedPosMs).abs() > 1500;

    if (sig == _lastSignature && !seekDrift) {
      return;
    }

    _lastSignature = sig;
    _lastReportedPosMs = posMs;
    _lastReportedAt = now;

    unawaited(
      _channel
          .invokeMethod<void>('updateNowPlaying', {
            'hasContent': hasContent,
            'title': title.isEmpty ? 'Aekou' : title,
            'artist': artist,
            'durationMs': durMs,
            'positionMs': posMs,
            'isPlaying': state.isPlaying,
            'playbackSpeed': speed,
            'accentHex': accentHex,
            'initial': initial,
          })
          .catchError((_) {
            // Silently ignore in headless/unit test environments
          }),
    );
  }
}
