// Signed lesson URLs expire after ~10 minutes (supermama-video). The player keeps one URL per lesson, asks for a new one
// shortly before expiry or when playback fails with an expired URL, and resumes at the same second.

export interface SignedVideo { url: string; expiresAt: number }

export const REFRESH_MARGIN_MS = 60_000;

export function needsRefresh(video: SignedVideo | null, now = Date.now(), margin = REFRESH_MARGIN_MS): boolean {
  return !video || !Number.isFinite(video.expiresAt) || video.expiresAt - now <= margin;
}

/** Milliseconds until the next proactive refresh (never negative). */
export function refreshDelay(video: SignedVideo, now = Date.now(), margin = REFRESH_MARGIN_MS): number {
  return Math.max(0, video.expiresAt - now - margin);
}

/** Where to resume: the saved second, unless the lesson was finished or the position is within 5 s of the end. */
export function resumePosition(saved: { position_sec?: number | null; completed?: boolean | null } | null | undefined, durationSec?: number | null): number {
  const position = Math.max(0, Math.floor(saved?.position_sec ?? 0));
  if (!position || saved?.completed) return 0;
  if (durationSec && position >= durationSec - 5) return 0;
  return position;
}

/**
 * Keeps a fresh signed URL for one lesson. `fetcher` calls the server (which re-checks access every time).
 * Concurrent callers share one request.
 */
export class VideoUrlKeeper {
  private current: SignedVideo | null = null;
  private pending: Promise<SignedVideo> | null = null;

  constructor(private readonly fetcher: () => Promise<SignedVideo>, private readonly clock: () => number = Date.now) {}

  get value(): SignedVideo | null { return this.current; }

  async get(force = false): Promise<SignedVideo> {
    if (!force && this.current && !needsRefresh(this.current, this.clock())) return this.current;
    if (!this.pending) {
      this.pending = this.fetcher().then((video) => { this.current = video; return video; }).finally(() => { this.pending = null; });
    }
    return this.pending;
  }

  invalidate(): void { this.current = null; }
}
