import { useEffect } from 'react';
import { Capacitor } from '@capacitor/core';
import { App } from '@capacitor/app';
import { useAuth } from '@/hooks/useAuth';
import { recordActivityDay } from '@/lib/analytics/activity';
import { track } from '@/lib/analytics/track';

/** A resume within this window is the same visit, so app_opened is not repeated. */
export const APP_OPEN_RESUME_GAP_MS = 30 * 60 * 1000;

/**
 * App open / resume for the signed-in user: records today's retention row (user_activity_days, once per day) and
 * the app_opened analytics event (consent-gated inside track()). Mounted once inside AuthProvider.
 */
export default function ActivitySession() {
  const { user } = useAuth();
  const userId = user?.id ?? null;

  useEffect(() => {
    if (!userId) return;
    let alive = true;
    let lastOpen = 0;
    const opened = (trigger: 'launch' | 'resume') => {
      if (!alive) return;
      void recordActivityDay(userId);
      const now = Date.now();
      if (trigger === 'resume' && now - lastOpen < APP_OPEN_RESUME_GAP_MS) return;
      lastOpen = now;
      track('app_opened', { trigger });
    };
    opened('launch');

    let remove: (() => void) | null = null;
    if (Capacitor.isNativePlatform()) {
      App.addListener('appStateChange', ({ isActive }) => { if (isActive) opened('resume'); })
        .then(handle => { if (alive) remove = () => void handle.remove(); else void handle.remove(); })
        .catch(() => {});
    } else {
      const visible = () => { if (document.visibilityState === 'visible') opened('resume'); };
      document.addEventListener('visibilitychange', visible);
      remove = () => document.removeEventListener('visibilitychange', visible);
    }
    return () => { alive = false; remove?.(); };
  }, [userId]);

  return null;
}
