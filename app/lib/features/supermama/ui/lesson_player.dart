// Ported from: src/components/supermama/LessonPlayer.tsx
//
// Inline lesson player (video_player). Signed URLs are short-lived: [SmLessonSession] asks the server for a new one a
// minute before expiry (or after a playback error) and the player continues from the same second. Progress is saved
// on the server every 15 s of playback, on pause and at the end, and when the player closes, so the next visit
// resumes where the person stopped.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../design/design.dart';
import '../../settings/ui/settings_ui.dart' show px;
import '../data/api.dart';
import '../data/lesson_session.dart';
import '../data/video_url.dart';
import '../supermama_providers.dart';
import 'sm_ui.dart';
import 'supermama_tool.dart';

/// Builds the platform player for a signed URL (overridable in tests).
final supermamaVideoControllerFactoryProvider = Provider<VideoPlayerController Function(Uri url)>(
  (ref) => (url) => VideoPlayerController.networkUrl(url, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false)),
);

class SupermamaLessonPlayer extends ConsumerStatefulWidget {
  const SupermamaLessonPlayer({super.key, required this.lesson, this.next, required this.onNext, required this.onProgress});
  final SmLesson lesson;
  final SmLesson? next;
  final void Function(SmLesson lesson) onNext;
  final VoidCallback onProgress;

  @override
  ConsumerState<SupermamaLessonPlayer> createState() => _SupermamaLessonPlayerState();
}

class _SupermamaLessonPlayerState extends ConsumerState<SupermamaLessonPlayer> {
  late final SupermamaApi _api = ref.read(supermamaApiProvider);
  late final SmLessonSession _session;
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _ended = false;
  bool _wasPlaying = false;
  bool _hadError = false;

  @override
  void initState() {
    super.initState();
    final lessonId = widget.lesson.id;
    _session = SmLessonSession(
      lesson: widget.lesson,
      keeper: VideoUrlKeeper(() => _api.videoUrl(lessonId)),
      onUrl: _open,
      onFailed: () {
        if (mounted) setState(() => _failed = true);
      },
      playerState: () {
        final v = _controller?.value;
        if (v == null || !v.isInitialized) return (positionSec: 0.0, playing: false);
        return (positionSec: v.position.inMilliseconds / 1000, playing: v.isPlaying);
      },
    );
    unawaited(_session.load());
  }

  Future<void> _open(String url, int startAtSec, bool play) async {
    final old = _controller;
    final next = ref.read(supermamaVideoControllerFactoryProvider)(Uri.parse(url));
    _hadError = false;
    setState(() {
      _controller = next;
      _failed = false;
    });
    old?.removeListener(_onTick);
    unawaited(old?.dispose());
    try {
      await next.initialize();
      if (!mounted || _controller != next) return;
      final duration = next.value.duration.inSeconds;
      if (startAtSec > 0 && (duration == 0 || startAtSec < duration)) await next.seekTo(Duration(seconds: startAtSec));
      next.addListener(_onTick);
      if (play) await next.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted && _controller == next) _session.playbackError();
    }
  }

  void _save({bool completed = false}) {
    final v = _controller?.value;
    if (v == null || !v.isInitialized) return;
    final position = v.position.inMilliseconds / 1000;
    _session.saved(position);
    unawaited(_api.saveProgress(widget.lesson.id, position, completed: completed).then((_) {
      if (completed) widget.onProgress();
    }).catchError((Object _) {}));
  }

  void _onTick() {
    final c = _controller;
    if (c == null || !mounted) return;
    final v = c.value;
    if (v.hasError) {
      if (!_hadError) {
        _hadError = true;
        _session.playbackError();
      }
      return;
    }
    final position = v.position.inMilliseconds / 1000;
    final atEnd = v.isInitialized && v.duration > Duration.zero && v.position >= v.duration && !v.isPlaying;
    if (atEnd && !_ended) {
      _save(completed: true);
      setState(() => _ended = true);
    } else if (_wasPlaying && !v.isPlaying && !atEnd) {
      _save();
    } else if (v.isPlaying && _session.saveDue(position)) {
      _save();
    }
    _wasPlaying = v.isPlaying;
  }

  @override
  void dispose() {
    _session.dispose();
    final c = _controller;
    if (c != null) {
      c.removeListener(_onTick);
      final v = c.value;
      // Save on leave.
      if (v.isInitialized && v.position.inSeconds > 1) {
        unawaited(_api.saveProgress(widget.lesson.id, v.position.inMilliseconds / 1000).catchError((Object _) {}));
      }
      unawaited(c.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sm = SmScope.of(context);
    final t = sm.t;
    final a = context.a;
    final c = _controller;
    final ready = c != null && c.value.isInitialized;
    final resumeAt = _session.resumeAt;
    return SmCol(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(a.radiusLg),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(
            // `.sm-player { background: #000 }`.
            color: const Color(0xFF000000),
            child: !ready
                ? const SizedBox.expand()
                : Stack(fit: StackFit.expand, children: [
                    Center(child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c))),
                    _PlayerControls(controller: c),
                  ]),
          ),
        ),
      ),
      Text(widget.lesson.title, style: px(15, weight: FontWeight.w700, color: a.ink, height: 1.3)),
      if (resumeAt > 0 && !_ended) SmSmall(t('resume_at', {'time': smMmss(resumeAt)})),
      if (widget.lesson.body.isNotEmpty) SmSmall(widget.lesson.body),
      if (_failed)
        Row(children: [
          Expanded(child: SmMessage(t('video_error'), ok: false)),
          SmButton(label: t('retry'), icon: AIcons.rotateCcw, soft: true, small: true, onTap: () => unawaited(_session.retry())),
        ]),
      if (_ended && widget.next != null)
        SmButton(label: t('next_lesson'), icon: AIcons.chevronRight, onTap: () => widget.onNext(widget.next!)),
    ]);
  }
}

/// Play / pause and a scrubbable progress bar over the video.
class _PlayerControls extends StatelessWidget {
  const _PlayerControls({required this.controller});
  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, v, _) => Stack(fit: StackFit.expand, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(v.isPlaying ? controller.pause() : controller.play()),
          child: AnimatedOpacity(
            opacity: v.isPlaying ? 0 : 1,
            duration: const Duration(milliseconds: 200),
            child: Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: a.coral, shape: BoxShape.circle),
                child: Center(child: AIcon(AIcons.play, size: 24, color: a.onCoral)),
              ),
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 10,
          child: Row(children: [
            // White text on the black video frame in both themes.
            Text(smMmss(v.position.inSeconds), style: px(11, weight: FontWeight.w600, color: const Color(0xFFFFFFFF))),
            const SizedBox(width: 8),
            Expanded(
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                padding: const EdgeInsets.symmetric(vertical: 6),
                colors: VideoProgressColors(playedColor: a.coral, bufferedColor: const Color(0x66FFFFFF), backgroundColor: const Color(0x33FFFFFF)),
              ),
            ),
            const SizedBox(width: 8),
            Text(smMmss(v.duration.inSeconds), style: px(11, weight: FontWeight.w600, color: const Color(0xFFFFFFFF))),
          ]),
        ),
      ]),
    );
  }
}
