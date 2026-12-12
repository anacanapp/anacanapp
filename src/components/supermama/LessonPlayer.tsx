// HTML5 lesson player. Signed URLs are short-lived: VideoUrlKeeper asks the server for a new one a minute before
// expiry (or after a playback error) and the player continues from the same second. Progress is saved on the server
// every 15 s of playback, on pause and at the end, so the next visit resumes where the person stopped.
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { RotateCcw, SkipForward } from 'lucide-react';
import { smApi } from '@/lib/supermama/app';
import { refreshDelay, resumePosition, VideoUrlKeeper, type SignedVideo } from '@/lib/supermama/video-url';
import type { SmLesson } from '@/lib/supermama/api';
import { fmt, useSm } from './SupermamaTool';

const SAVE_EVERY_SEC = 15;

export default function LessonPlayer({ lesson, next, onNext, onProgress }:
  { lesson: SmLesson; next: SmLesson | null; onNext: (lesson: SmLesson) => void; onProgress: () => void }) {
  const { t } = useSm();
  const video = useRef<HTMLVideoElement>(null);
  const [src, setSrc] = useState<string | null>(null);
  const [failed, setFailed] = useState(false);
  const [ended, setEnded] = useState(false);
  const lastSaved = useRef(0);
  const lastErrorAt = useRef(0);
  const resumeAt = useRef(resumePosition(lesson.progress, lesson.duration_sec));
  const keeper = useMemo(() => new VideoUrlKeeper(async (): Promise<SignedVideo> => {
    const answer = await smApi.videoUrl(lesson.id);
    return { url: answer.url, expiresAt: Date.parse(answer.expires_at) };
  }), [lesson.id]);

  const load = useCallback(async (force: boolean) => {
    try {
      const signed = await keeper.get(force);
      const el = video.current;
      // Keep the current second (and playing state) when only the URL changes.
      if (el && el.currentTime > 0) resumeAt.current = el.currentTime;
      setSrc(signed.url);
      setFailed(false);
    } catch { setFailed(true); }
  }, [keeper]);

  useEffect(() => { void load(false); }, [load]);

  // Proactive refresh before the signed URL expires.
  useEffect(() => {
    const current = keeper.value;
    if (!src || !current) return;
    const timer = window.setTimeout(() => {
      const el = video.current;
      const wasPlaying = !!el && !el.paused;
      void load(true).then(() => { if (wasPlaying) void video.current?.play().catch(() => undefined); });
    }, refreshDelay(current));
    return () => window.clearTimeout(timer);
  }, [src, keeper, load]);

  const save = useCallback((completed = false) => {
    const el = video.current;
    if (!el) return;
    lastSaved.current = el.currentTime;
    void smApi.saveProgress(lesson.id, el.currentTime, completed).then(() => { if (completed) onProgress(); }).catch(() => undefined);
  }, [lesson.id, onProgress]);

  // Save on leave.
  useEffect(() => {
    const el = video.current;
    return () => { if (el && el.currentTime > 1) void smApi.saveProgress(lesson.id, el.currentTime, false).catch(() => undefined); };
  }, [lesson.id]);

  return (
    <div className="sm-col">
      <video
        ref={video}
        className="sm-player"
        src={src ?? undefined}
        controls
        playsInline
        preload="metadata"
        controlsList="nodownload"
        onContextMenu={(e) => e.preventDefault()}
        onLoadedMetadata={(e) => {
          const el = e.currentTarget;
          if (resumeAt.current > 0 && resumeAt.current < (el.duration || Infinity)) el.currentTime = resumeAt.current;
        }}
        onTimeUpdate={(e) => { if (Math.abs(e.currentTarget.currentTime - lastSaved.current) >= SAVE_EVERY_SEC) save(false); }}
        onPause={() => save(false)}
        onEnded={() => { save(true); setEnded(true); }}
        onError={() => {
          // An expired or revoked URL: ask the server again once, then show the retry button.
          if (Date.now() - lastErrorAt.current < 10_000) { setFailed(true); return; }
          lastErrorAt.current = Date.now();
          keeper.invalidate();
          void load(true);
        }}
      />
      <b style={{ color: 'var(--a-ink)' }}>{lesson.title}</b>
      {resumeAt.current > 0 && !ended && <span className="sm-small">{fmt(t.resume_at, { time: `${Math.floor(resumeAt.current / 60)}:${String(Math.floor(resumeAt.current % 60)).padStart(2, '0')}` })}</span>}
      {lesson.body && <p className="sm-small">{lesson.body}</p>}
      {failed && (
        <div className="sm-between">
          <span className="sm-error">{t.video_error}</span>
          <button type="button" className="sm-btn soft small" onClick={() => { lastErrorAt.current = 0; void load(true); }}><RotateCcw size={14} />{t.retry}</button>
        </div>
      )}
      {ended && next && <button type="button" className="sm-btn" onClick={() => onNext(next)}><SkipForward size={16} />{t.next_lesson}</button>}
    </div>
  );
}
