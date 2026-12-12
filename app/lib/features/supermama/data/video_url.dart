// Ported from: src/lib/supermama/video-url.ts
//
// Signed lesson URLs expire after ~10 minutes (supermama-video). The player keeps one URL per lesson, asks for a new
// one shortly before expiry or when playback fails with an expired URL, and resumes at the same second.
import 'dart:async';

import '../../../domain/js_compat.dart' show DomainClock;
import 'api.dart' show SmLessonProgress, SmSignedVideo;

const Duration kSmRefreshMargin = Duration(seconds: 60);

/// `needsRefresh(video, now, margin)`.
bool needsRefresh(SmSignedVideo? video, int nowMs, [Duration margin = kSmRefreshMargin]) =>
    video == null || video.expiresAt < 0 || video.expiresAt - nowMs <= margin.inMilliseconds;

/// `refreshDelay(video, now, margin)`: time until the next proactive refresh (never negative).
Duration refreshDelay(SmSignedVideo video, int nowMs, [Duration margin = kSmRefreshMargin]) {
  final ms = video.expiresAt - nowMs - margin.inMilliseconds;
  return Duration(milliseconds: ms < 0 ? 0 : ms);
}

/// `resumePosition(saved, durationSec)`: the saved second, unless the lesson was finished or the position is within
/// 5 s of the end.
int resumePosition(SmLessonProgress? saved, int? durationSec) {
  final position = saved == null || saved.positionSec < 0 ? 0 : saved.positionSec;
  if (position == 0 || (saved?.completed ?? false)) return 0;
  if (durationSec != null && durationSec > 0 && position >= durationSec - 5) return 0;
  return position;
}

/// `VideoUrlKeeper`: keeps a fresh signed URL for one lesson. [fetcher] calls the server (which re-checks access every
/// time). Concurrent callers share one request.
class VideoUrlKeeper {
  VideoUrlKeeper(this.fetcher, {int Function()? clock}) : _clock = clock ?? DomainClock.nowMs;

  final Future<SmSignedVideo> Function() fetcher;
  final int Function() _clock;
  SmSignedVideo? _current;
  Future<SmSignedVideo>? _pending;

  SmSignedVideo? get value => _current;

  Future<SmSignedVideo> get({bool force = false}) {
    final current = _current;
    if (!force && current != null && !needsRefresh(current, _clock())) return Future.value(current);
    return _pending ??= () async {
      try {
        final video = await fetcher();
        _current = video;
        return video;
      } finally {
        _pending = null;
      }
    }();
  }

  void invalidate() => _current = null;
}
