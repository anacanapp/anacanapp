// Ported from: src/components/supermama/LessonPlayer.tsx (load, proactive refresh, error retry, save cadence)
//
// The playback logic of a lesson without the player widget: keeps a fresh signed URL ([VideoUrlKeeper]), schedules a
// refresh a minute before it expires, asks for a new URL once after a playback error (a second error within 10 s
// shows the retry button), remembers where to continue and when progress is due. The widget feeds it the player's
// position and gets back the URL to open with the second to start from.
import 'dart:async';

import '../../../domain/js_compat.dart' show DomainClock;
import 'api.dart' show SmLesson;
import 'video_url.dart';

/// Progress is saved every 15 s of playback, on pause and at the end.
const int kSmSaveEverySec = 15;

typedef SmTimerFactory = Timer Function(Duration delay, void Function() callback);

class SmLessonSession {
  SmLessonSession({
    required SmLesson lesson,
    required this.keeper,
    required this.onUrl,
    required this.onFailed,
    required this.playerState,
    SmTimerFactory? timer,
    int Function()? clock,
  })  : resumeAt = resumePosition(lesson.progress, lesson.durationSec),
        _timer = timer ?? Timer.new,
        _clock = clock ?? DomainClock.nowMs;

  final VideoUrlKeeper keeper;

  /// Open [url] at [startAtSec]; [play] = continue playing (the URL changed while the video was playing).
  final void Function(String url, int startAtSec, bool play) onUrl;

  /// The video could not be opened: show the retry button.
  final void Function() onFailed;

  /// The player's current second and whether it plays (0 / false before a video is open).
  final ({double positionSec, bool playing}) Function() playerState;

  final SmTimerFactory _timer;
  final int Function() _clock;

  /// Where the player should continue (the saved second, then the second the URL was swapped at).
  int resumeAt;
  double _lastSaved = 0;
  int? _lastErrorAt;
  Timer? _refresh;
  bool _disposed = false;

  /// `load(force)`: gets a (fresh) URL and hands it to the player, keeping the current second and playing state.
  Future<void> load({bool force = false}) async {
    try {
      final signed = await keeper.get(force: force);
      if (_disposed) return;
      final state = playerState();
      if (state.positionSec > 0) resumeAt = state.positionSec.floor();
      onUrl(signed.url, resumeAt, state.playing);
      _refresh?.cancel();
      _refresh = _timer(refreshDelay(signed, _clock()), () {
        if (!_disposed) unawaited(load(force: true));
      });
    } catch (_) {
      if (!_disposed) onFailed();
    }
  }

  /// Playback error: an expired or revoked URL. Ask the server again once, then show the retry button.
  void playbackError() {
    final now = _clock();
    final last = _lastErrorAt;
    if (last != null && now - last < 10000) {
      onFailed();
      return;
    }
    _lastErrorAt = now;
    keeper.invalidate();
    unawaited(load(force: true));
  }

  /// The retry button.
  Future<void> retry() {
    _lastErrorAt = null;
    return load(force: true);
  }

  /// `onTimeUpdate`: true when 15 s passed since the last save (the caller saves and calls [saved]).
  bool saveDue(double positionSec) => (positionSec - _lastSaved).abs() >= kSmSaveEverySec;

  void saved(double positionSec) => _lastSaved = positionSec;

  void dispose() {
    _disposed = true;
    _refresh?.cancel();
  }
}

/// `mm:ss` of a second count.
String smMmss(num sec) => '${(sec / 60).floor()}:${(sec.floor() % 60).toString().padLeft(2, '0')}';
